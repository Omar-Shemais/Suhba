import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_app/features/quran/data/repositories/mushaf_repo.dart';
import 'package:islamic_app/features/quran/data/repositories/quran_corpus.dart';
import 'package:islamic_app/features/quran/data/repositories/quran_repo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all readers share the complete bundled Uthmani data without network',
    () async {
      final repo = QuranRepositoryImpl();
      final mushaf = MushafRepository();

      final results = await Future.wait([
        QuranCorpus.load(),
        QuranCorpus.load(),
      ]);
      expect(identical(results.first, results.last), isTrue);

      final surahs = await repo.getAllSurahs();
      expect(surahs, hasLength(114));
      expect(identical(repo.getCachedSurahs(), surahs), isTrue);
      final verses = await mushaf.loadFullQuran();
      expect(verses, hasLength(6236));
      expect(identical(await mushaf.loadFullQuran(), verses), isTrue);
      final pages = mushaf.paginateVerses(verses);
      expect(
        pages.map((page) => page.pageNumber),
        List.generate(604, (i) => i + 1),
      );

      var count = 0;
      for (final surah in surahs) {
        final detail = await repo.getSurahById(surah.id);
        expect(detail.verses, hasLength(surah.totalVerses));
        expect(identical(detail, repo.getCachedSurahById(surah.id)), isTrue);
        for (final verse in detail.verses) {
          final pageVerse = verses[count++];
          expect(verse.text, pageVerse.textArabic);
          expect(verse.id, pageVerse.verseId);
          expect(verse.surahId, pageVerse.surahId);
        }
      }
      expect(count, 6236);

      count = 0;
      for (var juz = 1; juz <= 30; juz++) {
        final section = await repo.getJuzDetail(juz);
        expect(identical(section, repo.getCachedJuzDetail(juz)), isTrue);
        expect(section.verses.every((verse) => verse.juz == juz), isTrue);
        count += section.verses.length;
      }
      expect(count, 6236);

      count = 0;
      for (var hizb = 1; hizb <= 60; hizb++) {
        final section = await repo.getHizbDetail(hizb);
        expect(
          section.verses.every(
            (verse) => (verse.hizbQuarter! - 1) ~/ 4 + 1 == hizb,
          ),
          isTrue,
        );
        count += section.verses.length;
      }
      expect(count, 6236);
    },
  );
}
