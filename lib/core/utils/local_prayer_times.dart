import 'dart:math' as math;

import 'package:islamic_app/core/utils/hijri_date.dart';
import 'package:islamic_app/features/prayer_times/data/models/prayer_times_model.dart';

/// حساب مواقيت الصلاة محلياً بدون إنترنت.
///
/// يُستخدم فقط كبديل فوري عند عدم توفر اتصال ولا يوجد كاش محلي، حتى يعمل
/// التطبيق من أول تشغيل بدون شبكة. الخوارزمية مبنية على الحساب الفلكي
/// القياسي (PrayTimes) وتدعم طرق الحساب الشائعة في إعدادات التطبيق.
class LocalPrayerTimes {
  const LocalPrayerTimes._();

  static const List<String> _weekdaysAr = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  static const List<String> _hijriMonthsAr = [
    'المحرّم',
    'صفر',
    'ربيع الأول',
    'ربيع الآخر',
    'جمادى الأولى',
    'جمادى الآخرة',
    'رجب',
    'شعبان',
    'رمضان',
    'شوال',
    'ذو القعدة',
    'ذو الحجة',
  ];

  static const List<String> _gregorianMonthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _weekdaysEn = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static PrayerTimesModel compute({
    required double latitude,
    required double longitude,
    required DateTime date,
    int method = 5,
  }) {
    final localDate = DateTime(date.year, date.month, date.day);
    final timeZoneOffset =
        DateTime(date.year, date.month, date.day, 12).timeZoneOffset.inMinutes /
        60.0;

    final params = _paramsForMethod(method);
    final jDate = _julianDate(date.year, date.month, date.day) -
        longitude / (15 * 24);

    double sunPosition(double time) =>
        _sunDeclination(jDate + time / 24.0);

    double sunEquation(double time) {
      final jd = jDate + time / 24.0;
      final d = jd - 2451545.0;
      final g = _fixAngle(357.529 + 0.98560028 * d);
      final q = _fixAngle(280.459 + 0.98564736 * d);
      final l = _fixAngle(
        q + 1.915 * _sinDeg(g) + 0.020 * _sinDeg(2 * g),
      );
      final e = 23.439 - 0.00000036 * d;
      final ra = math.atan2(_cosDeg(e) * _sinDeg(l), _cosDeg(l)) /
          _degToRad(15);
      return q / 15 - _fixHour(ra);
    }

    double midDay(double time) => _fixHour(12 - sunEquation(time));

    double sunAngleTime(
      double angle,
      double time, {
      required bool beforeNoon,
    }) {
      final decl = sunPosition(time);
      final noon = midDay(time);
      final latRad = _degToRad(latitude);
      final declRad = _degToRad(decl);
      final numerator = -_sinDeg(angle) -
          math.sin(declRad) * math.sin(latRad);
      final denominator = math.cos(declRad) * math.cos(latRad);
      if (denominator.abs() < 1e-9) {
        return double.nan;
      }
      final cosH = numerator / denominator;
      if (cosH < -1 || cosH > 1) {
        return double.nan;
      }
      final t = math.acos(cosH) / _degToRad(15);
      return noon + (beforeNoon ? -t : t);
    }

    double asrTime(double factor, double time) {
      final decl = sunPosition(time);
      final angle = -_arccot(
        factor + math.tan(_degToRad((latitude - decl).abs())),
      );
      return sunAngleTime(angle, time, beforeNoon: false);
    }

    double adjust(double utcHours) =>
        utcHours + timeZoneOffset - longitude / 15.0;

    final fajrUtc = sunAngleTime(
      params.fajrAngle,
      5,
      beforeNoon: true,
    );
    final sunriseUtc = sunAngleTime(
      0.833,
      6,
      beforeNoon: true,
    );
    final dhuhrUtc = midDay(12);
    final asrUtc = asrTime(1, 13);
    final sunsetUtc = sunAngleTime(
      0.833,
      18,
      beforeNoon: false,
    );
    var maghribUtc = sunsetUtc + params.maghribMinutes / 60.0;

    double? ishaUtc;
    if (params.ishaMinutes != null) {
      ishaUtc = sunsetUtc + params.ishaMinutes! / 60.0;
    } else {
      final computed = sunAngleTime(
        params.ishaAngle,
        18,
        beforeNoon: false,
      );
      ishaUtc = computed.isNaN ? sunsetUtc + 1.5 : computed;
    }

    var fajr = adjust(fajrUtc);
    var sunrise = adjust(sunriseUtc);
    var dhuhr = adjust(dhuhrUtc);
    var asr = adjust(asrUtc);
    var maghrib = adjust(maghribUtc);
    var isha = adjust(ishaUtc);

    // معالجة المناطق ذات خطوط العرض العالية حيث قد لا تغيب الشمس بما يكفي.
    if (fajr.isNaN) fajr = sunrise - 1.5;
    if (sunrise.isNaN) sunrise = dhuhr - 6;
    if (dhuhr.isNaN) dhuhr = 12;
    if (asr.isNaN) asr = dhuhr + 3.5;
    if (sunsetUtc.isNaN) maghrib = dhuhr + 6;
    if (isha.isNaN) isha = maghrib + 1.5;

    final hijri = HijriDate.fromGregorian(localDate);
    final hijriMonthAr = _hijriMonthsAr[(hijri.month - 1).clamp(0, 11)];
    final weekdayAr = _weekdaysAr[localDate.weekday - 1];
    final weekdayEn = _weekdaysEn[localDate.weekday - 1];
    final readableDate =
        '$weekdayEn ${localDate.day} ${_gregorianMonthsEn[localDate.month - 1]} ${localDate.year}';

    return PrayerTimesModel(
      fajr: _formatTime(fajr),
      sunrise: _formatTime(sunrise),
      dhuhr: _formatTime(dhuhr),
      asr: _formatTime(asr),
      maghrib: _formatTime(maghrib),
      isha: _formatTime(isha),
      date: readableDate,
      hijriDateAr: '${hijri.day} $hijriMonthAr ${hijri.year} هـ',
      hijriDateEn: '${hijri.day} ${hijri.month} ${hijri.year} AH',
      hijriDay: '${hijri.day}',
      hijriMonthAr: hijriMonthAr,
      hijriMonthEn: '${hijri.month}',
      hijriYear: '${hijri.year}',
      weekdayAr: weekdayAr,
      weekdayEn: weekdayEn,
      cachedDate: DateTime.now(),
      prayerDate: DateTime.utc(localDate.year, localDate.month, localDate.day),
      // تترك المنطقة الزمنية فارغة ليستخدم جدولة الإشعارات المنطقة المحلية
      // للجهاز مباشرة دون الاعتماد على شبكة أو خدمة خارجية.
      timeZone: null,
    );
  }

  static _MethodParams _paramsForMethod(int method) {
    switch (method) {
      case 1: // Karachi
        return const _MethodParams(18, 18, null, 0);
      case 2: // ISNA
        return const _MethodParams(15, 15, null, 0);
      case 3: // Muslim World League
        return const _MethodParams(18, 17, null, 0);
      case 4: // Umm al-Qura
        return const _MethodParams(18.5, 0, 90, 0);
      case 5: // Egyptian General Authority of Survey
        return const _MethodParams(19.5, 17.5, null, 0);
      case 8: // Gulf Region
        return const _MethodParams(19.5, 0, 90, 0);
      case 9: // Kuwait
        return const _MethodParams(18, 17.5, null, 0);
      case 10: // Qatar
        return const _MethodParams(18, 0, 90, 0);
      case 11: // Singapore
        return const _MethodParams(20, 18, null, 0);
      case 12: // France (UOIF)
        return const _MethodParams(12, 12, null, 0);
      case 13: // Turkey (Diyanet)
        return const _MethodParams(18, 17, null, 0);
      case 14: // Russia
        return const _MethodParams(16, 15, null, 0);
      case 15: // Moonsighting Committee
        return const _MethodParams(18, 18, null, 0);
      case 16: // Dubai
        return const _MethodParams(18.2, 18.2, null, 0);
      case 17: // JAKIM Malaysia
        return const _MethodParams(20, 18, null, 0);
      case 18: // Tunisia
        return const _MethodParams(18, 18, null, 0);
      case 19: // Algeria
        return const _MethodParams(18, 17, null, 0);
      case 20: // KEMENAG Indonesia
        return const _MethodParams(20, 18, null, 0);
      case 21: // Morocco
        return const _MethodParams(19, 17, null, 0);
      default:
        return const _MethodParams(19.5, 17.5, null, 0);
    }
  }

  static double _julianDate(int year, int month, int day) {
    if (month <= 2) {
      year -= 1;
      month += 12;
    }
    final a = year ~/ 100;
    final b = 2 - a + a ~/ 4;
    return (365.25 * (year + 4716)).floor() +
        (30.6001 * (month + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static double _sunDeclination(double jd) {
    final d = jd - 2451545.0;
    final g = _fixAngle(357.529 + 0.98560028 * d);
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _fixAngle(q + 1.915 * _sinDeg(g) + 0.020 * _sinDeg(2 * g));
    final e = 23.439 - 0.00000036 * d;
    return math.asin(_sinDeg(e) * _sinDeg(l)) / _degToRad(1);
  }

  static double _degToRad(double degrees) => degrees * math.pi / 180.0;

  static double _sinDeg(double degrees) => math.sin(_degToRad(degrees));

  static double _cosDeg(double degrees) => math.cos(_degToRad(degrees));

  static double _fixAngle(double angle) => _fix(angle, 360.0);

  static double _fixHour(double hour) => _fix(hour, 24.0);

  static double _fix(double value, double cycle) {
    final result = value - cycle * (value / cycle).floorToDouble();
    return result < 0 ? result + cycle : result;
  }

  static double _arccot(double x) {
    final angle = math.atan(1.0 / x) / _degToRad(1);
    return angle;
  }

  static String _formatTime(double hours) {
    if (hours.isNaN || hours.isInfinite) return '12:00 AM';
    var normalized = hours % 24;
    if (normalized < 0) normalized += 24;
    var totalMinutes = (normalized * 60).round();
    totalMinutes %= 24 * 60;
    final hour24 = totalMinutes ~/ 60;
    final minute = totalMinutes % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    var hour12 = hour24 % 12;
    if (hour12 == 0) hour12 = 12;
    return '${hour12.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')} $period';
  }
}

class _MethodParams {
  final double fajrAngle;
  final double ishaAngle;
  final int? ishaMinutes;
  final int maghribMinutes;

  const _MethodParams(
    this.fajrAngle,
    this.ishaAngle,
    this.ishaMinutes,
    this.maghribMinutes,
  );
}
