import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/features/quran/presentation/widgets/ayah_rosette.dart';

void main() {
  final fixture =
      Platform.environment['SUHBAH_QURAN_LAYOUT_FIXTURE'] ??
      'assets/data/quran_uthmani.json';
  final surahs = jsonDecode(File(fixture).readAsStringSync()) as List<dynamic>;

  setUpAll(() async {
    final loader = FontLoader('Amiri')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync(),
          ),
        ),
      );
    await loader.load();
  });

  testWidgets(
    'all 6236 ayahs fit the shared RTL layout on narrow and wide phones',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      expect(surahs, hasLength(114));
      var totalAyahs = 0;
      for (final (index, rawSurah) in surahs.indexed) {
        final surah = rawSurah as Map<String, dynamic>;
        expect(surah['number'] ?? surah['id'], index + 1);
        final verses = (surah['ayahs'] ?? surah['verses']) as List<dynamic>;
        expect(
          verses,
          hasLength((surah['numberOfAyahs'] ?? surah['total_verses']) as int),
        );
        totalAyahs += verses.length;

        for (final (verseIndex, verse) in verses.indexed) {
          expect(verse['numberInSurah'] ?? verse['id'], verseIndex + 1);
          expect((verse['text'] as String).trim(), isNotEmpty);
        }

        for (final (width, scale) in [(320.0, 1.5), (430.0, 1.0)]) {
          tester.view.physicalSize = Size(width, 720);
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text.rich(
                    textAlign: TextAlign.justify,
                    TextSpan(
                      children: [
                        for (final verse in verses)
                          buildNumberedAyahSpan(
                            text: (verse['text'] as String).trim(),
                            style: const TextStyle(
                              fontFamily: 'Amiri',
                              fontSize: 27,
                              height: 2.15,
                            ),
                            ayahNumber:
                                (verse['numberInSurah'] ?? verse['id']) as int,
                            isDark: false,
                            isPlaying: false,
                            onTap: () {},
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(find.byType(AyahMedallion), findsNWidgets(verses.length));
          expect(
            tester.takeException(),
            isNull,
            reason: 'Surah ${index + 1} at $width',
          );
        }
      }
      expect(totalAyahs, 6236);
    },
  );

  testWidgets('a standalone sajdah sign stays with the final word and number', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Text.rich(
          buildNumberedAyahSpan(
            text: 'وَٱسْجُدْ وَٱقْتَرِب ۩',
            style: const TextStyle(fontFamily: 'Amiri', fontSize: 26),
            ayahNumber: 19,
            isDark: false,
            isPlaying: false,
            onTap: () {},
          ),
        ),
      ),
    );
    final lastWord = tester.getRect(find.text('وَٱقْتَرِب ۩'));
    final number = tester.getRect(find.byType(AyahMedallion));
    expect(number.center.dy, inInclusiveRange(lastWord.top, lastWord.bottom));
    expect(number.right, lessThanOrEqualTo(lastWord.left));
  });
}
