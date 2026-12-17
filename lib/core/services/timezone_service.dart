import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_10y.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// تهيئة قاعدة بيانات المناطق الزمنية مرة واحدة فقط ومشاركتها بين كل الخدمات.
///
/// نستخدم `latest_10y` بدلاً من `latest_all` لأنها أخف بكثير في التحميل
/// والذاكرة مع تغطية كافية للسنوات القادمة.
class TimezoneService {
  TimezoneService._();

  static bool _initialized = false;
  static Future<void>? _initFuture;

  static bool get isInitialized => _initialized;

  static Future<void> ensureInitialized() {
    if (_initialized) return Future.value();
    return _initFuture ??= _performInitialize();
  }

  static Future<void> _performInitialize() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final tzInfo = await FlutterTimezone.getLocalTimezone().timeout(
          const Duration(milliseconds: 500),
        );
        tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
      } catch (_) {
        tz.setLocalLocation(
          locationForOffset(DateTime.now().timeZoneOffset),
        );
      }
    } finally {
      _initialized = true;
      _initFuture = null;
    }
  }

  /// موقع زمني احتياطي حسب فرق التوقيت عن UTC عند فشل قراءة معرف الجهاز.
  static tz.Location locationForOffset(Duration offset) {
    if (offset == Duration.zero) return tz.UTC;
    if (offset.inMinutes % 60 == 0) {
      final hours = offset.inHours;
      final name = 'Etc/GMT${hours >= 0 ? '-' : '+'}${hours.abs()}';
      final fixed = tz.timeZoneDatabase.locations[name];
      if (fixed != null) return fixed;
    }
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (tz.TZDateTime.now(location).timeZoneOffset == offset) {
        return location;
      }
    }
    return tz.UTC;
  }
}
