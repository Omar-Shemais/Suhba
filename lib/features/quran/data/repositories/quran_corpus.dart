import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/mushaf_models.dart';
import '../models/quran_models.dart';

/// A single local snapshot shared by the surah, section and Mushaf readers.
class QuranCorpus {
  QuranCorpus._({
    required this.surahs,
    required this.surahDetails,
    required this.juzVerses,
    required this.hizbVerses,
    required this.mushafVerses,
    required this.mushafPages,
  });

  static const assetPath = 'assets/data/quran_uthmani.json';
  static QuranCorpus? _cached;
  static Future<QuranCorpus>? _loading;

  static QuranCorpus? get cached => _cached;

  static Future<QuranCorpus> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    return _loading ??= _read().whenComplete(() => _loading = null);
  }

  static Future<QuranCorpus> _read() async {
    final data = await rootBundle.load(assetPath);
    final corpus = await compute(
      parse,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    _cached = corpus;
    return corpus;
  }

  final List<SurahModel> surahs;
  final Map<int, SurahModel> surahDetails;
  final Map<int, List<VerseModel>> juzVerses;
  final Map<int, List<VerseModel>> hizbVerses;
  final List<MushafVerse> mushafVerses;
  final List<MushafPage> mushafPages;

  @visibleForTesting
  static QuranCorpus parse(Uint8List bytes) {
    final source = jsonDecode(utf8.decode(bytes)) as List<dynamic>;
    final surahs = <SurahModel>[];
    final details = <int, SurahModel>{};
    final ajza = <int, List<VerseModel>>{};
    final ahzab = <int, List<VerseModel>>{};
    final mushaf = <MushafVerse>[];
    for (final raw in source) {
      final json = raw as Map<String, dynamic>;
      final surah = SurahModel.fromApiSurah(json);
      final verses = <VerseModel>[];
      for (final rawAyah in json['ayahs'] as List<dynamic>) {
        final ayah = rawAyah as Map<String, dynamic>;
        final verse = VerseModel(
          id: ayah['numberInSurah'] as int,
          text: (ayah['text'] as String).trim(),
          translation: '',
          surahId: surah.id,
          surahName: surah.transliteration,
          surahNameArabic: surah.name,
          juz: ayah['juz'] as int,
          hizbQuarter: ayah['hizbQuarter'] as int,
        );
        verses.add(verse);
        ajza.putIfAbsent(verse.juz!, () => []).add(verse);
        ahzab
            .putIfAbsent((verse.hizbQuarter! - 1) ~/ 4 + 1, () => [])
            .add(verse);
        mushaf.add(
          MushafVerse(
            surahId: surah.id,
            surahName: surah.transliteration,
            surahNameArabic: surah.name,
            verseId: verse.id,
            textArabic: verse.text,
            textEnglish: '',
            isNewSurah: verse.id == 1,
            pageNumber: ayah['page'] as int,
          ),
        );
      }
      surahs.add(surah);
      details[surah.id] = SurahModel.fromApiSurah(
        json,
        List.unmodifiable(verses),
      );
    }
    if (surahs.length != 114 ||
        mushaf.length != 6236 ||
        ajza.length != 30 ||
        ahzab.length != 60 ||
        mushaf.map((verse) => verse.pageNumber).toSet().length != 604) {
      throw const FormatException('Incomplete local Quran data');
    }
    final pages = <int, List<MushafVerse>>{};
    for (final verse in mushaf) {
      pages.putIfAbsent(verse.pageNumber!, () => []).add(verse);
    }
    return QuranCorpus._(
      surahs: List.unmodifiable(surahs),
      surahDetails: Map.unmodifiable(details),
      juzVerses: Map.unmodifiable(
        ajza.map(
          (key, value) => MapEntry(key, List<VerseModel>.unmodifiable(value)),
        ),
      ),
      hizbVerses: Map.unmodifiable(
        ahzab.map(
          (key, value) => MapEntry(key, List<VerseModel>.unmodifiable(value)),
        ),
      ),
      mushafVerses: List.unmodifiable(mushaf),
      mushafPages: List.unmodifiable([
        for (final page in pages.entries)
          MushafPage(
            pageNumber: page.key,
            verses: List.unmodifiable(page.value),
          ),
      ]),
    );
  }
}
