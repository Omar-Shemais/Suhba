import 'dart:convert';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocationService {
  static const String _locationKey = 'saved_location';
  static const String _lastLocationUpdateKey = 'last_location_update';

  static Map<String, dynamic>? _cachedSavedLocation;
  static bool _savedLocationLoaded = false;
  static Map<String, dynamic>? _cachedFallbackLocation;

  /// تحميل الموقع المحفوظ في الذاكرة مرة واحدة أثناء الإقلاع حتى لا ننتظر
  /// قراءة القرص عند بناء الرئيسية.
  static void preloadSavedLocation(SharedPreferences prefs) {
    _cachedSavedLocation = null;
    try {
      final savedString = prefs.getString(_locationKey);
      if (savedString != null && savedString.isNotEmpty) {
        final decoded = json.decode(savedString);
        if (decoded is Map) {
          _cachedSavedLocation = Map<String, dynamic>.from(decoded);
        }
      }
      _savedLocationLoaded = true;
    } catch (_) {
      _cachedSavedLocation = null;
      _savedLocationLoaded = true;
    }

    // نجهّز موقعاً احتياطياً متزامناً من فرق التوقيت فوراً حتى لا ننتظر
    // قناة FlutterTimezone أو GPS عند أول تشغيل أو بدون إنترنت.
    _cachedFallbackLocation ??=
        _fallbackForOffset(DateTime.now().timeZoneOffset.inMinutes);
  }

  static Map<String, dynamic>? get cachedSavedLocation {
    final cached = _cachedSavedLocation;
    return cached == null ? null : Map<String, dynamic>.from(cached);
  }

  static Map<String, dynamic>? get cachedFallbackLocation {
    final cached = _cachedFallbackLocation;
    return cached == null ? null : Map<String, dynamic>.from(cached);
  }

  static const Map<String, Map<String, Object>> _timeZoneFallbacks = {
    'Africa/Cairo': {
      'city': 'Mansoura',
      'country': 'Egypt',
      'latitude': 31.0409,
      'longitude': 31.3785,
    },
    'Africa/Khartoum': {
      'city': 'Khartoum',
      'country': 'Sudan',
      'latitude': 15.5007,
      'longitude': 32.5599,
    },
    'Africa/Tripoli': {
      'city': 'Tripoli',
      'country': 'Libya',
      'latitude': 32.8872,
      'longitude': 13.1913,
    },
    'Africa/Tunis': {
      'city': 'Tunis',
      'country': 'Tunisia',
      'latitude': 36.8065,
      'longitude': 10.1815,
    },
    'Africa/Algiers': {
      'city': 'Algiers',
      'country': 'Algeria',
      'latitude': 36.7538,
      'longitude': 3.0588,
    },
    'Africa/Casablanca': {
      'city': 'Casablanca',
      'country': 'Morocco',
      'latitude': 33.5731,
      'longitude': -7.5898,
    },
    'Africa/Nouakchott': {
      'city': 'Nouakchott',
      'country': 'Mauritania',
      'latitude': 18.0735,
      'longitude': -15.9582,
    },
    'Africa/Mogadishu': {
      'city': 'Mogadishu',
      'country': 'Somalia',
      'latitude': 2.0469,
      'longitude': 45.3182,
    },
    'Africa/Djibouti': {
      'city': 'Djibouti',
      'country': 'Djibouti',
      'latitude': 11.5721,
      'longitude': 43.1456,
    },
    'Africa/Addis_Ababa': {
      'city': 'Addis Ababa',
      'country': 'Ethiopia',
      'latitude': 9.032,
      'longitude': 38.7469,
    },
    'Asia/Riyadh': {
      'city': 'Riyadh',
      'country': 'Saudi Arabia',
      'latitude': 24.7136,
      'longitude': 46.6753,
    },
    'Asia/Dubai': {
      'city': 'Dubai',
      'country': 'United Arab Emirates',
      'latitude': 25.2048,
      'longitude': 55.2708,
    },
    'Asia/Kuwait': {
      'city': 'Kuwait City',
      'country': 'Kuwait',
      'latitude': 29.3759,
      'longitude': 47.9774,
    },
    'Asia/Qatar': {
      'city': 'Doha',
      'country': 'Qatar',
      'latitude': 25.2854,
      'longitude': 51.531,
    },
    'Asia/Bahrain': {
      'city': 'Manama',
      'country': 'Bahrain',
      'latitude': 26.2285,
      'longitude': 50.586,
    },
    'Asia/Muscat': {
      'city': 'Muscat',
      'country': 'Oman',
      'latitude': 23.588,
      'longitude': 58.3829,
    },
    'Asia/Baghdad': {
      'city': 'Baghdad',
      'country': 'Iraq',
      'latitude': 33.3152,
      'longitude': 44.3661,
    },
    'Asia/Amman': {
      'city': 'Amman',
      'country': 'Jordan',
      'latitude': 31.9454,
      'longitude': 35.9284,
    },
    'Asia/Beirut': {
      'city': 'Beirut',
      'country': 'Lebanon',
      'latitude': 33.8938,
      'longitude': 35.5018,
    },
    'Asia/Damascus': {
      'city': 'Damascus',
      'country': 'Syria',
      'latitude': 33.5138,
      'longitude': 36.2765,
    },
    'Asia/Gaza': {
      'city': 'Gaza',
      'country': 'Palestine',
      'latitude': 31.5017,
      'longitude': 34.4668,
    },
    'Asia/Hebron': {
      'city': 'Hebron',
      'country': 'Palestine',
      'latitude': 31.5326,
      'longitude': 35.0998,
    },
    'Asia/Jerusalem': {
      'city': 'Jerusalem',
      'country': 'Palestine',
      'latitude': 31.7683,
      'longitude': 35.2137,
    },
    'Asia/Aden': {
      'city': 'Aden',
      'country': 'Yemen',
      'latitude': 12.7855,
      'longitude': 45.0187,
    },
    'Asia/Sanaa': {
      'city': 'Sanaa',
      'country': 'Yemen',
      'latitude': 15.3694,
      'longitude': 44.191,
    },
    'Asia/Karachi': {
      'city': 'Karachi',
      'country': 'Pakistan',
      'latitude': 24.8607,
      'longitude': 67.0011,
    },
    'Asia/Kolkata': {
      'city': 'New Delhi',
      'country': 'India',
      'latitude': 28.6139,
      'longitude': 77.209,
    },
    'Asia/Calcutta': {
      'city': 'New Delhi',
      'country': 'India',
      'latitude': 28.6139,
      'longitude': 77.209,
    },
    'Asia/Dhaka': {
      'city': 'Dhaka',
      'country': 'Bangladesh',
      'latitude': 23.8103,
      'longitude': 90.4125,
    },
    'Asia/Kathmandu': {
      'city': 'Kathmandu',
      'country': 'Nepal',
      'latitude': 27.7172,
      'longitude': 85.324,
    },
    'Asia/Colombo': {
      'city': 'Colombo',
      'country': 'Sri Lanka',
      'latitude': 6.9271,
      'longitude': 79.8612,
    },
    'Asia/Kabul': {
      'city': 'Kabul',
      'country': 'Afghanistan',
      'latitude': 34.5553,
      'longitude': 69.2075,
    },
    'Asia/Tehran': {
      'city': 'Tehran',
      'country': 'Iran',
      'latitude': 35.6892,
      'longitude': 51.389,
    },
    'Asia/Baku': {
      'city': 'Baku',
      'country': 'Azerbaijan',
      'latitude': 40.4093,
      'longitude': 49.8671,
    },
    'Asia/Tashkent': {
      'city': 'Tashkent',
      'country': 'Uzbekistan',
      'latitude': 41.2995,
      'longitude': 69.2401,
    },
    'Asia/Almaty': {
      'city': 'Almaty',
      'country': 'Kazakhstan',
      'latitude': 43.222,
      'longitude': 76.8512,
    },
    'Asia/Yangon': {
      'city': 'Yangon',
      'country': 'Myanmar',
      'latitude': 16.8409,
      'longitude': 96.1735,
    },
    'Asia/Bangkok': {
      'city': 'Bangkok',
      'country': 'Thailand',
      'latitude': 13.7563,
      'longitude': 100.5018,
    },
    'Asia/Jakarta': {
      'city': 'Jakarta',
      'country': 'Indonesia',
      'latitude': -6.2088,
      'longitude': 106.8456,
    },
    'Asia/Makassar': {
      'city': 'Makassar',
      'country': 'Indonesia',
      'latitude': -5.1477,
      'longitude': 119.4327,
    },
    'Asia/Jayapura': {
      'city': 'Jayapura',
      'country': 'Indonesia',
      'latitude': -2.5916,
      'longitude': 140.669,
    },
    'Asia/Kuala_Lumpur': {
      'city': 'Kuala Lumpur',
      'country': 'Malaysia',
      'latitude': 3.139,
      'longitude': 101.6869,
    },
    'Asia/Singapore': {
      'city': 'Singapore',
      'country': 'Singapore',
      'latitude': 1.3521,
      'longitude': 103.8198,
    },
    'Asia/Shanghai': {
      'city': 'Beijing',
      'country': 'China',
      'latitude': 39.9042,
      'longitude': 116.4074,
    },
    'Asia/Tokyo': {
      'city': 'Tokyo',
      'country': 'Japan',
      'latitude': 35.6762,
      'longitude': 139.6503,
    },
    'Asia/Seoul': {
      'city': 'Seoul',
      'country': 'South Korea',
      'latitude': 37.5665,
      'longitude': 126.978,
    },
    'Europe/Istanbul': {
      'city': 'Istanbul',
      'country': 'Turkey',
      'latitude': 41.0082,
      'longitude': 28.9784,
    },
    'Europe/London': {
      'city': 'London',
      'country': 'United Kingdom',
      'latitude': 51.5074,
      'longitude': -0.1278,
    },
    'Europe/Paris': {
      'city': 'Paris',
      'country': 'France',
      'latitude': 48.8566,
      'longitude': 2.3522,
    },
    'Europe/Berlin': {
      'city': 'Berlin',
      'country': 'Germany',
      'latitude': 52.52,
      'longitude': 13.405,
    },
    'Europe/Moscow': {
      'city': 'Moscow',
      'country': 'Russia',
      'latitude': 55.7558,
      'longitude': 37.6173,
    },
    'America/New_York': {
      'city': 'New York',
      'country': 'United States',
      'latitude': 40.7128,
      'longitude': -74.006,
    },
    'America/Chicago': {
      'city': 'Chicago',
      'country': 'United States',
      'latitude': 41.8781,
      'longitude': -87.6298,
    },
    'America/Denver': {
      'city': 'Denver',
      'country': 'United States',
      'latitude': 39.7392,
      'longitude': -104.9903,
    },
    'America/Los_Angeles': {
      'city': 'Los Angeles',
      'country': 'United States',
      'latitude': 34.0522,
      'longitude': -118.2437,
    },
    'America/Toronto': {
      'city': 'Toronto',
      'country': 'Canada',
      'latitude': 43.6532,
      'longitude': -79.3832,
    },
    'Australia/Sydney': {
      'city': 'Sydney',
      'country': 'Australia',
      'latitude': -33.8688,
      'longitude': 151.2093,
    },
    'Australia/Melbourne': {
      'city': 'Melbourne',
      'country': 'Australia',
      'latitude': -37.8136,
      'longitude': 144.9631,
    },
  };

  static const Map<int, Map<String, Object>> _offsetFallbacks = {
    0: {
      'city': 'London',
      'country': 'United Kingdom',
      'latitude': 51.5074,
      'longitude': -0.1278,
    },
    60: {
      'city': 'Berlin',
      'country': 'Germany',
      'latitude': 52.52,
      'longitude': 13.405,
    },
    120: {
      'city': 'Mansoura',
      'country': 'Egypt',
      'latitude': 31.0409,
      'longitude': 31.3785,
    },
    180: {
      'city': 'Riyadh',
      'country': 'Saudi Arabia',
      'latitude': 24.7136,
      'longitude': 46.6753,
    },
    240: {
      'city': 'Dubai',
      'country': 'United Arab Emirates',
      'latitude': 25.2048,
      'longitude': 55.2708,
    },
    300: {
      'city': 'Karachi',
      'country': 'Pakistan',
      'latitude': 24.8607,
      'longitude': 67.0011,
    },
    330: {
      'city': 'New Delhi',
      'country': 'India',
      'latitude': 28.6139,
      'longitude': 77.209,
    },
    360: {
      'city': 'Dhaka',
      'country': 'Bangladesh',
      'latitude': 23.8103,
      'longitude': 90.4125,
    },
    420: {
      'city': 'Jakarta',
      'country': 'Indonesia',
      'latitude': -6.2088,
      'longitude': 106.8456,
    },
    480: {
      'city': 'Kuala Lumpur',
      'country': 'Malaysia',
      'latitude': 3.139,
      'longitude': 101.6869,
    },
    540: {
      'city': 'Tokyo',
      'country': 'Japan',
      'latitude': 35.6762,
      'longitude': 139.6503,
    },
    600: {
      'city': 'Sydney',
      'country': 'Australia',
      'latitude': -33.8688,
      'longitude': 151.2093,
    },
    -300: {
      'city': 'New York',
      'country': 'United States',
      'latitude': 40.7128,
      'longitude': -74.006,
    },
    -360: {
      'city': 'Chicago',
      'country': 'United States',
      'latitude': 41.8781,
      'longitude': -87.6298,
    },
    -420: {
      'city': 'Denver',
      'country': 'United States',
      'latitude': 39.7392,
      'longitude': -104.9903,
    },
    -480: {
      'city': 'Los Angeles',
      'country': 'United States',
      'latitude': 34.0522,
      'longitude': -118.2437,
    },
  };

  /// موقع تقريبي حسب المنطقة الزمنية للجهاز، يُستخدم فقط عند تعذر تحديد
  /// الموقع الحقيقي حتى لا نستخدم إحداثيات دولة مختلفة عن المستخدم.
  Future<Map<String, dynamic>> getFallbackLocation() async {
    final cachedFallback = _cachedFallbackLocation;
    if (cachedFallback != null) {
      return Map<String, dynamic>.from(cachedFallback);
    }
    Map<String, dynamic> result;
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone().timeout(
        const Duration(milliseconds: 500),
      );
      final matched = _timeZoneFallbacks[tzInfo.identifier];
      if (matched != null) {
        result = Map<String, dynamic>.from(matched);
        _cachedFallbackLocation = result;
        return Map<String, dynamic>.from(result);
      }
    } catch (_) {}

    result = _fallbackForOffset(DateTime.now().timeZoneOffset.inMinutes);
    _cachedFallbackLocation = result;
    return Map<String, dynamic>.from(result);
  }

  /// موقع احتياطي متزامن حسب فرق التوقيت عن UTC (بدون أي استدعاءات async).
  static Map<String, dynamic> _fallbackForOffset(int offsetMinutes) {
    final byOffset = _offsetFallbacks[offsetMinutes];
    if (byOffset != null) {
      return Map<String, dynamic>.from(byOffset);
    }

    // تقدير خط الطول من فرق التوقيت عن UTC كحل أخير.
    final longitude = (offsetMinutes / 4).clamp(-180.0, 180.0).toDouble();
    return {
      'city': 'موقعك الحالي',
      'country': '',
      'latitude': 30.0,
      'longitude': longitude,
    };
  }

  /// التحقق من الصلاحيات والحصول على الموقع
  Future<Map<String, dynamic>?> getCurrentLocation() async {
    try {
      // التحقق من تفعيل خدمات الموقع
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return null;
      }

      // التحقق من صلاحيات الموقع
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          return null;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        return null;
      }

      // الحصول على الموقع الحالي، مع محاولة استخدام آخر موقع معروف عند الفشل
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
      } catch (_) {
        position = null;
      }
      if (position == null) {
        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {
          position = null;
        }
      }
      if (position == null) return null;

      String city = '';
      String country = '';
      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        ).timeout(const Duration(seconds: 2));
        if (placemarks.isNotEmpty) {
          final place = placemarks.first;
          city =
              place.locality ??
              place.subAdministrativeArea ??
              place.administrativeArea ??
              '';
          country = place.country ?? '';
        }
      } catch (_) {
        // فشل تحويل الإحداثيات إلى عنوان لا يجب أن يُلغي الموقع الذي تم الحصول عليه.
      }

      if (city.isEmpty || country.isEmpty) {
        final fallback = await getFallbackLocation();
        if (city.isEmpty) city = fallback['city'] as String;
        if (country.isEmpty) country = fallback['country'] as String;
      }

      // ✅ حفظ الموقع مع الـ Coordinates
      final locationData = {
        'city': city,
        'country': country,
        'latitude': position.latitude,
        'longitude': position.longitude,
      };

      await saveLocation(locationData);

      return locationData;
    } catch (e) {
      return null;
    }
  }

  /// حفظ الموقع في SharedPreferences
  Future<void> saveLocation(Map<String, dynamic> location) async {
    _cachedSavedLocation = Map<String, dynamic>.from(location);
    _savedLocationLoaded = true;
    _cachedFallbackLocation = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_locationKey, json.encode(location));
    await prefs.setString(
      _lastLocationUpdateKey,
      DateTime.now().toIso8601String(),
    );
  }

  /// جلب الموقع المحفوظ
  Future<Map<String, dynamic>?> getSavedLocation() async {
    if (_savedLocationLoaded) {
      final cached = _cachedSavedLocation;
      return cached == null ? null : Map<String, dynamic>.from(cached);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedString = prefs.getString(_locationKey);

      if (savedString != null) {
        final decoded = Map<String, dynamic>.from(
          json.decode(savedString) as Map,
        );
        _cachedSavedLocation = decoded;
        _savedLocationLoaded = true;
        return Map<String, dynamic>.from(decoded);
      }
      _savedLocationLoaded = true;
      return null;
    } catch (e) {
      _savedLocationLoaded = true;
      return null;
    }
  }

  /// التحقق إذا كان يجب تحديث الموقع (مرتين في اليوم)
  Future<bool> shouldUpdateLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastUpdate = prefs.getString(_lastLocationUpdateKey);

      if (lastUpdate == null) return true;

      final lastUpdateDate = DateTime.parse(lastUpdate);
      final now = DateTime.now();
      final difference = now.difference(lastUpdateDate);

      // تحديث كل 12 ساعة (مرتين في اليوم)
      return difference.inHours >= 12;
    } catch (e) {
      return true;
    }
  }

  /// مسح الموقع المحفوظ
  Future<void> clearLocation() async {
    _cachedSavedLocation = null;
    _savedLocationLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_locationKey);
      await prefs.remove(_lastLocationUpdateKey);
    } catch (_) {
      // تجاهل أخطاء مسح البيانات المحفوظة.
    }
  }
}
