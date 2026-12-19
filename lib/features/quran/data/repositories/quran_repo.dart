import '../models/hizb_model.dart';
import '../models/juz_model.dart';
import '../models/quran_models.dart';
import 'quran_corpus.dart';

abstract class QuranRepository {
  Future<List<SurahModel>> getAllSurahs();
  Future<SurahModel> getSurahById(int id);
  Future<List<SurahModel>> searchSurahs(String query);
  Future<QuranSectionModel> getJuzDetail(int juzNumber);
  Future<QuranSectionModel> getHizbDetail(int hizbNumber);

  // Synchronous cache checks for 0ms instant loading
  List<SurahModel>? getCachedSurahs();
  SurahModel? getCachedSurahById(int id);
  QuranSectionModel? getCachedJuzDetail(int juzNumber);
  QuranSectionModel? getCachedHizbDetail(int hizbNumber);
}

class QuranRepositoryImpl implements QuranRepository {
  final _juzCache = <int, QuranSectionModel>{};
  final _hizbCache = <int, QuranSectionModel>{};

  @override
  List<SurahModel>? getCachedSurahs() => QuranCorpus.cached?.surahs;

  @override
  SurahModel? getCachedSurahById(int id) =>
      QuranCorpus.cached?.surahDetails[id];

  @override
  QuranSectionModel? getCachedJuzDetail(int juzNumber) {
    final corpus = QuranCorpus.cached;
    if (corpus == null || !corpus.juzVerses.containsKey(juzNumber)) return null;
    return _juzCache.putIfAbsent(juzNumber, () {
      final item = JuzItem.ajza[juzNumber - 1];
      final verses = corpus.juzVerses[juzNumber]!;
      return _section(corpus, juzNumber, item.name, verses);
    });
  }

  @override
  QuranSectionModel? getCachedHizbDetail(int hizbNumber) {
    final corpus = QuranCorpus.cached;
    if (corpus == null || !corpus.hizbVerses.containsKey(hizbNumber)) {
      return null;
    }
    return _hizbCache.putIfAbsent(hizbNumber, () {
      final item = HizbItem.ahzab[hizbNumber - 1];
      final verses = corpus.hizbVerses[hizbNumber]!;
      final juzNumber = (hizbNumber - 1) ~/ 2 + 1;
      final first = verses.first;
      final name = first.surahNameArabic!
          .replaceAll('سورة ', '')
          .replaceAll('سُورَةُ ', '');
      return QuranSectionModel(
        number: hizbNumber,
        title: item.name,
        subtitle: 'سورة $name (آية ${first.id}) • الجزء $juzNumber',
        verses: verses,
        surahsMap: getCachedJuzDetail(juzNumber)!.surahsMap,
      );
    });
  }

  QuranSectionModel _section(
    QuranCorpus corpus,
    int number,
    String title,
    List<VerseModel> verses,
  ) {
    final first = verses.first;
    final last = verses.last;
    String name(VerseModel verse) => (verse.surahNameArabic ?? '')
        .replaceAll('سورة', '')
        .replaceAll('سُورَةُ', '')
        .trim();
    return QuranSectionModel(
      number: number,
      title: title,
      subtitle:
          'من سورة ${name(first)} (آية ${first.id}) إلى سورة ${name(last)} (آية ${last.id})',
      verses: verses,
      surahsMap: {
        for (final id in verses.map((verse) => verse.surahId!).toSet())
          id: corpus.surahs[id - 1],
      },
    );
  }

  @override
  Future<List<SurahModel>> getAllSurahs() async =>
      (await QuranCorpus.load()).surahs;

  @override
  Future<SurahModel> getSurahById(int id) async {
    final corpus = await QuranCorpus.load();
    return corpus.surahDetails[id] ?? (throw RangeError.range(id, 1, 114));
  }

  @override
  Future<List<SurahModel>> searchSurahs(String query) async {
    final surahs = await getAllSurahs();
    final lower = query.toLowerCase().trim();
    if (lower.isEmpty) return surahs;
    return surahs
        .where(
          (surah) =>
              surah.name.toLowerCase().contains(lower) ||
              surah.transliteration.toLowerCase().contains(lower) ||
              surah.translation.toLowerCase().contains(lower),
        )
        .toList();
  }

  @override
  Future<QuranSectionModel> getJuzDetail(int juzNumber) async {
    await QuranCorpus.load();
    return getCachedJuzDetail(juzNumber) ??
        (throw RangeError.range(juzNumber, 1, 30));
  }

  @override
  Future<QuranSectionModel> getHizbDetail(int hizbNumber) async {
    await QuranCorpus.load();
    return getCachedHizbDetail(hizbNumber) ??
        (throw RangeError.range(hizbNumber, 1, 60));
  }
}
