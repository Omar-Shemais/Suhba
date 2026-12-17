import 'package:flutter/material.dart';
import 'package:islamic_app/core/services/adhan_voice.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/features/settings/presentation/pages/notification_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'NotificationSettingsScreen renders in light mode without error',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(375, 812),
          builder: (context, child) =>
              const MaterialApp(home: NotificationSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إعدادات الإشعارات والتنبيهات'), findsOneWidget);
      expect(find.text('تفعيل كافة الإشعارات'), findsOneWidget);
      expect(find.text('إشعارات الصلوات الخمس'), findsOneWidget);
      expect(find.text('صلاة الفجر'), findsOneWidget);
      expect(find.text('مخصوص'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('صيام الإثنين والخميس'),
        200.0,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('صيام الإثنين والخميس'), findsOneWidget);
    },
  );

  testWidgets('NotificationSettingsScreen renders in dark mode without error', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, child) => const MaterialApp(
          themeMode: ThemeMode.dark,
          home: NotificationSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('إعدادات الإشعارات والتنبيهات'), findsOneWidget);
    expect(find.text('تفعيل كافة الإشعارات'), findsOneWidget);
  });

  testWidgets('opens the voice picker and saves the selected adhan', (
    tester,
  ) async {
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(375, 812),
        builder: (context, child) =>
            const MaterialApp(home: NotificationSettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final voiceSetting = find.widgetWithText(ListTile, 'صوت الأذان');
    await tester.scrollUntilVisible(voiceSetting, 150);
    await tester.tap(voiceSetting);
    await tester.pumpAndSettle();

    final makkah = find.widgetWithText(Card, 'المسجد الحرام');
    expect(
      find.descendant(of: makkah, matching: find.text('معاينة')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: makkah, matching: find.text('اختيار الصوت')),
    );
    await tester.pumpAndSettle();

    expect(await AdhanVoice.selected(), AdhanVoice.makkah);
    expect(find.widgetWithText(ListTile, 'المسجد الحرام'), findsOneWidget);
  });
}
