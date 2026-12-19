import 'adhan_voice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:just_audio/just_audio.dart';
import 'package:islamic_app/core/services/notification_settings_manager.dart';
import 'package:islamic_app/core/services/timezone_service.dart';
import 'package:islamic_app/features/prayer_times/data/models/prayer_times_model.dart';

class AzanNotificationService {
  static final AzanNotificationService _instance =
      AzanNotificationService._internal();
  factory AzanNotificationService() => _instance;
  AzanNotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  AudioPlayer? _audioPlayer;
  bool _playerListenerAttached = false;

  static const String _notificationsEnabledKey = 'prayer_notifications_enabled';
  static const String _channelName = 'Prayer Times - أوقات الصلاة';

  bool _isInitialized = false;
  Future<void>? _initializationFuture;

  AudioPlayer _getAudioPlayer() {
    final player = _audioPlayer ??= AudioPlayer();
    if (!_playerListenerAttached) {
      _playerListenerAttached = true;
      player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          _hideAdhanControlNotification();
        }
      });
    }
    return player;
  }

  /// تهيئة الإشعارات (مشتركة بين كل المستدعين ولا تتكرر أثناء التنفيذ)
  Future<void> initialize() {
    if (_isInitialized) return Future.value();
    return _initializationFuture ??= _performInitialize();
  }

  Future<void> _performInitialize() async {
    try {
      debugPrint('🔧 بدء تهيئة خدمة الإشعارات...');

      // ✅ تهيئة المناطق الزمنية مرة واحدة ومشاركتها بين الخدمات
      await TimezoneService.ensureInitialized();

      // ✅ إعداد قناة Android
      final androidChannel = AndroidNotificationChannel(
        AdhanVoice.original.androidChannel,
        _channelName,
        description: 'إشعارات أوقات الصلاة مع صوت الأذان',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('azan'),
        enableVibration: true,
        enableLights: true,
      );

      final androidPlugin = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(androidChannel);
        debugPrint('✅ تم إنشاء قناة Android');
      }

      // ✅ إعدادات التهيئة
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );

      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _notifications.initialize(
        settings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );
      debugPrint('✅ تم تهيئة الإشعارات');

      // ✅ طلب الأذونات (فشل أي إذن لا يجب أن يعطل الخدمة)
      if (androidPlugin != null) {
        try {
          await androidPlugin.requestNotificationsPermission();
        } catch (e) {
          debugPrint('⚠️ تعذر طلب إذن الإشعارات: $e');
        }
        try {
          await androidPlugin.requestExactAlarmsPermission();
        } catch (e) {
          debugPrint('⚠️ تعذر طلب إذن المنبهات الدقيقة: $e');
        }
        debugPrint('✅ تم طلب الأذونات');
      }

      _isInitialized = true;
      debugPrint('✅ تم تهيئة خدمة الإشعارات بنجاح');
    } catch (e) {
      debugPrint('❌ خطأ في تهيئة الإشعارات: $e');
    } finally {
      _initializationFuture = null;
    }
  }

  void _onNotificationTapped(NotificationResponse response) async {
    debugPrint('🔔 تم الضغط على الإشعار: ${response.payload}');

    if (response.actionId == 'stop_adhan' || response.payload == 'stop_adhan') {
      await stopAdhan();
    } else if (response.actionId == 'dismiss') {
      await _notifications.cancel(response.id ?? 0);
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

  static Future<bool> needsExactAlarmPermission() async {
    try {
      return await _android?.canScheduleExactNotifications() == false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> requestExactAlarmPermission() async {
    await _android?.requestExactAlarmsPermission();
  }

  static Future<bool> notificationsDisabled() async {
    try {
      final android = _android;
      if (android != null) {
        return await android.areNotificationsEnabled() == false;
      }
      final ios = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final permissions = await ios?.checkPermissions();
      return permissions != null &&
          !permissions.isEnabled &&
          !permissions.isProvisionalEnabled;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> adhanSoundDisabled(AdhanVoice voice) async {
    try {
      final android = _android;
      if (android != null) {
        final channels = await android.getNotificationChannels();
        return channels?.any(
              (channel) =>
                  channel.id == voice.androidChannel &&
                  (!channel.playSound || channel.importance == Importance.none),
            ) ??
            false;
      }
      final ios = FlutterLocalNotificationsPlugin()
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final permissions = await ios?.checkPermissions();
      return permissions != null && !permissions.isSoundEnabled;
    } catch (_) {
      return false;
    }
  }

  /// جدولة إشعارات الصلاة
  Future<void> schedulePrayerNotifications(List<PrayerTimesModel> dates) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      const repairKey = 'prayer_alarms_need_repair';
      if (!await NotificationSettingsManager.isMasterEnabled() ||
          await needsExactAlarmPermission() ||
          await notificationsDisabled()) {
        await prefs.setBool(repairKey, true);
        return;
      }
      final voice = await AdhanVoice.selected();
      final scheduleDays = NotificationSettingsManager.prayerScheduleDays;
      final relevantDates = dates.take(scheduleDays).toList();
      // The native plugin rewrites its entire alarm cache for each mutation.
      // Compare the saved payloads (including date and sound) before modifying it.
      List<PendingNotificationRequest> pending = [];
      try {
        pending = await _notifications.pendingNotificationRequests();
      } catch (_) {
        // If the platform cache cannot be read, attempt registration again.
      }
      final forceRepair = prefs.getBool(repairKey) ?? false;
      final existing = {
        for (final request in pending)
          if (request.payload?.startsWith('prayer_time_') == true)
            request.id: request.payload!,
      };
      final expected = <int>{};
      final changes =
          <
            ({
              int id,
              String prayer,
              String titleAr,
              String titleEn,
              String emoji,
              tz.TZDateTime time,
              String payload,
            })
          >[];

      debugPrint('🔔 بدء جدولة الإشعارات...');

      final prayers = {
        'fajr': {'name_ar': 'الفجر', 'name_en': 'Fajr', 'emoji': '🌅'},
        'dhuhr': {'name_ar': 'الظهر', 'name_en': 'Dhuhr', 'emoji': '☀️'},
        'asr': {'name_ar': 'العصر', 'name_en': 'Asr', 'emoji': '🌤️'},
        'maghrib': {'name_ar': 'المغرب', 'name_en': 'Maghrib', 'emoji': '🌇'},
        'isha': {'name_ar': 'العشاء', 'name_en': 'Isha', 'emoji': '🌙'},
      };

      final now = DateTime.now();
      for (final entry in prayers.entries) {
        final prayerKey = entry.key;
        if (!await NotificationSettingsManager.shouldSchedulePrayer(
          prayerKey,
        )) {
          continue;
        }

        final prayerId = NotificationSettingsManager.prayerIds[prayerKey]!;
        for (final model in relevantDates) {
          final time = upcomingPrayerInstant(model, prayerKey, now: now);
          if (time == null) continue;
          final slot = NotificationSettingsManager.prayerDaySlot(
            model.prayerDate ?? model.cachedDate,
          );
          final id = NotificationSettingsManager.prayerNotificationId(
            prayerId,
            slot,
          );
          expected.add(id);
          final payload =
              'prayer_time_$prayerKey|${time.millisecondsSinceEpoch}|${time.location.name}|${voice.resource}';
          if (!forceRepair && existing[id] == payload) continue;
          changes.add((
            id: id,
            prayer: prayerKey,
            titleAr: 'حان وقت صلاة ${entry.value['name_ar']}',
            titleEn: '${entry.value['name_en']} Prayer Time',
            emoji: entry.value['emoji']!,
            time: time,
            payload: payload,
          ));
        }
      }

      // Cancel obsolete prayer alarms only; keep other reminder types intact.
      for (final id in existing.keys.where((id) => !expected.contains(id))) {
        await _notifications.cancel(id);
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      changes.sort((a, b) => a.time.compareTo(b.time));

      var scheduledCount = 0;
      for (final change in changes) {
        // Settings may have changed while the calendar was being built.
        if (!await NotificationSettingsManager.shouldSchedulePrayer(
          change.prayer,
        )) {
          continue;
        }
        if (await _scheduleNotification(
          id: change.id,
          voice: voice,
          titleAr: change.titleAr,
          titleEn: change.titleEn,
          emoji: change.emoji,
          scheduledTime: change.time,
          prayerKey: change.prayer,
          payload: change.payload,
        )) {
          scheduledCount++;
          if (!await NotificationSettingsManager.shouldSchedulePrayer(
            change.prayer,
          )) {
            await _notifications.cancel(change.id);
          }
        }
        // Give Flutter and the platform thread a frame between cache writes.
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }

      if (forceRepair && scheduledCount == changes.length) {
        await prefs.remove(repairKey);
      }
      await NotificationSettingsManager.scheduleAllSunanNotifications();
      debugPrint(
        'Prayer alarms: $scheduledCount updated, ${expected.length - changes.length} unchanged, ${changes.length - scheduledCount} not updated.',
      );
    } catch (e) {
      debugPrint('❌ خطأ في جدولة الإشعارات: $e');
    }
  }

  @visibleForTesting
  static tz.TZDateTime? upcomingPrayerInstant(
    PrayerTimesModel model,
    String prayer, {
    required DateTime now,
  }) {
    final time = switch (prayer) {
      'fajr' => model.fajr,
      'dhuhr' => model.dhuhr,
      'asr' => model.asr,
      'maghrib' => model.maghrib,
      _ => model.isha,
    };
    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?:\s+(AM|PM))?$',
      caseSensitive: false,
    ).firstMatch(time.trim());
    if (match == null) return null;

    int hour = int.parse(match[1]!);
    final minute = int.parse(match[2]!);
    final period = match[3]?.toUpperCase();
    if (minute > 59 || hour > 23) return null;
    if (period != null) {
      if (hour < 1 || hour > 12) return null;
      hour = hour % 12 + (period == 'PM' ? 12 : 0);
    }

    final date = model.prayerDate ?? model.cachedDate;
    final location = tz.timeZoneDatabase.locations[model.timeZone];
    final instant = location == null
        ? tz.TZDateTime.from(
            DateTime(date.year, date.month, date.day, hour, minute),
            tz.UTC,
          )
        : tz.TZDateTime(
            location,
            date.year,
            date.month,
            date.day,
            hour,
            minute,
          );
    return instant.isAfter(now) ? instant : null;
  }

  /// جدولة إشعار واحد
  Future<bool> _scheduleNotification({
    required int id,
    required AdhanVoice voice,
    required String titleAr,
    required String titleEn,
    required String emoji,
    required tz.TZDateTime scheduledTime,
    required String prayerKey,
    required String payload,
  }) async {
    try {
      // ✅ Android Details
      final androidDetails = AndroidNotificationDetails(
        voice.androidChannel,
        voice == AdhanVoice.original ? _channelName : 'الأذان · ${voice.label}',
        channelDescription: 'إشعارات أوقات الصلاة مع صوت الأذان',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(voice.resource),
        enableVibration: true,
        enableLights: true,
        color: _getPrayerColor(prayerKey),
        ledColor: _getPrayerColor(prayerKey),
        ledOnMs: 1000,
        ledOffMs: 500,
        fullScreenIntent: true,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        timeoutAfter: const Duration(minutes: 4).inMilliseconds,
        autoCancel: false,
        styleInformation: BigTextStyleInformation(
          '🕌 الله أكبر، الله أكبر\n🤲 حي على الصلاة، حي على الفلاح\n\nAllahu Akbar, Allahu Akbar\nCome to prayer, Come to success',
          contentTitle: '$emoji $titleAr | $titleEn',
          htmlFormatContent: true,
          htmlFormatContentTitle: true,
        ),
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction(
            'dismiss',
            '✅ تم | Dismiss',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      );

      // ✅ iOS Details
      final iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: voice.iosSound,
        subtitle: titleEn,
        threadIdentifier: 'prayer_times',
        interruptionLevel: InterruptionLevel.timeSensitive,
      );

      final details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.zonedSchedule(
        id,
        '$emoji $titleAr',
        titleEn,
        scheduledTime,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,

        payload: payload,
      );
      return true;
    } catch (e) {
      debugPrint('❌ خطأ في جدولة إشعار $titleEn: $e');
      return false;
    }
  }

  /// الحصول على لون الصلاة
  Color _getPrayerColor(String prayerKey) {
    switch (prayerKey) {
      case 'fajr':
        return Colors.lightBlue;
      case 'dhuhr':
        return Colors.orange;
      case 'asr':
        return Colors.amber;
      case 'maghrib':
        return Colors.redAccent;
      case 'isha':
        return Colors.deepPurple;
      default:
        return const Color(0xFF2E7D32);
    }
  }

  /// عرض نوتفكيشن التحكم بالأذان
  Future<void> showAdhanControlNotification() async {
    try {
      const androidDetails = AndroidNotificationDetails(
        'adhan_control',
        'Adhan Control',
        channelDescription: 'Control adhan playback',
        importance: Importance.high,
        priority: Priority.high,
        playSound: false,
        enableVibration: false,
        ongoing: true,
        autoCancel: false,
        color: Color(0xFF2E7D32),
        styleInformation: BigTextStyleInformation(
          'يمكنك إيقاف الأذان من خلال الضغط على الزر أدناه\nYou can stop the Adhan by tapping the button below',
          contentTitle: '🕌 الأذان يُرفع الآن | Adhan is Playing',
          htmlFormatContent: true,
        ),
        actions: <AndroidNotificationAction>[
          AndroidNotificationAction(
            'stop_adhan',
            '⏹️ إيقاف الأذان | Stop Adhan',
            showsUserInterface: true,
          ),
        ],
      );

      const iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: false,
        subtitle: 'Adhan is Playing',
        interruptionLevel: InterruptionLevel.active,
      );

      const details = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      await _notifications.show(
        999,
        '🕌 الأذان يُرفع الآن',
        'Adhan is Playing',
        details,
        payload: 'stop_adhan',
      );
    } catch (e) {
      debugPrint('❌ خطأ في عرض نوتفكيشن التحكم: $e');
    }
  }

  Future<void> _hideAdhanControlNotification() async {
    await _notifications.cancel(999);
  }

  /// تشغيل الأذان من Assets
  Future<void> playAdhan() async {
    try {
      debugPrint('🎵 بدء تشغيل الأذان...');

      final player = _getAudioPlayer();
      await player.stop();
      await player.setAsset((await AdhanVoice.selected()).asset);
      await player.setVolume(1.0);
      await player.play();
      await showAdhanControlNotification();

      debugPrint('✅ تم تشغيل الأذان بنجاح');
    } catch (e) {
      debugPrint('❌ خطأ في تشغيل الأذان: $e');
    }
  }

  /// إيقاف الأذان
  Future<void> stopAdhan() async {
    try {
      debugPrint('⏹️ إيقاف الأذان...');
      final player = _audioPlayer;
      if (player != null) {
        await player.stop();
      }
      await _hideAdhanControlNotification();
      debugPrint('✅ تم إيقاف الأذان');
    } catch (e) {
      debugPrint('❌ خطأ في إيقاف الأذان: $e');
    }
  }

  /// تفعيل/تعطيل الإشعارات
  Future<void> setNotificationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_notificationsEnabledKey, enabled);

      if (!enabled) {
        await _notifications.cancelAll();
        await stopAdhan();
        debugPrint('✅ تم تعطيل الإشعارات');
      } else {
        debugPrint('✅ تم تفعيل الإشعارات');
      }
    } catch (e) {
      debugPrint('❌ خطأ في تغيير حالة الإشعارات: $e');
    }
  }

  /// التحقق من حالة الإشعارات
  Future<bool> isNotificationsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_notificationsEnabledKey) ?? true;
    } catch (e) {
      debugPrint('❌ خطأ في قراءة حالة الإشعارات: $e');
      return true;
    }
  }

  /// إلغاء جميع الإشعارات
  Future<void> cancelAllNotifications() async {
    try {
      await _notifications.cancelAll();
      await stopAdhan();
      debugPrint('✅ تم إلغاء جميع الإشعارات');
    } catch (e) {
      debugPrint('❌ خطأ في إلغاء الإشعارات: $e');
    }
  }

  /// الحصول على الإشعارات المجدولة
  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    try {
      return await _notifications.pendingNotificationRequests();
    } catch (e) {
      debugPrint('❌ خطأ في الحصول على الإشعارات المجدولة: $e');
      return [];
    }
  }

  /// Dispose
  Future<void> dispose() async {
    final player = _audioPlayer;
    if (player != null) {
      await player.dispose();
      _audioPlayer = null;
    }
  }
}
