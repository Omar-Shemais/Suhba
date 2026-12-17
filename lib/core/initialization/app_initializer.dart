import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:islamic_app/core/services/azan_notification_service.dart';
import 'package:islamic_app/core/services/location_service.dart';
import 'package:islamic_app/core/services/timezone_service.dart';
import '../../firebase_options.dart';
import '../utils/cache_helper.dart';
import '../utils/service_locator.dart';
import '../constants/storage_constants.dart';
import '../network/supabase_client.dart';
import '../../features/azkar/data/repositories/azkar_repo.dart';
import '../../features/azkar/services/azkar_notification_service.dart';
import '../../features/community/community_injector.dart';
import '../../features/notification/data/services/notifications_feed_service.dart';
import '../../features/prayer_times/data/repositories/prayer_repository.dart';
import '../../features/quran/data/helpers/last_read_storage.dart';

class AppInitializer {
  AppInitializer._();

  static bool _isInitialized = false;
  static bool _backgroundStarted = false;
  static Future<void>? _initFuture;

  static bool get isInitialized => _isInitialized;

  /// تهيئة سريعة للمكونات المحلية فقط (SharedPreferences + Hive + DI).
  ///
  /// كل الخدمات التي تحتاج إنترنت (Firebase / Supabase) أو التي قد تستغرق
  /// وقتاً (الإشعارات / تحميل الأذكار) تعمل في الخلفية ولا تعيق ظهور الواجهة.
  static Future<void> initialize() {
    _initFuture ??= _performInitialization();
    return _initFuture!;
  }

  static Future<void> _performInitialization() async {
    if (_isInitialized) return;

    debugPrint('🚀 [AppInit] Local-first initialization...');
    final stopwatch = Stopwatch()..start();

    SharedPreferences? prefs;
    try {
      // 1. SharedPreferences
      try {
        prefs = await SharedPreferences.getInstance();
        if (!getIt.isRegistered<SharedPreferences>()) {
          getIt.registerSingleton<SharedPreferences>(prefs);
        }
      } catch (e) {
        debugPrint('⚠️ [AppInit] SharedPreferences init error: $e');
      }

      // 2. Hive / Local Cache
      // نفتح صندوق المستخدم فقط الآن (صغير جداً)؛ صناديق الإعدادات والقرآن
      // تُفتح عند الحاجة الفعلية حتى لا نقرأ ملفات كبيرة (مثل كاش المصحف)
      // أثناء الإقلاع فتثقل بدء تشغيل الرئيسية.
      try {
        await CacheHelper.init();
        await CacheHelper.openBox(StorageConstants.userBoxName);
      } catch (e) {
        debugPrint('⚠️ [AppInit] Hive init failed: $e');
      }

      // 3. Dependency Injection (ضروري للواجهة)
      try {
        setupServiceLocator();
      } catch (e) {
        debugPrint('❌ [AppInit] Service locator failed: $e');
      }

      // 4. Timeago locale (محلي وسريع)
      try {
        timeago.setLocaleMessages('ar', timeago.ArMessages());
      } catch (_) {}

      // 5. تحميل كاش الرئيسية الصغير في الذاكرة بشكل متزامن (بدون أي عمل
      //    شبكي أو قراءة إضافية من القرص): الموقع المحفوظ/الاحتياطي +
      //    مواقيت اليوم + آخر قراءة + عدّاد التنبيهات، حتى تُرسم الرئيسية
      //    من الذاكرة مباشرة دون شاشة تحميل أو وميض.
      if (prefs != null) {
        try {
          LocationService.preloadSavedLocation(prefs);
        } catch (_) {}
        try {
          LastReadManager.preloadFromPrefs(prefs);
        } catch (_) {}
        try {
          NotificationsFeedService.preloadAlertsCount(prefs);
        } catch (_) {}
        try {
          getIt<PrayerRepository>().preloadCachedPrayerTimes(prefs);
        } catch (_) {}
      } else {
        try {
          await LastReadManager.getLastRead();
        } catch (_) {}
        try {
          await NotificationsFeedService.getAlertsCount();
        } catch (_) {}
        try {
          await getIt<PrayerRepository>().getCachedPrayerTimes();
        } catch (_) {}
      }

      _isInitialized = true;
      stopwatch.stop();
      debugPrint(
        '✅ [AppInit] Local init done in ${stopwatch.elapsedMilliseconds}ms',
      );
    } catch (e, stackTrace) {
      debugPrint('❌ [AppInit] Unexpected local init error: $e');
      debugPrint('$stackTrace');
      // نعتبر التهيئة منتهية حتى لا يظل التطبيق عالقاً على شاشة الانتظار.
      _isInitialized = true;
    }
  }

  /// بدء المهام الخلفية الثقيلة بعد ظهور الرئيسية والاستقرار.
  ///
  /// لا نستدعيها أثناء الإقلاع أو شاشة البداية؛ بل بعد أول إطار للرئيسية
  /// مع مهلة قصيرة، ثم ننفذها بالتتابع وبفواصل زمنية حتى لا يحدث تقطيع
  /// أثناء أول رسم أو أول تمرير للمستخدم.
  static void startBackgroundServices() {
    if (_backgroundStarted) return;
    _backgroundStarted = true;
    unawaited(_runBackgroundServices());
  }

  static Future<void> _runBackgroundServices() async {
    await Future<void>.delayed(const Duration(milliseconds: 1800));

    await _runSafely('timezone', () async {
      await TimezoneService.ensureInitialized();
    });
    await _runSafely(
      'prayer notifications',
      () => AzanNotificationService().initialize(),
      400,
    );

    await _runSafely('azkar preload', () => AzkarRepo.preloadAllAzkar(), 500);

    await _runSafely(
      'azkar notifications',
      () => AzkarNotificationService().initialize(),
      500,
    );

    await _runSafely(
      'firebase',
      _initializeFirebaseInBackground,
      600,
    );

    await _runSafely(
      'supabase',
      _initializeSupabaseInBackground,
      800,
    );
  }

  static Future<void> _runSafely(
    String name,
    Future<void> Function() action, [
    int gapMs = 0,
  ]) async {
    try {
      debugPrint('📦 [AppInit] Starting $name...');
      await action();
    } catch (e) {
      debugPrint('⚠️ [AppInit] $name failed (non-critical): $e');
    }
    if (gapMs > 0) {
      await Future<void>.delayed(Duration(milliseconds: gapMs));
    }
  }

  static Future<void> _initializeFirebaseInBackground() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        ).timeout(const Duration(seconds: 8));
        debugPrint('✅ [AppInit] Firebase initialized');
      } else {
        debugPrint('ℹ️ [AppInit] Firebase already initialized');
      }
    } catch (e) {
      debugPrint('⚠️ [AppInit] Firebase init error (non-critical): $e');
    }
  }

  static Future<void> _initializeSupabaseInBackground() async {
    if (SupabaseClientWrapper.isInitialized) return;
    try {
      await SupabaseClientWrapper.init().timeout(const Duration(seconds: 8));
      try {
        setupCommunityInjector();
      } catch (e) {
        debugPrint('⚠️ [AppInit] Community injector error: $e');
      }
      debugPrint('✅ [AppInit] Supabase & Community initialized');
    } catch (e) {
      debugPrint('⚠️ [AppInit] Supabase failed (non-critical): $e');
    }
  }

  @visibleForTesting
  static void reset() {
    _isInitialized = false;
    _backgroundStarted = false;
    _initFuture = null;
  }
}
