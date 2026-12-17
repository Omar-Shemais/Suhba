import 'package:hive_flutter/hive_flutter.dart';

class CacheHelper {
  static final Map<String, Future<Box>> _openingBoxes = {};

  static Future<void> init() async {
    await Hive.initFlutter();
  }

  static Future<Box> openBox(String boxName) {
    if (Hive.isBoxOpen(boxName)) {
      return Future.value(Hive.box(boxName));
    }
    // نشارك نفس الـ Future عند فتح نفس الصندوق من أكثر من مكان بالتوازي
    // حتى لا يُفتح مرتين أو يحدث سباق أثناء الإقلاع/الخلفية.
    return _openingBoxes[boxName] ??= Hive.openBox(boxName).whenComplete(() {
      _openingBoxes.remove(boxName);
    });
  }

  static Future<void> saveData<T>({
    required String boxName,
    required String key,
    required T value,
  }) async {
    final box = await openBox(boxName);
    await box.put(key, value);
  }

  static Future<T?> getData<T>({
    required String boxName,
    required String key,
  }) async {
    final box = await openBox(boxName);
    final value = box.get(key);
    if (value == null) return null;
    return value as T?;
  }

  static bool isBoxOpen(String boxName) => Hive.isBoxOpen(boxName);

  static Box? getBox(String boxName) {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box(boxName);
    }
    return null;
  }

  static T? getDataSync<T>({
    required String boxName,
    required String key,
  }) {
    if (Hive.isBoxOpen(boxName)) {
      final box = Hive.box(boxName);
      final value = box.get(key);
      if (value == null) return null;
      return value as T?;
    }
    return null;
  }

  static Future<void> removeData({
    required String boxName,
    required String key,
  }) async {
    final box = await openBox(boxName);
    await box.delete(key);
  }

  static Future<void> clearBox(String boxName) async {
    final box = await openBox(boxName);
    await box.clear();
  }
}
