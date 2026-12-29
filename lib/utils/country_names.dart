/// Ülke adlarını İngilizce kanonik forma çevirir.
/// UI ve eşleştirmede tek isim kullanılsın (Turkey, not Türkiye).
class CountryNames {
  CountryNames._();

  /// local (lower) → display canonical
  static const Map<String, String> _aliases = {
    'türkiye': 'Turkey',
    'turkiye': 'Turkey',
    'turkey': 'Turkey',
    // sık görülen diğer varyantlar
    'czechia': 'Czech Republic',
    'czech republic': 'Czech Republic',
    'united states': 'USA',
    'united states of america': 'USA',
    'usa': 'USA',
    'korea republic': 'South Korea',
    'korea, south': 'South Korea',
    'south korea': 'South Korea',
    "cote d'ivoire": "Côte d'Ivoire",
    "côte d'ivoire": "Côte d'Ivoire",
    'ivory coast': "Côte d'Ivoire",
    'bosnia-herzegovina': 'Bosnia and Herzegovina',
    'bosnia and herzegovina': 'Bosnia and Herzegovina',
    'holland': 'Netherlands',
    'the netherlands': 'Netherlands',
  };

  static String _key(String raw) {
    return raw
        .trim()
        .toLowerCase()
        .replaceAll('ı', 'i')
        .replaceAll('İ', 'i');
  }

  /// Gösterim / eşleştirme için tek isim.
  static String canonical(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return t;
    return _aliases[_key(t)] ?? t;
  }

  /// Every spelling that canonicalizes to [raw]'s canonical name, canonical
  /// first. Raw data stores e.g. "Türkiye", so SQL lookups must match all of
  /// them rather than the canonical display name alone.
  static List<String> variants(String raw) {
    final c = canonical(raw);
    if (c.isEmpty) return const <String>[];
    final out = <String>[c];
    final seen = <String>{c.toLowerCase()};
    _aliases.forEach((key, value) {
      if (value == c && seen.add(key)) out.add(key);
    });
    return out;
  }

  static List<String> canonicalList(Iterable<String> raw) {
    final out = <String>[];
    final seen = <String>{};
    for (final r in raw) {
      final c = canonical(r);
      if (c.isEmpty) continue;
      if (seen.add(c)) out.add(c);
    }
    return out;
  }

  /// İki ülke adı aynı ülkeyi mi gösteriyor?
  static bool same(String a, String b) =>
      canonical(a).toLowerCase() == canonical(b).toLowerCase();
}

const Map<String, String> _countryNamesTr = {
  'spain': 'İspanya',
  'france': 'Fransa',
  'portugal': 'Portekiz',
  'italy': 'İtalya',
  'netherlands': 'Hollanda',
  'holland': 'Hollanda',
  'the netherlands': 'Hollanda',
  'germany': 'Almanya',
  'brazil': 'Brezilya',
  'england': 'İngiltere',
  'belgium': 'Belçika',
  'argentina': 'Arjantin',
  'denmark': 'Danimarka',
  'turkey': 'Türkiye',
  'türkiye': 'Türkiye',
  'turkiye': 'Türkiye',
  'greece': 'Yunanistan',
  'switzerland': 'İsviçre',
  'serbia': 'Sırbistan',
  'uruguay': 'Uruguay',
  'japan': 'Japonya',
  'colombia': 'Kolombiya',
  'russia': 'Rusya',
  'croatia': 'Hırvatistan',
  "côte d'ivoire": 'Fildişi Sahili',
  "cote d'ivoire": 'Fildişi Sahili',
  'ivory coast': 'Fildişi Sahili',
  'ukraine': 'Ukrayna',
  'senegal': 'Senegal',
  'scotland': 'İskoçya',
  'algeria': 'Cezayir',
  'morocco': 'Fas',
  'poland': 'Polonya',
  'austria': 'Avusturya',
  'nigeria': 'Nijerya',
  'mexico': 'Meksika',
  'sweden': 'İsveç',
  'ghana': 'Gana',
  'cameroon': 'Kamerun',
  'bosnia and herzegovina': 'Bosna-Hersek',
  'bosnia-herzegovina': 'Bosna-Hersek',
  'dr congo': 'Kongo DC',
  'congo dr': 'Kongo DC',
  'democratic republic of the congo': 'Kongo DC',
  'slovakia': 'Slovakya',
  'norway': 'Norveç',
  'guinea': 'Gine',
  'hungary': 'Macaristan',
  'kosovo': 'Kosova',
  'canada': 'Kanada',
  'ecuador': 'Ekvador',
  'egypt': 'Mısır',
  'montenegro': 'Karadağ',
  'iran': 'İran',
  'czech republic': 'Çekya',
  'czechia': 'Çekya',
  'slovenia': 'Slovenya',
  'chile': 'Şili',
  'venezuela': 'Venezuela',
  'ireland': 'İrlanda',
  'republic of ireland': 'İrlanda',
  'iceland': 'İzlanda',
  'usa': 'ABD',
  'united states': 'ABD',
  'united states of america': 'ABD',
  'gabon': 'Gabon',
  'finland': 'Finlandiya',
  'costa rica': 'Kosta Rika',
  'northern ireland': 'Kuzey İrlanda',
  'australia': 'Avustralya',
  'angola': 'Angola',
  'cape verde': 'Yeşil Burun Adaları',
  'cape verde islands': 'Yeşil Burun Adaları',
  'romania': 'Romanya',
  'togo': 'Togo',
  'tunisia': 'Tunus',
  'mali': 'Mali',
  'suriname': 'Surinam',
  'albania': 'Arnavutluk',
  'peru': 'Peru',
  'burkina faso': 'Burkina Faso',
  'new zealand': 'Yeni Zelanda',
  'tanzania': 'Tanzanya',
  'benin': 'Benin',
  'paraguay': 'Paraguay',
  'jamaica': 'Jamaika',
  'congo': 'Kongo',
  'central african republic': 'Orta Afrika Cumhuriyeti',
  'belarus': 'Belarus',
  'armenia': 'Ermenistan',
  'israel': 'İsrail',
  'equatorial guinea': 'Ekvator Ginesi',
  'uzbekistan': 'Özbekistan',
  'georgia': 'Gürcistan',
  'north macedonia': 'Kuzey Makedonya',
  'macedonia': 'Kuzey Makedonya',
  'wales': 'Galler',
  'south korea': 'Güney Kore',
  'korea republic': 'Güney Kore',
  'korea': 'Güney Kore',
  'korea, south': 'Güney Kore',
  'korea, north': 'Kuzey Kore',
  'north korea': 'Kuzey Kore',
  'bulgaria': 'Bulgaristan',
  'lithuania': 'Litvanya',
  'latvia': 'Letonya',
  'estonia': 'Estonya',
  'zambia': 'Zambiya',
  'zimbabwe': 'Zimbabve',
  'kenya': 'Kenya',
  'south africa': 'Güney Afrika',
  'saudi arabia': 'Suudi Arabistan',
  'qatar': 'Katar',
  'china': 'Çin',
  'china pr': 'Çin',
  'bolivia': 'Bolivya',
  'honduras': 'Honduras',
  'panama': 'Panama',
  'haiti': 'Haiti',
  'guinea-bissau': 'Gine-Bissau',
  'sierra leone': 'Sierra Leone',
  'gambia': 'Gambiya',
  'the gambia': 'Gambiya',
  'mozambique': 'Mozambik',
  'cyprus': 'Kıbrıs',
  'luxembourg': 'Lüksemburg',
  'moldova': 'Moldova',
  'azerbaijan': 'Azerbaycan',
  'kazakhstan': 'Kazakistan',
  'iraq': 'Irak',
  'syria': 'Suriye',
  'jordan': 'Ürdün',
  'lebanon': 'Lübnan',
  'libya': 'Libya',
  'sudan': 'Sudan',
  'ethiopia': 'Etiyopya',
  'uganda': 'Uganda',
  'madagascar': 'Madagaskar',
  'comoros': 'Komorlar',
  'mauritania': 'Moritanya',
  'niger': 'Nijer',
  'curaçao': 'Curaçao',
  'curacao': 'Curaçao',
  'afghanistan': 'Afganistan',
  'andorra': 'Andorra',
  'antigua and barbuda': 'Antigua ve Barbuda',
  'aruba': 'Aruba',
  'bahrain': 'Bahreyn',
  'bangladesh': 'Bangladeş',
  'barbados': 'Barbados',
  'belize': 'Belize',
  'bermuda': 'Bermuda',
  'british virgin islands': 'Britanya Virjin Adaları',
  'burundi': 'Burundi',
  'chad': 'Çad',
  'cuba': 'Küba',
  'dominica': 'Dominika',
  'dominican republic': 'Dominik Cumhuriyeti',
  'el salvador': 'El Salvador',
  'faroe islands': 'Faroe Adaları',
  'french guiana': 'Fransız Guyanası',
  'gibraltar': 'Cebelitarık',
  'greenland': 'Grönland',
  'grenada': 'Grenada',
  'guadeloupe': 'Guadeloupe',
  'guam': 'Guam',
  'guatemala': 'Guatemala',
  'guernsey': 'Guernsey',
  'guyana': 'Guyana',
  'hongkong': 'Hong Kong',
  'hong kong': 'Hong Kong',
  'india': 'Hindistan',
  'indonesia': 'Endonezya',
  'isle of man': 'Man Adası',
  'kyrgyzstan': 'Kırgızistan',
  'laos': 'Laos',
  'lesotho': 'Lesotho',
  'liberia': 'Liberya',
  'liechtenstein': 'Lihtenştayn',
  'malawi': 'Malavi',
  'malaysia': 'Malezya',
  'malta': 'Malta',
  'martinique': 'Martinik',
  'mauritius': 'Mauritius',
  'montserrat': 'Montserrat',
  'namibia': 'Namibya',
  'neukaledonien': 'Yeni Kaledonya',
  'new caledonia': 'Yeni Kaledonya',
  'nicaragua': 'Nikaragua',
  'oman': 'Umman',
  'pakistan': 'Pakistan',
  'palestine': 'Filistin',
  'philippines': 'Filipinler',
  'puerto rico': 'Porto Riko',
  'rwanda': 'Ruanda',
  'réunion': 'Réunion',
  'saint-martin': 'Saint-Martin',
  'san marino': 'San Marino',
  'sao tome and principe': 'São Tomé ve Príncipe',
  'seychelles': 'Seyşeller',
  'sint maarten': 'Sint Maarten',
  'somalia': 'Somali',
  'southern sudan': 'Güney Sudan',
  'st lucia': 'Saint Lucia',
  'st. lucia': 'Saint Lucia',
  'st. kitts & nevis': 'Saint Kitts ve Nevis',
  'st. vincent & grenadinen': 'Saint Vincent ve Grenadinler',
  'thailand': 'Tayland',
  'timor-leste': 'Doğu Timor',
  'trinidad and tobago': 'Trinidad ve Tobago',
  'turkmenistan': 'Türkmenistan',
  'turks- and caicosinseln': 'Turks ve Caicos Adaları',
  'uae': 'Birleşik Arap Emirlikleri',
  'united arab emirates': 'Birleşik Arap Emirlikleri',
  'vietnam': 'Vietnam',
  'yemen': 'Yemen',
};

/// Returns the Turkish display name for [raw], falling back to the trimmed input.
String countryNameTr(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  final lower = trimmed.toLowerCase();
  return _countryNamesTr[lower] ??
      _countryNamesTr[CountryNames._key(trimmed)] ??
      _countryNamesTr[CountryNames.canonical(trimmed).toLowerCase()] ??
      trimmed;
}
