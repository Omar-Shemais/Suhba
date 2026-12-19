import 'package:islamic_app/core/services/adhan_voice.dart';
import 'package:dio/dio.dart';
import 'package:islamic_app/core/network/dio_client.dart';
import 'package:islamic_app/features/prayer_times/data/repositories/prayer_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_app/core/services/notification_settings_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/core/services/azan_notification_service.dart';
import 'package:islamic_app/features/prayer_times/data/models/prayer_times_model.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Africa/Cairo'));
  });

  test(
    'prayer alarms respect the timetable zone when the phone has another zone',
    () {
      addTearDown(() => tz.setLocalLocation(tz.getLocation('Africa/Cairo')));
      tz.setLocalLocation(tz.getLocation('Asia/Karachi'));

      final timetable = PrayerTimesModel.fromMap({
        'maghrib': '04:59 PM',
        'prayerDate': '2026-12-17T00:00:00.000Z',
        'timeZone': 'Africa/Cairo',
      });
      final maghrib = AzanNotificationService.upcomingPrayerInstant(
        timetable,
        'maghrib',
        now: DateTime.utc(2026, 12, 17, 6),
      );

      expect(maghrib, isNotNull);
      expect(maghrib!.timeZoneOffset, const Duration(hours: 2));
      expect(maghrib.hour, 16);
      expect(maghrib.minute, 59);
      expect(
        maghrib.isAtSameMomentAs(DateTime.utc(2026, 12, 17, 14, 59)),
        isTrue,
      );
      expect(
        PrayerTimesModel.formatTimeRemaining(
          timetable.maghrib,
          now: DateTime.utc(2026, 12, 17, 6),
          timeZone: timetable.timeZone,
        ),
        '08:59:00',
      );
    },
  );

  test('uses the date and timezone supplied by the prayer timetable', () {
    final timetable = PrayerTimesModel.fromMap({
      'fajr': '05:12 AM',
      'dhuhr': '12:04 PM',
      'prayerDate': '2026-12-17T00:00:00.000Z',
      'cachedDate': '2026-12-16T18:00:00.000Z',
      'timeZone': 'Africa/Cairo',
    });

    final fajr = AzanNotificationService.upcomingPrayerInstant(
      timetable,
      'fajr',
      now: DateTime.utc(2026, 12, 16, 18),
    );
    expect(fajr?.isAtSameMomentAs(DateTime.utc(2026, 12, 17, 3, 12)), isTrue);

    final dhuhr = AzanNotificationService.upcomingPrayerInstant(
      timetable,
      'dhuhr',
      now: DateTime.utc(2026, 12, 17, 4),
    );
    expect(dhuhr?.isAtSameMomentAs(DateTime.utc(2026, 12, 17, 10, 4)), isTrue);
  });

  test('skips an elapsed prayer instead of moving its time to tomorrow', () {
    final timetable = PrayerTimesModel.fromMap({
      'fajr': '05:12 AM',
      'prayerDate': '2026-12-17T00:00:00.000Z',
      'timeZone': 'Africa/Cairo',
    });

    expect(
      AzanNotificationService.upcomingPrayerInstant(
        timetable,
        'fajr',
        now: DateTime.utc(2026, 12, 17, 4),
      ),
      isNull,
    );
  });

  test(
    'disabling a prayer cancels the whole calendar without touching Fajr',
    () async {
      SharedPreferences.setMockInitialValues({});
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final messages = <int>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'cancel') messages.add(call.arguments['id'] as int);
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      await NotificationSettingsManager.setPrayerIndividualEnabled(
        'asr',
        false,
      );
      final asrIds = {
        3,
        13,
        for (
          var slot = 0;
          slot < NotificationSettingsManager.prayerScheduleDays;
          slot++
        )
          20003 + slot * 10,
      };
      expect(messages, unorderedEquals(asrIds));
      messages.clear();

      await NotificationSettingsManager.setPrayerMasterEnabled(false);
      expect(
        messages,
        unorderedEquals([
          for (final id in [2, 3, 4, 5]) ...[
            id,
            id + 10,
            for (
              var slot = 0;
              slot < NotificationSettingsManager.prayerScheduleDays;
              slot++
            )
              20000 + id + slot * 10,
          ],
        ]),
      );
    },
  );

  test('Cairo summer times use daylight saving offset', () {
    final timetable = PrayerTimesModel.fromMap({
      'fajr': '04:15 AM',
      'prayerDate': '2026-07-10T00:00:00.000Z',
      'timeZone': 'Africa/Cairo',
    });
    final instant = AzanNotificationService.upcomingPrayerInstant(
      timetable,
      'fajr',
      now: DateTime.utc(2026, 7, 9),
    );
    expect(instant?.isAtSameMomentAs(DateTime.utc(2026, 7, 10, 1, 15)), isTrue);
  });

  test(
    'the calendar uses exact dates across months and reuses a scoped offline cache',
    () async {
      SharedPreferences.setMockInitialValues({});
      final paths = <String>[];
      Map<String, dynamic> day(String date, String fajr) => {
        'timings': {
          'Fajr': fajr,
          'Sunrise': '06:45',
          'Dhuhr': '12:05',
          'Asr': '15:00',
          'Maghrib': '17:30',
          'Isha': '19:00',
        },
        'meta': {'timezone': 'Africa/Cairo'},
        'date': {
          'gregorian': {
            'date': date,
            'weekday': {'en': 'Thursday'},
          },
          'hijri': {
            'day': '2',
            'month': {'ar': 'رجب', 'en': 'Rajab'},
            'year': '1448',
            'weekday': {'ar': 'الخميس'},
          },
        },
      };
      final interceptor = InterceptorsWrapper(
        onRequest: (request, handler) {
          paths.add(request.uri.path);
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'data': request.uri.path.endsWith('/12')
                    ? [day('30-12-2026', '05:10'), day('31-12-2026', '05:11')]
                    : [day('01-01-2027', '05:12'), day('02-01-2027', '05:13')],
              },
            ),
          );
        },
      );
      final interceptors = DioClient.instance.dio.interceptors;
      interceptors.add(interceptor);
      addTearDown(() => interceptors.remove(interceptor));

      final repository = PrayerRepositoryImpl();
      Future<List<PrayerTimesModel>> load() => repository.getPrayerSchedule(
        start: DateTime.utc(2026, 12, 31),
        days: 2,
        latitude: 30,
        longitude: 31,
      );
      final simultaneous = await Future.wait([load(), load()]);
      final days = simultaneous.first;
      expect(identical(days.first, simultaneous.last.first), isTrue);
      expect(days.map((day) => day.prayerDate), [
        DateTime.utc(2026, 12, 31),
        DateTime.utc(2027),
      ]);
      expect(days.map((day) => day.fajr), ['05:11 AM', '05:12 AM']);
      expect(paths, hasLength(2));
      expect(
        (await load()).map((day) => day.fajr),
        days.map((day) => day.fajr),
      );
      expect(paths, hasLength(2));

      final offline = await PrayerRepositoryImpl().getPrayerSchedule(
        start: DateTime.utc(2026, 12, 31),
        days: 2,
        allowNetwork: false,
        latitude: 30,
        longitude: 31,
      );
      expect(offline.map((day) => day.fajr), days.map((day) => day.fajr));
      expect(paths, hasLength(2));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('prayer_calculation_method_id', 4);
      await load();
      expect(paths, hasLength(4));
    },
  );

  test(
    'native schedules use distinct dated IDs and the selected offline sound',
    () async {
      SharedPreferences.setMockInitialValues({
        'notif_prayers_master_enabled': false,
      });
      await AdhanVoice.mustafaIsmail.select();
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final scheduled = <Map<dynamic, dynamic>>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'canScheduleExactNotifications') return true;
        if (call.method == 'pendingNotificationRequests') return <dynamic>[];
        if (call.method == 'zonedSchedule' &&
            (call.arguments['payload'] as String?)?.startsWith(
                  'prayer_time_fajr|',
                ) ==
                true) {
          scheduled.add(call.arguments as Map<dynamic, dynamic>);
        }
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      final now = DateTime.now();
      final nextDay = DateTime.utc(now.year, now.month, now.day + 2);
      final followingDay = nextDay.add(const Duration(days: 1));
      await AzanNotificationService().schedulePrayerNotifications([
        for (final (date, time) in [
          (nextDay, '05:12 AM'),
          (followingDay, '05:14 AM'),
        ])
          PrayerTimesModel.fromMap({
            'fajr': time,
            'prayerDate': date.toIso8601String(),
            'timeZone': 'Africa/Cairo',
          }),
      ]);

      expect(scheduled, hasLength(2));
      expect(scheduled.map((request) => request['id']).toSet(), hasLength(2));
      expect(
        scheduled.map((request) => request['timeZoneName']),
        everyElement('Africa/Cairo'),
      );
      expect(scheduled.first['scheduledDateTime'], contains('T05:12'));
      expect(scheduled.last['scheduledDateTime'], contains('T05:14'));
      for (final request in scheduled) {
        final platform = request['platformSpecifics'] as Map;
        expect(platform['sound'], 'azan_mustafa_ismail');
        expect(platform['channelId'], 'prayer_times_azan_mustafa_ismail');
      }
    },
  );

  test(
    'retries rejected alarms and restores missing alarms for an unchanged calendar',
    () async {
      SharedPreferences.setMockInitialValues({
        'notif_prayers_master_enabled': false,
      });
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      final scheduled = <int, Map<String, Object?>>{};
      var fail = true;
      var permitted = true;
      var calls = 0;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'canScheduleExactNotifications' ||
            call.method == 'areNotificationsEnabled') {
          return permitted;
        }
        if (call.method == 'pendingNotificationRequests') {
          return scheduled.values.toList();
        }
        if (call.method == 'cancel') scheduled.remove(call.arguments['id']);
        if (call.method == 'zonedSchedule' &&
            (call.arguments['payload'] as String?)?.startsWith(
                  'prayer_time_fajr|',
                ) ==
                true) {
          calls++;
          if (fail) throw PlatformException(code: 'exact_alarm_failure');
          final id = call.arguments['id'] as int;
          scheduled[id] = {'id': id, 'payload': call.arguments['payload']};
        }
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      final tomorrow = DateTime.now().add(const Duration(days: 2));
      final dates = [
        PrayerTimesModel.fromMap({
          'fajr': '05:12 AM',
          'prayerDate': tomorrow.toIso8601String(),
          'timeZone': 'Africa/Cairo',
        }),
      ];
      final service = AzanNotificationService();

      await service.schedulePrayerNotifications(dates);
      expect(calls, 1);
      expect(scheduled, isEmpty);
      fail = false;
      await service.schedulePrayerNotifications(dates);
      expect(calls, 2);
      expect(scheduled, hasLength(1));

      await service.schedulePrayerNotifications(dates);
      expect(calls, 2);
      scheduled.clear();
      await service.schedulePrayerNotifications(dates);
      expect(calls, 3);
      expect(scheduled, hasLength(1));

      final updatedDates = [
        ...dates,
        PrayerTimesModel.fromMap({
          'fajr': '05:13 AM',
          'prayerDate': tomorrow.add(const Duration(days: 1)).toIso8601String(),
          'timeZone': 'Africa/Cairo',
        }),
      ];
      await service.schedulePrayerNotifications(updatedDates);
      expect(calls, 4);
      expect(scheduled, hasLength(2));

      await service.schedulePrayerNotifications(updatedDates);
      expect(calls, 4);

      permitted = false;
      await service.schedulePrayerNotifications(updatedDates);
      expect(calls, 4);
      permitted = true;
      await service.schedulePrayerNotifications(updatedDates);
      expect(calls, 6);

      await AdhanVoice.mustafaIsmail.select();
      await service.schedulePrayerNotifications(updatedDates);
      expect(calls, 8);
      expect(
        scheduled.values.every(
          (request) =>
              (request['payload'] as String).endsWith('|azan_mustafa_ismail'),
        ),
        isTrue,
      );
    },
  );
}
