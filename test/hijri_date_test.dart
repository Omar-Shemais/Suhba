import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/core/utils/hijri_date.dart';

void main() {
  test('converts Gregorian dates using the Umm al-Qura calendar', () {
    expect(HijriDate.fromGregorian(DateTime(2026, 12, 17)), (
      year: 1448,
      month: 7,
      day: 8,
    ));
    expect(HijriDate.fromGregorian(DateTime(2026, 2, 18)), (
      year: 1447,
      month: 9,
      day: 1,
    ));
    expect(HijriDate.fromGregorian(DateTime(2025, 3, 1)), (
      year: 1446,
      month: 9,
      day: 1,
    ));
    expect(HijriDate.fromGregorian(DateTime(2028, 2, 26)), (
      year: 1449,
      month: 10,
      day: 1,
    ));
  });
}
