import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/core/utils/hijri_date.dart';
import 'package:islamic_app/core/utils/local_prayer_times.dart';
import 'package:islamic_app/features/prayer_times/data/models/prayer_times_model.dart';

int _minutes(String formatted) {
  final parts = formatted.trim().split(' ');
  final hm = parts.first.split(':');
  var hour = int.parse(hm[0]);
  final minute = int.parse(hm[1]);
  final period = parts.length > 1 ? parts[1].toUpperCase() : 'AM';
  if (period == 'PM' && hour != 12) hour += 12;
  if (period == 'AM' && hour == 12) hour = 0;
  return hour * 60 + minute;
}

void main() {
  test('LocalPrayerTimes computes valid ordered times without network', () {
    final model = LocalPrayerTimes.compute(
      latitude: 31.0409,
      longitude: 31.3785,
      date: DateTime(2026, 12, 17),
      method: 5,
    );

    final times = [
      model.fajr,
      model.sunrise,
      model.dhuhr,
      model.asr,
      model.maghrib,
      model.isha,
    ];
    for (final time in times) {
      expect(
        RegExp(r'^\d{2}:\d{2} (AM|PM)$').hasMatch(time),
        isTrue,
        reason: 'Invalid time format: $time',
      );
    }

    final minutes = times.map(_minutes).toList();
    for (var i = 1; i < minutes.length; i++) {
      expect(
        minutes[i],
        greaterThan(minutes[i - 1]),
        reason: '${times[i - 1]} should come before ${times[i]}',
      );
    }

    expect(model.prayerDate, DateTime.utc(2026, 12, 17));
    expect(model.hijriDateAr, contains('رجب'));
    expect(model.weekdayAr, 'الخميس');
  });

  test('LocalPrayerTimes matches Umm al-Qura Hijri date fields', () {
    final hijri = HijriDate.fromGregorian(DateTime(2026, 12, 17));
    final model = LocalPrayerTimes.compute(
      latitude: 21.4225,
      longitude: 39.8262,
      date: DateTime(2026, 12, 17),
      method: 4,
    );

    expect(hijri.year, 1448);
    expect(hijri.month, 7);
    expect(hijri.day, 8);
    expect(model.hijriYear, '${hijri.year}');
    expect(model.hijriDateAr, contains('8 رجب 1448'));
  });

  test('formatTimeRemaining computes hh:mm:ss from next prayer time', () {
    final now = DateTime(2026, 12, 17, 10, 58, 30);
    expect(
      PrayerTimesModel.formatTimeRemaining('11:00 AM', now: now),
      '00:01:30',
    );
    expect(
      PrayerTimesModel.formatTimeRemaining('09:00 AM', now: now),
      '22:01:30',
    );
  });
}
