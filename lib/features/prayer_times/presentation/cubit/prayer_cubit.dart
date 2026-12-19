import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../data/models/prayer_times_model.dart';
import '../../data/repositories/prayer_repository.dart';
import 'package:islamic_app/core/services/location_service.dart';
import 'package:islamic_app/core/network/connectivity_helper.dart';
import 'package:islamic_app/core/utils/local_prayer_times.dart';
import 'package:islamic_app/core/services/azan_notification_service.dart';
import 'package:islamic_app/core/services/notification_settings_manager.dart';
import 'package:islamic_app/core/services/timezone_service.dart';
import 'package:islamic_app/features/azkar/services/azkar_notification_service.dart';

part 'prayer_state.dart';

class PrayerCubit extends Cubit<PrayerState> {
  final PrayerRepository repository;
  final LocationService locationService = LocationService();
  final AzanNotificationService notificationService = AzanNotificationService();

  late final AppLifecycleListener _lifecycle;
  Timer? _updateTimer;
  Timer? _locationTimer;
  Timer? _scheduleDebounceTimer;
  Timer? _networkSyncTimer;
  String _currentCity = 'Mansoura';
  String _currentCountry = 'Egypt';
  double? _currentLatitude;
  double? _currentLongitude;

  PrayerLoaded? _lastSuccessfulState;
  int _prayerScheduleRevision = 0;
  Future<void> _pendingPrayerSchedule = Future<void>.value();

  PrayerCubit(this.repository) : super(PrayerInitial()) {
    _lifecycle = AppLifecycleListener(onResume: _refreshPrayerScheduleOnResume);
    // نعرض الكاش المحفوظ لليوم فوراً وبشكل متزامن قبل أي انتظار، فلا تظهر
    // شاشة تحميل ولا وميض عند فتح الرئيسية.
    _seedFromMemoryCache();
    _initializeServices();
  }

  void _seedFromMemoryCache() {
    final cached = repository.getCachedPrayerTimesSync();
    if (cached == null) return;
    final location =
        LocationService.cachedSavedLocation ??
        LocationService.cachedFallbackLocation;
    if (location == null) return;
    final lat = location['latitude'];
    final lng = location['longitude'];
    if (lat is! num || lng is! num) return;
    _currentCity = (location['city'] as String?) ?? _currentCity;
    _currentCountry = (location['country'] as String?) ?? _currentCountry;
    _currentLatitude = lat.toDouble();
    _currentLongitude = lng.toDouble();
    _emitLoaded(cached);
  }

  bool _isSamePrayerModel(PrayerTimesModel a, PrayerTimesModel b) {
    return a.fajr == b.fajr &&
        a.sunrise == b.sunrise &&
        a.dhuhr == b.dhuhr &&
        a.asr == b.asr &&
        a.maghrib == b.maghrib &&
        a.isha == b.isha &&
        a.timeZone == b.timeZone &&
        (a.prayerDate ?? a.cachedDate) == (b.prayerDate ?? b.cachedDate);
  }

  Future<void> _refreshPrayerScheduleOnResume() async {
    final current = _lastSuccessfulState;
    if (current == null || isClosed) return;
    if (current.prayerTimes.isValidForToday()) {
      await _schedulePrayerNotifications(current.prayerTimes);
    } else {
      await loadPrayerTimes(silentUpdate: true);
    }
  }

  /// تهيئة الخدمات
  Future<void> _initializeServices() async {
    try {
      debugPrint('🚀 بدء تهيئة خدمات الصلاة...');

      // ✅ جلب مواقيت الصلاة (كاش محلي فوراً ثم شبكة/حساب محلي).
      // تهيئة الإشعارات تتم لاحقاً في الخلفية ضمن جدولة التنبيهات حتى لا
      // تتنافس مع بناء الواجهة الأولى.
      await loadPrayerTimes();

      // ✅ بدء المؤقتات
      _startAutoUpdateTimer();

      debugPrint('✅ تم تهيئة جميع الخدمات بنجاح');
    } catch (e) {
      debugPrint('❌ خطأ في تهيئة الخدمات: $e');
      emit(PrayerError('فشل تهيئة الخدمات. حاول مرة أخرى.'));
    }
  }

  /// بدء التحديث التلقائي
  void _startAutoUpdateTimer() {
    _updateTimer?.cancel();

    // ✅ فحص كل ساعة
    _updateTimer = Timer.periodic(const Duration(hours: 1), (timer) async {
      await _checkAndUpdateIfNeeded();
    });

    // ✅ فحص الموقع كل 12 ساعة
    _locationTimer?.cancel();
    _locationTimer = Timer.periodic(const Duration(hours: 12), (timer) async {
      await _checkAndUpdateLocation();
    });
  }

  /// التحقق من الحاجة للتحديث
  Future<void> _checkAndUpdateIfNeeded() async {
    try {
      final shouldUpdate = await repository.shouldUpdatePrayerTimes();
      if (shouldUpdate) {
        debugPrint('🔄 حان وقت تحديث مواقيت الصلاة...');
        await loadPrayerTimes(silentUpdate: true);
      }
    } catch (e) {
      debugPrint('❌ خطأ في فحص التحديث: $e');
    }
  }

  /// التحقق من الحاجة لتحديث الموقع
  Future<void> _checkAndUpdateLocation() async {
    try {
      final shouldUpdate = await locationService.shouldUpdateLocation();
      if (shouldUpdate) {
        debugPrint('🔄 حان وقت تحديث الموقع...');
        await refreshLocation();
      }
    } catch (e) {
      debugPrint('❌ خطأ في فحص الموقع: $e');
    }
  }

  /// تحديث الموقع
  Future<void> refreshLocation() async {
    if (_lastSuccessfulState != null) {
      emit(PrayerLocationLoading(_lastSuccessfulState!));
    } else {
      emit(PrayerLoading());
    }

    try {
      debugPrint('📍 جلب الموقع الحالي...');

      final location = await locationService.getCurrentLocation();

      if (location != null) {
        _currentCity = location['city']!;
        _currentCountry = location['country']!;
        _currentLatitude = location['latitude'];
        _currentLongitude = location['longitude'];

        debugPrint('✅ تم الحصول على الموقع: $_currentCity, $_currentCountry');

        await loadPrayerTimes(
          latitude: _currentLatitude,
          longitude: _currentLongitude,
        );
      } else {
        final savedLocation = await locationService.getSavedLocation();
        if (savedLocation != null) {
          _currentCity = savedLocation['city']!;
          _currentCountry = savedLocation['country']!;
          _currentLatitude = savedLocation['latitude'];
          _currentLongitude = savedLocation['longitude'];

          debugPrint('✅ استخدام موقع محفوظ: $_currentCity');
        }

        await loadPrayerTimes(
          latitude: _currentLatitude,
          longitude: _currentLongitude,
        );
      }
    } catch (e) {
      debugPrint('❌ خطأ في تحديث الموقع: $e');
      if (_lastSuccessfulState != null) {
        emit(_lastSuccessfulState!);
      } else {
        emit(PrayerError('فشل تحديث الموقع. تأكد من الاتصال بالإنترنت.'));
      }
    }
  }

  /// جلب مواقيت الصلاة
  Future<void> loadPrayerTimes({
    double? latitude,
    double? longitude,
    bool silentUpdate = false,
    bool forceRefresh = false,
  }) async {
    try {
      if (!silentUpdate && _lastSuccessfulState == null) {
        emit(PrayerLoading());
      }

      debugPrint('📖 جلب مواقيت الصلاة...');

      final hasExplicitLocation = latitude != null && longitude != null;
      // ✅ جلب الموقع إذا لم يكن موجوداً
      if (!hasExplicitLocation) {
        final savedLocation = await locationService.getSavedLocation();
        final savedLat = savedLocation?['latitude'];
        final savedLng = savedLocation?['longitude'];
        if (savedLocation != null && savedLat is num && savedLng is num) {
          _currentCity = (savedLocation['city'] as String?) ?? '';
          _currentCountry = (savedLocation['country'] as String?) ?? '';
          latitude = savedLat.toDouble();
          longitude = savedLng.toDouble();
          debugPrint('📍 استخدام موقع محفوظ: $_currentCity');
        } else {
          // نستخدم موقع المنطقة الزمنية فوراً بدلاً من انتظار GPS/الأذونات
          // حتى تعمل الواجهة بسرعة وبدون إنترنت من أول تشغيل.
          final fallback = await locationService.getFallbackLocation();
          _currentCity = fallback['city'] as String;
          _currentCountry = fallback['country'] as String;
          latitude = (fallback['latitude'] as num).toDouble();
          longitude = (fallback['longitude'] as num).toDouble();
          debugPrint(
            '📍 استخدام موقع تقريبي حسب المنطقة الزمنية: $_currentCity',
          );
        }
      }

      _currentLatitude = latitude;
      _currentLongitude = longitude;

      // ✅ جلب من Cache أولاً (اليوم ثم جدول الشهر المحفوظ)
      PrayerTimesModel? cached;
      if (!hasExplicitLocation && !forceRefresh) {
        cached = await repository.getCachedPrayerTimes();
        if (cached == null) {
          final now = DateTime.now();
          final todayUtc = DateTime.utc(now.year, now.month, now.day);
          final monthCached = await repository.getPrayerSchedule(
            start: todayUtc,
            days: 1,
            allowNetwork: false,
            latitude: latitude,
            longitude: longitude,
          );
          if (monthCached.isNotEmpty) {
            cached = monthCached.first;
          }
        }
      }
      if (cached != null && cached.isValidForToday()) {
        debugPrint('💾 استخدام بيانات محفوظة');
        final current = _lastSuccessfulState?.prayerTimes;
        if (current == null || !_isSamePrayerModel(current, cached)) {
          _emitLoaded(cached);
        } else {
          _scheduleNotificationsDebounced(cached);
        }
        return;
      }

      // ✅ بديل فوري: حساب المواقيت محلياً وعرضها مباشرة حتى قبل جلب الشبكة
      // أو عند عدم توفر إنترنت، فلا تبقى الواجهة عالقة على التحميل.
      final prefs = await SharedPreferences.getInstance();
      final method = prefs.getInt('prayer_calculation_method_id') ?? 5;
      final localModel = LocalPrayerTimes.compute(
        latitude: latitude,
        longitude: longitude,
        date: DateTime.now(),
        method: method,
      );
      debugPrint('🧮 عرض حساب مواقيت الصلاة المحلي فوراً');
      unawaited(repository.cachePrayerTimes(localModel));
      _emitLoaded(localModel);

      // ✅ جلب من API في الخلفية لتحديث المواقيت، لكن ليس أثناء أول إطار
      // للرئيسية: عند أول تشغيل نؤجله قليلاً حتى لا يتنافس فحص الاتصال
      // وطلب الشبكة وتحليل الرد مع بناء الواجهة والتمرير.
      _scheduleNetworkPrayerRefresh(
        latitude: latitude,
        longitude: longitude,
        delay: (hasExplicitLocation || forceRefresh)
            ? Duration.zero
            : const Duration(milliseconds: 4500),
      );
    } catch (e) {
      debugPrint('❌ خطأ غير متوقع: $e');
      if (_lastSuccessfulState != null) {
        emit(_lastSuccessfulState!);
      } else {
        emit(PrayerError('حدث خطأ. حاول مرة أخرى.'));
      }
    }
  }

  void _scheduleNetworkPrayerRefresh({
    required double latitude,
    required double longitude,
    required Duration delay,
  }) {
    _networkSyncTimer?.cancel();
    _networkSyncTimer = Timer(delay, () {
      if (isClosed) return;
      unawaited(_fetchPrayerTimesFromNetwork(latitude, longitude));
    });
  }

  Future<void> _fetchPrayerTimesFromNetwork(
    double latitude,
    double longitude,
  ) async {
    try {
      var connected = true;
      try {
        connected = await ConnectivityHelper().checkConnected();
      } catch (_) {}
      if (isClosed) return;
      if (!connected) {
        debugPrint('📴 لا يوجد اتصال — تم استخدام الحساب المحلي');
        return;
      }

      debugPrint('🌐 جلب من API...');
      final result = await repository.getPrayerTimes(
        latitude: latitude,
        longitude: longitude,
      );

      await result.fold<Future<void>>(
        (error) async {
          debugPrint('⚠️ تعذر التحديث من الشبكة، نستمر بالحساب المحلي: $error');
        },
        (prayerTimes) async {
          if (isClosed) return;
          debugPrint('✅ تم جلب مواقيت الصلاة بنجاح');
          final current = _lastSuccessfulState?.prayerTimes;
          if (current != null && _isSamePrayerModel(current, prayerTimes)) {
            return;
          }
          _emitLoaded(prayerTimes);
        },
      );
    } catch (e) {
      debugPrint('⚠️ تعذر تحديث المواقيت من الشبكة: $e');
    }
  }

  void _emitLoaded(PrayerTimesModel model) {
    if (isClosed) return;
    final prayerList = _getPrayerList(model);
    final loadedState = PrayerLoaded(
      prayerTimes: model,
      prayers: prayerList,
      nextPrayer: _getNextPrayer(prayerList),
      city: _currentCity,
      country: _currentCountry,
    );

    _lastSuccessfulState = loadedState;
    emit(loadedState);

    // جدولة الإشعارات لا تعيق عرض المواقيت، ونؤجلها قليلاً بعد أول إطار
    // حتى لا تتنافس مع بناء الرئيسية وأول تمرير.
    _scheduleNotificationsDebounced(model);
  }

  void _scheduleNotificationsDebounced(PrayerTimesModel model) {
    _scheduleDebounceTimer?.cancel();
    _scheduleDebounceTimer = Timer(const Duration(milliseconds: 3200), () {
      if (isClosed) return;
      unawaited(_schedulePrayerNotifications(model));
    });
  }

  /// جدولة إشعارات الصلاة
  Future<void> _schedulePrayerNotifications(PrayerTimesModel model) async {
    final revision = ++_prayerScheduleRevision;
    try {
      await TimezoneService.ensureInitialized();
      debugPrint('🔔 بدء جدولة إشعارات الصلاة...');

      final date = model.prayerDate ?? model.cachedDate;
      final zone = tz.timeZoneDatabase.locations[model.timeZone];
      final now = DateTime.now();
      final localNow = zone == null ? now : tz.TZDateTime.from(now, zone);
      final start = DateTime.utc(localNow.year, localNow.month, localNow.day);
      final latitude = _currentLatitude;
      final longitude = _currentLongitude;
      final prefs = await SharedPreferences.getInstance();
      final method = prefs.getInt('prayer_calculation_method_id') ?? 5;
      var connected = true;
      try {
        connected = await ConnectivityHelper().checkConnected();
      } catch (_) {}
      final calendar = await repository.getPrayerSchedule(
        latitude: latitude,
        longitude: longitude,
        start: start,
        days: NotificationSettingsManager.prayerScheduleDays,
        allowNetwork: connected,
      );
      final modelDay = DateTime.utc(date.year, date.month, date.day);
      final byDate = {
        if (modelDay == start) start: model,
        for (final day in calendar)
          if (day.prayerDate case final date?) date: day,
      };
      if (latitude != null && longitude != null) {
        for (
          var i = 0;
          i < NotificationSettingsManager.prayerScheduleDays;
          i++
        ) {
          final day = start.add(Duration(days: i));
          byDate.putIfAbsent(
            day,
            () => LocalPrayerTimes.compute(
              latitude: latitude,
              longitude: longitude,
              date: day,
              method: method,
              timeZone: zone,
            ),
          );
        }
      }
      final dates = byDate.values.toList()
        ..sort(
          (a, b) => (a.prayerDate ?? a.cachedDate).compareTo(
            b.prayerDate ?? b.cachedDate,
          ),
        );
      if (dates.isEmpty) return;

      _pendingPrayerSchedule = _pendingPrayerSchedule
          .then((_) async {
            if (isClosed || revision != _prayerScheduleRevision) return;

            await notificationService.initialize();
            if (isClosed || revision != _prayerScheduleRevision) return;

            await notificationService.schedulePrayerNotifications(dates);
            await AzkarNotificationService().syncWithPrayerTimes(model);
          })
          .catchError((Object error) {
            debugPrint('❌ خطأ في تطبيق جدولة الصلاة: $error');
          });
      await _pendingPrayerSchedule;
    } catch (e) {
      debugPrint('❌ خطأ في جدولة الإشعارات: $e');
    }
  }

  /// تحديث مواقيت الصلاة (Pull to Refresh)
  Future<void> refreshPrayerTimes() async {
    if (_lastSuccessfulState != null) {
      emit(PrayerRefreshing(_lastSuccessfulState!));
    } else {
      emit(PrayerLoading());
    }

    try {
      final result = await repository.getPrayerTimes(
        latitude: _currentLatitude,
        longitude: _currentLongitude,
      );

      await result.fold<Future<void>>(
        (error) async {
          if (_lastSuccessfulState != null) {
            emit(_lastSuccessfulState!);
          } else {
            emit(PrayerError('لا يوجد اتصال بالإنترنت. حاول مرة أخرى.'));
          }
        },
        (prayerTimes) async {
          final prayerList = _getPrayerList(prayerTimes);
          final loadedState = PrayerLoaded(
            prayerTimes: prayerTimes,
            prayers: prayerList,
            nextPrayer: _getNextPrayer(prayerList),
            city: _currentCity,
            country: _currentCountry,
          );

          _lastSuccessfulState = loadedState;
          emit(loadedState);

          _scheduleNotificationsDebounced(prayerTimes);
        },
      );
    } catch (e) {
      debugPrint('❌ خطأ في التحديث: $e');
      if (_lastSuccessfulState != null) {
        emit(_lastSuccessfulState!);
      }
    }
  }

  /// تحويل الوقت من String إلى DateTime
  DateTime _parseTimeString(String timeString, DateTime now) {
    try {
      final cleanTime = timeString.trim();
      final parts = cleanTime.split(' ');
      if (parts.isEmpty) return now;

      final timePart = parts[0];
      final period = parts.length > 1 ? parts[1].toUpperCase() : '';

      final timeParts = timePart.split(':');
      if (timeParts.length < 2) return now;

      int hour = int.parse(timeParts[0]);
      final minute = int.parse(timeParts[1]);

      if (period == 'PM' && hour != 12) {
        hour += 12;
      } else if (period == 'AM' && hour == 12) {
        hour = 0;
      }

      return now is tz.TZDateTime
          ? tz.TZDateTime(
              now.location,
              now.year,
              now.month,
              now.day,
              hour,
              minute,
            )
          : DateTime(now.year, now.month, now.day, hour, minute);
    } catch (e) {
      return now;
    }
  }

  /// الحصول على قائمة الصلوات
  List<PrayerInfo> _getPrayerList(PrayerTimesModel model) {
    final location = tz.timeZoneDatabase.locations[model.timeZone];
    final now = location == null ? DateTime.now() : tz.TZDateTime.now(location);
    final prayers = [
      PrayerInfo(
        name: 'Fajr',
        nameAr: 'الفجر',
        time: model.fajr,
        isPassed: _isPrayerPassed(model.fajr, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
      PrayerInfo(
        name: 'Sunrise',
        nameAr: 'الشروق',
        time: model.sunrise,
        isPassed: _isPrayerPassed(model.sunrise, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
      PrayerInfo(
        name: 'Dhuhr',
        nameAr: 'الظهر',
        time: model.dhuhr,
        isPassed: _isPrayerPassed(model.dhuhr, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
      PrayerInfo(
        name: 'Asr',
        nameAr: 'العصر',
        time: model.asr,
        isPassed: _isPrayerPassed(model.asr, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
      PrayerInfo(
        name: 'Maghrib',
        nameAr: 'المغرب',
        time: model.maghrib,
        isPassed: _isPrayerPassed(model.maghrib, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
      PrayerInfo(
        name: 'Isha',
        nameAr: 'العشاء',
        time: model.isha,
        isPassed: _isPrayerPassed(model.isha, now),
        isNext: false,
        timeZone: model.timeZone,
      ),
    ];

    return prayers;
  }

  bool _isPrayerPassed(String prayerTime, DateTime now) {
    final prayerDateTime = _parseTimeString(prayerTime, now);
    return now.isAfter(prayerDateTime);
  }

  PrayerInfo? _getNextPrayer(List<PrayerInfo> prayers) {
    for (var prayer in prayers) {
      if (!prayer.isPassed) {
        return PrayerInfo(
          name: prayer.name,
          nameAr: prayer.nameAr,
          time: prayer.time,
          isPassed: prayer.isPassed,
          isNext: true,
          timeZone: prayer.timeZone,
        );
      }
    }
    return prayers.first;
  }

  /// حساب الوقت المتبقي للصلاة التالية
  String getTimeRemaining(String prayerTime) =>
      PrayerTimesModel.formatTimeRemaining(prayerTime);

  @override
  Future<void> close() {
    _lifecycle.dispose();
    _locationTimer?.cancel();
    _updateTimer?.cancel();
    _scheduleDebounceTimer?.cancel();
    _networkSyncTimer?.cancel();
    return super.close();
  }
}
