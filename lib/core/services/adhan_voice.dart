import 'package:shared_preferences/shared_preferences.dart';

enum AdhanVoice {
  original('azan', 'عبد الباسط عبد الصمد'),
  makkah(
    'azan_makkah',
    'المسجد الحرام',
    credit: 'Seyfula Islam · CC BY 3.0',
    source:
        'https://commons.wikimedia.org/wiki/File:Adhan,_Great_Mosque_of_Mecca_-_Jan_21,_2013.webm',
    license: 'https://creativecommons.org/licenses/by/3.0/',
  ),
  muhammadRamadanSaad(
    'azan_muhammad_ramadan_saad',
    'محمد رمضان سعد',
  ),
  nasserAlQatami(
    'azan_nasser_al_qatami',
    'ناصر القطامي',
  ),
  mustafaIsmail(
    'azan_mustafa_ismail',
    'مصطفى إسماعيل',
  );

  const AdhanVoice(
    this.resource,
    this.label, {
    this.credit,
    this.source,
    this.license,
  });

  static const _preference = 'selected_adhan_voice';
  final String resource;
  final String label;
  final String? credit;
  final String? source;
  final String? license;

  String get asset => 'assets/audio/$resource.mp3';
  String get iosSound => '$resource.wav';
  String get androidChannel =>
      this == original ? 'prayer_times_adhan' : 'prayer_times_$resource';

  static Future<AdhanVoice> selected() async {
    final prefs = await SharedPreferences.getInstance();
    final resource = prefs.getString(_preference);
    return values.firstWhere(
      (voice) => voice.resource == resource,
      orElse: () => original,
    );
  }

  Future<void> select() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_preference, resource);
  }
}
