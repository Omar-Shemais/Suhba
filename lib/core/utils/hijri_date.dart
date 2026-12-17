import 'package:hijri/hijri_calendar.dart';

/// Central Hijri date conversion using the Umm al-Qura calendar.
///
/// Kept in one place so the calendar screen and notification reminders always
/// agree with each other and with the Hijri date returned by the prayer API.
class HijriDate {
  const HijriDate._();

  static ({int year, int month, int day}) fromGregorian(DateTime date) {
    final hijri = HijriCalendar.fromDate(
      DateTime(date.year, date.month, date.day),
    );
    return (year: hijri.hYear, month: hijri.hMonth, day: hijri.hDay);
  }
}
