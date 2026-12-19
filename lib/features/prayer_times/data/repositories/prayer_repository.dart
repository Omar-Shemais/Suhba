// ignore_for_file: empty_catches

import 'dart:convert';
import 'package:dartz/dartz.dart';
import 'package:intl/intl.dart';
import '../models/prayer_times_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_app/core/constants/api_constants.dart';
import 'package:islamic_app/core/network/dio_client.dart';

abstract class PrayerRepository {
  Future<Either<String, PrayerTimesModel>> getPrayerTimes({
    double? latitude,
    double? longitude,
    String? date,
  });

  Future<List<PrayerTimesModel>> getPrayerSchedule({
    required DateTime start,
    required int days,
    bool allowNetwork = true,
    double? latitude,
    double? longitude,
  });

  Future<PrayerTimesModel?> getCachedPrayerTimes();

  /// نسخة متزامنة من الكاش المحفوظ لليوم الحالي لعرض الرئيسية فوراً.
  PrayerTimesModel? getCachedPrayerTimesSync();

  /// تحميل كاش مواقيت اليوم من SharedPreferences الجاهزة مسبقاً بشكل متزامن.
  void preloadCachedPrayerTimes(SharedPreferences prefs);
  Future<void> cachePrayerTimes(PrayerTimesModel prayerTimes);
  Future<bool> shouldUpdatePrayerTimes();
}

class PrayerRepositoryImpl implements PrayerRepository {
  static const String _prayerTimesKey = 'prayer_times_cache';
  static const String _lastUpdateKey = 'last_prayer_update';

  SharedPreferences? _prefs;
  PrayerTimesModel? _memoryCache;
  String? _calendarScope;
  final _calendarMemory = <String, List<PrayerTimesModel>>{};
  final _calendarLoads = <String, Future<List<PrayerTimesModel>>>{};

  Future<SharedPreferences> get _getPrefs async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  @override
  Future<Either<String, PrayerTimesModel>> getPrayerTimes({
    double? latitude,
    double? longitude,
    String? date,
  }) async {
    final format = DateFormat('dd-MM-yyyy', 'en_US');
    final today = format.format(DateTime.now());
    final formattedDate = date ?? today;
    try {
      // ✅ استخدام endpoint الـ timings مع coordinates
      final endpoint = '${ApiConstants.aladhanBase}/timings/$formattedDate';

      final prefs = await _getPrefs;
      final savedMethod = prefs.getInt('prayer_calculation_method_id') ?? 5;

      final response = await DioClient.getData(
        endPoint: endpoint,
        queryParameters: {
          'latitude': latitude ?? 31.0409, // المنصورة (default)
          'longitude': longitude ?? 31.3785,
          'method': savedMethod,
        },
      );

      if (response.statusCode == 200) {
        final prayerTimes = PrayerTimesModel.fromJson(response.data);
        if (formattedDate == today && prayerTimes.isValidForToday()) {
          await cachePrayerTimes(prayerTimes);
        }
        return Right(prayerTimes);
      } else {
        return Left('فشل في جلب مواقيت الصلاة');
      }
    } catch (e) {
      final requestedDay = format.tryParseStrict(formattedDate, true);
      if (requestedDay != null) {
        final cached = await getPrayerSchedule(
          start: requestedDay,
          days: 1,
          allowNetwork: false,
          latitude: latitude,
          longitude: longitude,
        );
        if (cached.isNotEmpty) return Right(cached.single);
      }
      return Left('خطأ في الاتصال: ${e.toString()}');
    }
  }

  @override
  Future<List<PrayerTimesModel>> getPrayerSchedule({
    required DateTime start,
    required int days,
    bool allowNetwork = true,
    double? latitude,
    double? longitude,
  }) async {
    final first = DateTime.utc(start.year, start.month, start.day);
    final end = first.add(Duration(days: days));
    final months = [
      for (
        var month = DateTime.utc(first.year, first.month);
        month.isBefore(end);
        month = DateTime.utc(month.year, month.month + 1)
      )
        month,
    ];
    final prefs = await _getPrefs;
    final method = prefs.getInt('prayer_calculation_method_id') ?? 5;
    final lat = latitude ?? 31.0409;
    final lng = longitude ?? 31.3785;

    final scope = '$lat,$lng,$method';
    if (_calendarScope != scope) {
      _calendarScope = scope;
      _calendarMemory.clear();
    }

    final calendars = await Future.wait(
      months.map((month) {
        final key = 'prayer_calendar_${month.year}_${month.month}';
        final memory = _calendarMemory[key];
        if (memory != null) return Future.value(memory);
        final requestKey = '$scope|$key|$allowNetwork';
        return _calendarLoads.putIfAbsent(requestKey, () async {
          try {
            final models = await _readCalendar(
              prefs,
              month,
              scope,
              key,
              lat,
              lng,
              method,
              allowNetwork,
            );
            if (_calendarScope == scope && models.isNotEmpty) {
              _calendarMemory[key] = models;
            }
            return models;
          } finally {
            _calendarLoads.remove(requestKey);
          }
        });
      }),
    );
    return [
      for (final model in calendars.expand((days) => days))
        if (model.prayerDate case final date?)
          if (!date.isBefore(first) && date.isBefore(end)) model,
    ]..sort((a, b) => a.prayerDate!.compareTo(b.prayerDate!));
  }

  Future<List<PrayerTimesModel>> _readCalendar(
    SharedPreferences prefs,
    DateTime month,
    String scope,
    String key,
    double lat,
    double lng,
    int method,
    bool allowNetwork,
  ) async {
    try {
      final cached = prefs.getString(key);
      if (cached != null) {
        final decoded = jsonDecode(cached) as Map<String, dynamic>;
        if (decoded['scope'] == scope) {
          return (decoded['days'] as List<dynamic>)
              .map(
                (day) => PrayerTimesModel.fromMap(day as Map<String, dynamic>),
              )
              .toList();
        }
      }
      if (!allowNetwork) return [];
      final response = await DioClient.getData(
        endPoint:
            '${ApiConstants.aladhanBase}/calendar/${month.year}/${month.month}',
        queryParameters: {'latitude': lat, 'longitude': lng, 'method': method},
      );
      final payload = response.data as Map<String, dynamic>;
      final models = [
        for (final day in payload['data'] as List<dynamic>)
          PrayerTimesModel.fromJson({'data': day}),
      ];
      if (_calendarScope == scope) {
        await prefs.setString(
          key,
          jsonEncode({
            'scope': scope,
            'days': [for (final model in models) model.toMap()],
          }),
        );
      }
      return models;
    } catch (_) {
      return [];
    }
  }

  @override
  PrayerTimesModel? getCachedPrayerTimesSync() {
    final cached = _memoryCache;
    if (cached != null && cached.isValidForToday()) {
      return cached;
    }
    return null;
  }

  @override
  void preloadCachedPrayerTimes(SharedPreferences prefs) {
    _prefs = prefs;
    try {
      final cachedString = prefs.getString(_prayerTimesKey);
      if (cachedString == null || cachedString.isEmpty) {
        _memoryCache = null;
        return;
      }
      final cachedMap = json.decode(cachedString) as Map<String, dynamic>;
      final prayerTimes = PrayerTimesModel.fromMap(cachedMap);
      _memoryCache = prayerTimes.isValidForToday() ? prayerTimes : null;
    } catch (_) {
      _memoryCache = null;
    }
  }

  @override
  Future<PrayerTimesModel?> getCachedPrayerTimes() async {
    final memory = getCachedPrayerTimesSync();
    if (memory != null) return memory;
    try {
      final prefs = await _getPrefs;
      final cachedString = prefs.getString(_prayerTimesKey);

      if (cachedString == null || cachedString.isEmpty) {
        return null;
      }

      final Map<String, dynamic> cachedMap = json.decode(cachedString);
      final prayerTimes = PrayerTimesModel.fromMap(cachedMap);

      if (prayerTimes.isValidForToday()) {
        _memoryCache = prayerTimes;
        return prayerTimes;
      } else {
        _memoryCache = null;
        await prefs.remove(_prayerTimesKey);
        return null;
      }
    } catch (e) {
      return null;
    }
  }

  @override
  Future<void> cachePrayerTimes(PrayerTimesModel prayerTimes) async {
    // نحدّث الكاش في الذاكرة فوراً قبل الكتابة على القرص حتى تستفيد منه
    // أول شاشة رئيسية بدون انتظار.
    _memoryCache = prayerTimes;
    try {
      final prefs = await _getPrefs;
      final mapData = prayerTimes.toMap();
      final jsonString = json.encode(mapData);

      await prefs.setString(_prayerTimesKey, jsonString);
      await prefs.setString(_lastUpdateKey, DateTime.now().toIso8601String());
    } catch (e) {}
  }

  @override
  Future<bool> shouldUpdatePrayerTimes() async {
    try {
      final prefs = await _getPrefs;
      final lastUpdateString = prefs.getString(_lastUpdateKey);

      if (lastUpdateString == null || lastUpdateString.isEmpty) {
        return true;
      }

      final lastUpdate = DateTime.parse(lastUpdateString);
      final now = DateTime.now();

      final isDifferentDay =
          lastUpdate.year != now.year ||
          lastUpdate.month != now.month ||
          lastUpdate.day != now.day;

      return isDifferentDay;
    } catch (e) {
      return true;
    }
  }

  Future<void> clearCache() async {
    try {
      final prefs = await _getPrefs;
      await prefs.remove(_prayerTimesKey);
      await prefs.remove(_lastUpdateKey);
    } catch (e) {}
  }
}
