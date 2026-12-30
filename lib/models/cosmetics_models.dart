import 'economy_models.dart';
import 'meta_boost_models.dart';
import 'store_collection.dart';

const String starterFrameId = 'frame_stadium_ring';
const String starterVsCardId = 'vs_pitch_default';
const String starterStageId = 'stage_pitch_default';
const String starterVictoryId = 'victory_pitch_default';
const int maxEmoteLoadout = 6;
const List<String> defaultEmoteLoadout = [
  'emote_gg',
  'emote_hadi',
  'emote_helal',
  'emote_yok_artik',
];
const Set<String> starterEmoteIds = {
  'emote_gg',
  'emote_hadi',
  'emote_helal',
  'emote_yok_artik',
};
bool isStarterEmoteId(String? id) => id != null && starterEmoteIds.contains(id);

const Set<String> _flagshipFrameIds = {
  'frame_gs_tribun',
  'frame_fb_tribun',
  'frame_bjk_tribun',
  'frame_ts_tribun',
  'frame_ay_yildiz',
  'frame_champion_gold',
  'frame_emerald_night',
  'frame_glacial',
  'frame_sezon_elit',
};

const Set<String> _flagshipVsCardIds = {
  'vs_gs_tribun',
  'vs_fb_tribun',
  'vs_bjk_tribun',
  'vs_ts_tribun',
  'vs_ay_yildiz',
  'vs_champion_gold',
  'vs_emerald_night',
  'vs_glacial',
  'vs_sezon_arena',
};

const Set<String> _flagshipStageIds = {
  'stage_gs_tribun',
  'stage_fb_tribun',
  'stage_bjk_tribun',
  'stage_ts_tribun',
  'stage_ay_yildiz',
  'stage_champion_gold',
  'stage_emerald_night',
  'stage_glacial',
  'stage_sezon_kupa',
};

const Set<String> _flagshipVictoryIds = {
  'victory_gs_tribun',
  'victory_fb_tribun',
  'victory_bjk_tribun',
  'victory_ts_tribun',
  'victory_ay_yildiz',
  'victory_champion_gold',
  'victory_emerald_night',
};

const Set<String> _flagshipEmoteIds = {
  'emote_gg',
  'emote_hadi',
  'emote_helal',
  'emote_yok_artik',
  'emote_eyvah',
  'emote_sezon_atesi',
};

String? defaultFrameAssetPath(String itemId) =>
    _flagshipFrameIds.contains(itemId)
        ? 'assets/cosmetics/frames/$itemId.webp'
        : null;

String? defaultVsCardAssetPath(String itemId) =>
    _flagshipVsCardIds.contains(itemId)
        ? 'assets/cosmetics/vs_cards/$itemId.webp'
        : null;

String? defaultStageAssetPath(String itemId) =>
    _flagshipStageIds.contains(itemId)
        ? 'assets/cosmetics/stages/$itemId.webp'
        : null;

String? defaultVictoryAssetPath(String itemId) =>
    _flagshipVictoryIds.contains(itemId)
        ? 'assets/cosmetics/victories/$itemId.webp'
        : null;

String? defaultEmoteAssetPath(String itemId) =>
    _flagshipEmoteIds.contains(itemId)
        ? 'assets/cosmetics/emotes/$itemId.webp'
        : null;

class CosmeticFrameDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String category;
  final String motif;
  final String? setId;
  final String? assetPath;
  final int primaryColor;
  final int secondaryColor;

  bool get isSeasonPass => unlockSource == 'season_pass';

  const CosmeticFrameDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.category = 'classic',
    this.motif = 'ring',
    this.setId,
    this.assetPath,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticFrameDef.fromMap(Map<String, dynamic> m) {
    final id = m['itemId']?.toString() ?? '';
    return CosmeticFrameDef(
      itemId: id,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'standard',
      priceCoins: _cInt(m['priceCoins']),
      starter: m['starter'] == true,
      unlockSource: m['unlockSource']?.toString() ?? 'shop',
      seasonStep: m['seasonStep'] is num ? (m['seasonStep'] as num).toInt() : null,
      seasonLane: m['seasonLane']?.toString(),
      category: m['category']?.toString() ?? 'classic',
      motif: m['motif']?.toString() ?? 'ring',
      setId: m['setId']?.toString(),
      assetPath: m['assetPath']?.toString() ?? defaultFrameAssetPath(id),
      primaryColor: _hexColor(m['primaryColor'], 0xFF8EA298),
      secondaryColor: _hexColor(m['secondaryColor'], 0xFF4A5E54),
    );
  }
}

class CosmeticVsCardDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String category;
  final String pattern;
  final String? setId;
  final String? assetPath;
  final int primaryColor;
  final int secondaryColor;

  bool get isSeasonPass => unlockSource == 'season_pass';

  const CosmeticVsCardDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.category = 'classic',
    this.pattern = 'pitch',
    this.setId,
    this.assetPath,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticVsCardDef.fromMap(Map<String, dynamic> m) {
    final id = m['itemId']?.toString() ?? '';
    return CosmeticVsCardDef(
      itemId: id,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'standard',
      priceCoins: _cInt(m['priceCoins']),
      starter: m['starter'] == true,
      unlockSource: m['unlockSource']?.toString() ?? 'shop',
      seasonStep: m['seasonStep'] is num ? (m['seasonStep'] as num).toInt() : null,
      seasonLane: m['seasonLane']?.toString(),
      category: m['category']?.toString() ?? 'classic',
      pattern: m['pattern']?.toString() ?? 'pitch',
      setId: m['setId']?.toString(),
      assetPath: m['assetPath']?.toString() ?? defaultVsCardAssetPath(id),
      primaryColor: _hexColor(m['primaryColor'], 0xFF152A22),
      secondaryColor: _hexColor(m['secondaryColor'], 0xFF33E6FF),
    );
  }
}

class CosmeticStageDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String category;
  final String? setId;
  final String? assetPath;
  final int primaryColor;
  final int secondaryColor;

  bool get isSeasonPass => unlockSource == 'season_pass';

  const CosmeticStageDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.category = 'classic',
    this.setId,
    this.assetPath,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticStageDef.fromMap(Map<String, dynamic> m) {
    final id = m['itemId']?.toString() ?? '';
    return CosmeticStageDef(
      itemId: id,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'standard',
      priceCoins: _cInt(m['priceCoins']),
      starter: m['starter'] == true,
      unlockSource: m['unlockSource']?.toString() ?? 'shop',
      seasonStep: m['seasonStep'] is num ? (m['seasonStep'] as num).toInt() : null,
      seasonLane: m['seasonLane']?.toString(),
      category: m['category']?.toString() ?? 'classic',
      setId: m['setId']?.toString(),
      assetPath: m['assetPath']?.toString() ?? defaultStageAssetPath(id),
      primaryColor: _hexColor(m['primaryColor'], 0xFF132920),
      secondaryColor: _hexColor(m['secondaryColor'], 0xFF33E6FF),
    );
  }
}

class CosmeticVictoryDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String category;
  final String effect;
  final String? setId;
  final String? assetPath;
  final int primaryColor;
  final int secondaryColor;

  bool get isSeasonPass => unlockSource == 'season_pass';

  const CosmeticVictoryDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.category = 'classic',
    this.effect = 'burst',
    this.setId,
    this.assetPath,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticVictoryDef.fromMap(Map<String, dynamic> m) {
    final id = m['itemId']?.toString() ?? '';
    return CosmeticVictoryDef(
      itemId: id,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'standard',
      priceCoins: _cInt(m['priceCoins']),
      starter: m['starter'] == true,
      unlockSource: m['unlockSource']?.toString() ?? 'shop',
      seasonStep: m['seasonStep'] is num ? (m['seasonStep'] as num).toInt() : null,
      seasonLane: m['seasonLane']?.toString(),
      category: m['category']?.toString() ?? 'classic',
      effect: m['effect']?.toString() ?? 'burst',
      setId: m['setId']?.toString(),
      assetPath: m['assetPath']?.toString() ?? defaultVictoryAssetPath(id),
      primaryColor: _hexColor(m['primaryColor'], 0xFF152A22),
      secondaryColor: _hexColor(m['secondaryColor'], 0xFF33E6FF),
    );
  }
}

class CosmeticEmoteDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String category;
  final String motif;
  final String? assetPath;
  final int primaryColor;
  final int secondaryColor;

  bool get isSeasonPass => unlockSource == 'season_pass';

  const CosmeticEmoteDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.category = 'classic',
    this.motif = 'handshake',
    this.assetPath,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticEmoteDef.fromMap(Map<String, dynamic> m) {
    final id = m['itemId']?.toString() ?? '';
    return CosmeticEmoteDef(
      itemId: id,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'standard',
      priceCoins: _cInt(m['priceCoins']),
      starter: m['starter'] == true,
      unlockSource: m['unlockSource']?.toString() ?? 'shop',
      seasonStep: m['seasonStep'] is num ? (m['seasonStep'] as num).toInt() : null,
      seasonLane: m['seasonLane']?.toString(),
      category: m['category']?.toString() ?? 'classic',
      motif: m['motif']?.toString() ?? 'handshake',
      assetPath: m['assetPath']?.toString() ?? defaultEmoteAssetPath(id),
      primaryColor: _hexColor(m['primaryColor'], 0xFF132B22),
      secondaryColor: _hexColor(m['secondaryColor'], 0xFF33E6FF),
    );
  }
}

const allCosmeticFrames = <CosmeticFrameDef>[
  CosmeticFrameDef(
    itemId: 'frame_stadium_ring',
    title: 'Stadyum Çemberi',
    subtitle: 'Klasik Linkball çerçevesi',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    motif: 'ring',
    primaryColor: 0xFF8EA298,
    secondaryColor: 0xFF4A5E54,
  ),
  CosmeticFrameDef(
    itemId: 'frame_gs_tribun',
    title: 'Altın Aslan Halesi',
    subtitle: 'Sarı-Kırmızı Tribün özel çerçevesi',
    rarity: 'legendary',
    priceCoins: 450,
    category: 'tribun',
    motif: 'crown',
    setId: 'set_gs',
    assetPath: 'assets/cosmetics/frames/frame_gs_tribun.webp',
    primaryColor: 0xFFE03C31,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticFrameDef(
    itemId: 'frame_fb_tribun',
    title: 'Çubuklu Hale',
    subtitle: 'Sarı-Lacivert Tribün özel çerçevesi',
    rarity: 'legendary',
    priceCoins: 450,
    category: 'tribun',
    motif: 'chevrons',
    setId: 'set_fb',
    assetPath: 'assets/cosmetics/frames/frame_fb_tribun.webp',
    primaryColor: 0xFF1E4DB7,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticFrameDef(
    itemId: 'frame_bjk_tribun',
    title: 'Siyah-Beyaz Kanat',
    subtitle: 'Siyah-Beyaz Tribün özel çerçevesi',
    rarity: 'legendary',
    priceCoins: 450,
    category: 'tribun',
    motif: 'wings',
    setId: 'set_bjk',
    assetPath: 'assets/cosmetics/frames/frame_bjk_tribun.webp',
    primaryColor: 0xFFE5EDF0,
    secondaryColor: 0xFF1D2528,
  ),
  CosmeticFrameDef(
    itemId: 'frame_ts_tribun',
    title: 'Karadeniz Dalga',
    subtitle: 'Bordo-Mavi Tribün özel çerçevesi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tribun',
    motif: 'waves',
    setId: 'set_ts',
    assetPath: 'assets/cosmetics/frames/frame_ts_tribun.webp',
    primaryColor: 0xFF7B1E3B,
    secondaryColor: 0xFF4CC3FF,
  ),
  CosmeticFrameDef(
    itemId: 'frame_ay_yildiz',
    title: 'Ay-Yıldız Halesi',
    subtitle: 'Millî seri özel çerçevesi',
    rarity: 'legendary',
    priceCoins: 500,
    category: 'milli',
    motif: 'crescent',
    setId: 'set_milli',
    assetPath: 'assets/cosmetics/frames/frame_ay_yildiz.webp',
    primaryColor: 0xFFE11D48,
    secondaryColor: 0xFFF8FAFC,
  ),
  CosmeticFrameDef(
    itemId: 'frame_champion_gold',
    title: 'Şampiyonluk Tacı',
    subtitle: 'Altın Kupa teması çerçevesi',
    rarity: 'legendary',
    priceCoins: 520,
    category: 'tema',
    motif: 'crown',
    setId: 'set_gold',
    assetPath: 'assets/cosmetics/frames/frame_champion_gold.webp',
    primaryColor: 0xFFFFD86B,
    secondaryColor: 0xFFB87B14,
  ),
  CosmeticFrameDef(
    itemId: 'frame_emerald_night',
    title: 'Gece Stadyumu',
    subtitle: 'Ortak Saha ışıklı çerçevesi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tema',
    motif: 'stadium',
    setId: 'set_night',
    assetPath: 'assets/cosmetics/frames/frame_emerald_night.webp',
    primaryColor: 0xFF20D47B,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticFrameDef(
    itemId: 'frame_glacial',
    title: 'Buzul Kristali',
    subtitle: 'Buzul Derbi kış çerçevesi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tema',
    motif: 'crystal',
    setId: 'set_ice',
    assetPath: 'assets/cosmetics/frames/frame_glacial.webp',
    primaryColor: 0xFF7BE3FF,
    secondaryColor: 0xFF2563EB,
  ),
  CosmeticFrameDef(
    itemId: 'frame_floodlight',
    title: 'Projektör Halkası',
    subtitle: 'Stadyum ışık huzmeleri',
    rarity: 'rare',
    priceCoins: 240,
    category: 'tema',
    motif: 'rays',
    primaryColor: 0xFF33E6FF,
    secondaryColor: 0xFF0E4B5A,
  ),
  CosmeticFrameDef(
    itemId: 'frame_derby_spark',
    title: 'Derbi Kıvılcımı',
    subtitle: 'Yüksek tempo rekabet çerçevesi',
    rarity: 'rare',
    priceCoins: 220,
    category: 'tema',
    motif: 'chevrons',
    primaryColor: 0xFFFB923C,
    secondaryColor: 0xFFDC2626,
  ),
  CosmeticFrameDef(
    itemId: 'frame_tactic_grid',
    title: 'Taktik Izgara',
    subtitle: 'Teknik kadro geometrisi',
    rarity: 'rare',
    priceCoins: 200,
    category: 'tema',
    motif: 'ring',
    primaryColor: 0xFF33E6FF,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticFrameDef(
    itemId: 'frame_captain_armband',
    title: 'Kaptan Pazubandı',
    subtitle: 'Saha içi liderlik şeridi',
    rarity: 'standard',
    priceCoins: 140,
    category: 'classic',
    motif: 'ring',
    primaryColor: 0xFFFBBF24,
    secondaryColor: 0xFF374151,
  ),
  CosmeticFrameDef(
    itemId: 'frame_pitch_turf',
    title: 'Orta Yuvarlak',
    subtitle: 'Santra çizgisi sadeliği',
    rarity: 'standard',
    priceCoins: 120,
    category: 'classic',
    motif: 'stadium',
    primaryColor: 0xFF34D399,
    secondaryColor: 0xFF14532D,
  ),
  CosmeticFrameDef(
    itemId: 'frame_sezon_elit',
    title: 'Sezon Elit Halesi',
    subtitle: 'Sezon Rotası Kademe 10 Pro özel çerçevesi',
    rarity: 'legendary',
    priceCoins: 0,
    unlockSource: 'season_pass',
    seasonStep: 10,
    seasonLane: 'pro',
    category: 'sezon',
    motif: 'season_crest',
    assetPath: 'assets/cosmetics/frames/frame_sezon_elit.webp',
    primaryColor: 0xFFFFD86B,
    secondaryColor: 0xFF33E6FF,
  ),
];

const allCosmeticVsCards = <CosmeticVsCardDef>[
  CosmeticVsCardDef(
    itemId: 'vs_pitch_default',
    title: 'Ortak Saha Zemin',
    subtitle: 'Varsayılan maç girişi kartı',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    pattern: 'pitch',
    primaryColor: 0xFF152A22,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_gs_tribun',
    title: 'Sarı-Kırmızı Podyum',
    subtitle: 'Sarı-Kırmızı Tribün maç kartı',
    rarity: 'epic',
    priceCoins: 350,
    category: 'tribun',
    pattern: 'split',
    setId: 'set_gs',
    assetPath: 'assets/cosmetics/vs_cards/vs_gs_tribun.webp',
    primaryColor: 0xFF5C1111,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_fb_tribun',
    title: 'Sarı-Lacivert Podyum',
    subtitle: 'Sarı-Lacivert Tribün maç kartı',
    rarity: 'epic',
    priceCoins: 350,
    category: 'tribun',
    pattern: 'stripes',
    setId: 'set_fb',
    assetPath: 'assets/cosmetics/vs_cards/vs_fb_tribun.webp',
    primaryColor: 0xFF10255E,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_bjk_tribun',
    title: 'Obsidyen Kart',
    subtitle: 'Siyah-Beyaz Tribün maç kartı',
    rarity: 'epic',
    priceCoins: 350,
    category: 'tribun',
    pattern: 'chevron',
    setId: 'set_bjk',
    assetPath: 'assets/cosmetics/vs_cards/vs_bjk_tribun.webp',
    primaryColor: 0xFF181C1E,
    secondaryColor: 0xFFDCE5E8,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_ts_tribun',
    title: 'Fırtına Tribünü',
    subtitle: 'Bordo-Mavi Tribün maç kartı',
    rarity: 'rare',
    priceCoins: 260,
    category: 'tribun',
    pattern: 'diagonal',
    setId: 'set_ts',
    assetPath: 'assets/cosmetics/vs_cards/vs_ts_tribun.webp',
    primaryColor: 0xFF4C1023,
    secondaryColor: 0xFF5ED3FF,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_ay_yildiz',
    title: 'Millî Arena Kartı',
    subtitle: 'Ay-Yıldız Gecesi maç kartı',
    rarity: 'legendary',
    priceCoins: 480,
    category: 'milli',
    pattern: 'star',
    setId: 'set_milli',
    assetPath: 'assets/cosmetics/vs_cards/vs_ay_yildiz.webp',
    primaryColor: 0xFF7F1D1D,
    secondaryColor: 0xFFF8FAFC,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_champion_gold',
    title: 'Şampiyonlar Altını',
    subtitle: 'Altın Kupa maç girişi kartı',
    rarity: 'legendary',
    priceCoins: 550,
    category: 'tema',
    pattern: 'crown',
    setId: 'set_gold',
    assetPath: 'assets/cosmetics/vs_cards/vs_champion_gold.webp',
    primaryColor: 0xFF3A280A,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_emerald_night',
    title: 'Projektör Gecesi',
    subtitle: 'Gece Stadyumu maç girişi kartı',
    rarity: 'rare',
    priceCoins: 250,
    category: 'tema',
    pattern: 'beams',
    setId: 'set_night',
    assetPath: 'assets/cosmetics/vs_cards/vs_emerald_night.webp',
    primaryColor: 0xFF0D2923,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_glacial',
    title: 'Buzul Arena',
    subtitle: 'Buzul Derbi maç girişi kartı',
    rarity: 'epic',
    priceCoins: 340,
    category: 'tema',
    pattern: 'diagonal',
    setId: 'set_ice',
    assetPath: 'assets/cosmetics/vs_cards/vs_glacial.webp',
    primaryColor: 0xFF0F2B46,
    secondaryColor: 0xFF7BE3FF,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_cobalt_tunnel',
    title: 'Tünel Çıkışı',
    subtitle: 'Maç önü koridor ışıkları',
    rarity: 'rare',
    priceCoins: 220,
    category: 'tema',
    pattern: 'beams',
    primaryColor: 0xFF16283D,
    secondaryColor: 0xFF38BDF8,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_tactic_board',
    title: 'Soyunma Odası',
    subtitle: 'Saha tahtası çizimleri',
    rarity: 'standard',
    priceCoins: 150,
    category: 'classic',
    pattern: 'pitch',
    primaryColor: 0xFF143326,
    secondaryColor: 0xFF6EE7B7,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_flood_grid',
    title: 'Skorboard',
    subtitle: 'Klasik tribün panosu',
    rarity: 'standard',
    priceCoins: 140,
    category: 'classic',
    pattern: 'stripes',
    primaryColor: 0xFF1D2935,
    secondaryColor: 0xFF94A3B8,
  ),
  CosmeticVsCardDef(
    itemId: 'vs_sezon_arena',
    title: 'Sezon Finali Arenası',
    subtitle: 'Sezon Rotası Kademe 15 Pro özel maç kartı',
    rarity: 'legendary',
    priceCoins: 0,
    unlockSource: 'season_pass',
    seasonStep: 15,
    seasonLane: 'pro',
    category: 'sezon',
    pattern: 'trophy',
    assetPath: 'assets/cosmetics/vs_cards/vs_sezon_arena.webp',
    primaryColor: 0xFF12263A,
    secondaryColor: 0xFFFFD86B,
  ),
];

const allCosmeticStages = <CosmeticStageDef>[
  CosmeticStageDef(
    itemId: 'stage_pitch_default',
    title: 'Ortak Saha Podyumu',
    subtitle: 'Varsayılan maç sonu zafer sahnesi',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    primaryColor: 0xFF132920,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticStageDef(
    itemId: 'stage_gs_tribun',
    title: 'Aslan Sahnesi',
    subtitle: 'Sarı-Kırmızı meşaleli maç sonu kürsüsü',
    rarity: 'epic',
    priceCoins: 380,
    category: 'tribun',
    setId: 'set_gs',
    assetPath: 'assets/cosmetics/stages/stage_gs_tribun.webp',
    primaryColor: 0xFF6E1313,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticStageDef(
    itemId: 'stage_fb_tribun',
    title: 'Fener Tribün Sahnesi',
    subtitle: 'Sarı-Lacivert projektörlü maç sonu kürsüsü',
    rarity: 'epic',
    priceCoins: 380,
    category: 'tribun',
    setId: 'set_fb',
    assetPath: 'assets/cosmetics/stages/stage_fb_tribun.webp',
    primaryColor: 0xFF102866,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticStageDef(
    itemId: 'stage_bjk_tribun',
    title: 'Kartal Kanatları',
    subtitle: 'Siyah-Beyaz anıtsal maç sonu kürsüsü',
    rarity: 'epic',
    priceCoins: 380,
    category: 'tribun',
    setId: 'set_bjk',
    assetPath: 'assets/cosmetics/stages/stage_bjk_tribun.webp',
    primaryColor: 0xFF171C1F,
    secondaryColor: 0xFFDCE5E8,
  ),
  CosmeticStageDef(
    itemId: 'stage_ts_tribun',
    title: 'Fırtına Kürsüsü',
    subtitle: 'Bordo-Mavi dalga ışıklı maç sonu sahnesi',
    rarity: 'rare',
    priceCoins: 290,
    category: 'tribun',
    setId: 'set_ts',
    assetPath: 'assets/cosmetics/stages/stage_ts_tribun.webp',
    primaryColor: 0xFF531127,
    secondaryColor: 0xFF4CC3FF,
  ),
  CosmeticStageDef(
    itemId: 'stage_ay_yildiz',
    title: 'Millî Zafer Sahnesi',
    subtitle: 'Ay-Yıldız özel gece tören kürsüsü',
    rarity: 'legendary',
    priceCoins: 520,
    category: 'milli',
    setId: 'set_milli',
    assetPath: 'assets/cosmetics/stages/stage_ay_yildiz.webp',
    primaryColor: 0xFF7B1124,
    secondaryColor: 0xFFF8FAFC,
  ),
  CosmeticStageDef(
    itemId: 'stage_champion_gold',
    title: 'Altın Şampiyon Podyumu',
    subtitle: 'Altın Kupa ışıklı büyük final kürsüsü',
    rarity: 'legendary',
    priceCoins: 580,
    category: 'tema',
    setId: 'set_gold',
    assetPath: 'assets/cosmetics/stages/stage_champion_gold.webp',
    primaryColor: 0xFF3A280A,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticStageDef(
    itemId: 'stage_emerald_night',
    title: 'Gece Stadyumu Podyumu',
    subtitle: 'Zümrüt çim ve neon projektörlü kürsü',
    rarity: 'rare',
    priceCoins: 280,
    category: 'tema',
    setId: 'set_night',
    assetPath: 'assets/cosmetics/stages/stage_emerald_night.webp',
    primaryColor: 0xFF0D2923,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticStageDef(
    itemId: 'stage_glacial',
    title: 'Buzul Arena Kürsüsü',
    subtitle: 'Kutup kristalli kış derbisi sahnesi',
    rarity: 'epic',
    priceCoins: 360,
    category: 'tema',
    setId: 'set_ice',
    assetPath: 'assets/cosmetics/stages/stage_glacial.webp',
    primaryColor: 0xFF0F2B46,
    secondaryColor: 0xFF7BE3FF,
  ),
  CosmeticStageDef(
    itemId: 'stage_sezon_kupa',
    title: 'Sezon Kupa Kürsüsü',
    subtitle: 'Sezon Rotası Kademe 20 Pro özel maç sonu sahnesi',
    rarity: 'legendary',
    priceCoins: 0,
    unlockSource: 'season_pass',
    seasonStep: 20,
    seasonLane: 'pro',
    category: 'sezon',
    assetPath: 'assets/cosmetics/stages/stage_sezon_kupa.webp',
    primaryColor: 0xFF1A2438,
    secondaryColor: 0xFFFFD86B,
  ),
];

const allCosmeticVictories = <CosmeticVictoryDef>[
  CosmeticVictoryDef(
    itemId: 'victory_pitch_default',
    title: 'Santra Patlaması',
    subtitle: 'Varsayılan maç sonu zafer efekti',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    effect: 'burst',
    primaryColor: 0xFF152A22,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_gs_tribun',
    title: 'Sarı-Kırmızı Aslan',
    subtitle: 'Maçı kazandığında iki ekranda ateşli aslan kutlaması oynar',
    rarity: 'legendary',
    priceCoins: 560,
    category: 'tribun',
    effect: 'ember',
    setId: 'set_gs',
    assetPath: 'assets/cosmetics/victories/victory_gs_tribun.webp',
    primaryColor: 0xFF8C1515,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_fb_tribun',
    title: 'Altın Yıldız Şöleni',
    subtitle: 'Maçı kazandığında iki ekranda şimşekli yıldız kutlaması oynar',
    rarity: 'legendary',
    priceCoins: 560,
    category: 'tribun',
    effect: 'bolts',
    setId: 'set_fb',
    assetPath: 'assets/cosmetics/victories/victory_fb_tribun.webp',
    primaryColor: 0xFF102866,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_bjk_tribun',
    title: 'Siyah-Beyaz Kartal',
    subtitle: 'Maçı kazandığında iki ekranda gümüş kanat kutlaması oynar',
    rarity: 'legendary',
    priceCoins: 560,
    category: 'tribun',
    effect: 'feathers',
    setId: 'set_bjk',
    assetPath: 'assets/cosmetics/victories/victory_bjk_tribun.webp',
    primaryColor: 0xFF171C1F,
    secondaryColor: 0xFFDCE5E8,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_ts_tribun',
    title: 'Karadeniz Fırtınası',
    subtitle: 'Maçı kazandığında iki ekranda dalga kalkanı kutlaması oynar',
    rarity: 'epic',
    priceCoins: 420,
    category: 'tribun',
    effect: 'waves',
    setId: 'set_ts',
    assetPath: 'assets/cosmetics/victories/victory_ts_tribun.webp',
    primaryColor: 0xFF531127,
    secondaryColor: 0xFF4CC3FF,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_ay_yildiz',
    title: 'Millî Zafer Madalyonu',
    subtitle: 'Maçı kazandığında iki ekranda ay-yıldız töreni oynar',
    rarity: 'legendary',
    priceCoins: 620,
    category: 'milli',
    effect: 'stars',
    setId: 'set_milli',
    assetPath: 'assets/cosmetics/victories/victory_ay_yildiz.webp',
    primaryColor: 0xFF7B1124,
    secondaryColor: 0xFFF8FAFC,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_champion_gold',
    title: 'Altın Kupa Yağmuru',
    subtitle: 'Maçı kazandığında iki ekranda altın konfeti kutlaması oynar',
    rarity: 'legendary',
    priceCoins: 680,
    category: 'tema',
    effect: 'confetti',
    setId: 'set_gold',
    assetPath: 'assets/cosmetics/victories/victory_champion_gold.webp',
    primaryColor: 0xFF3A280A,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticVictoryDef(
    itemId: 'victory_emerald_night',
    title: 'Ortak Saha Projektörü',
    subtitle: 'Maçı kazandığında iki ekranda zümrüt stadyum şöleni oynar',
    rarity: 'epic',
    priceCoins: 420,
    category: 'tema',
    effect: 'beams',
    setId: 'set_night',
    assetPath: 'assets/cosmetics/victories/victory_emerald_night.webp',
    primaryColor: 0xFF0D2923,
    secondaryColor: 0xFFC8FF3D,
  ),
];

CosmeticFrameDef? cosmeticFrameById(String? id, [List<CosmeticFrameDef>? pool]) {
  if (id == null || id.isEmpty) return null;
  for (final f in (pool ?? allCosmeticFrames)) {
    if (f.itemId == id) return f;
  }
  if (pool != null) {
    for (final f in allCosmeticFrames) {
      if (f.itemId == id) return f;
    }
  }
  return null;
}

CosmeticVsCardDef? cosmeticVsCardById(String? id, [List<CosmeticVsCardDef>? pool]) {
  if (id == null || id.isEmpty) return null;
  for (final c in (pool ?? allCosmeticVsCards)) {
    if (c.itemId == id) return c;
  }
  if (pool != null) {
    for (final c in allCosmeticVsCards) {
      if (c.itemId == id) return c;
    }
  }
  return null;
}

CosmeticStageDef? cosmeticStageById(String? id, [List<CosmeticStageDef>? pool]) {
  if (id == null || id.isEmpty) return null;
  for (final s in (pool ?? allCosmeticStages)) {
    if (s.itemId == id) return s;
  }
  if (pool != null) {
    for (final s in allCosmeticStages) {
      if (s.itemId == id) return s;
    }
  }
  return null;
}

CosmeticVictoryDef? cosmeticVictoryById(String? id, [List<CosmeticVictoryDef>? pool]) {
  if (id == null || id.isEmpty) return null;
  for (final v in (pool ?? allCosmeticVictories)) {
    if (v.itemId == id) return v;
  }
  if (pool != null) {
    for (final v in allCosmeticVictories) {
      if (v.itemId == id) return v;
    }
  }
  return null;
}

const allCosmeticEmotes = <CosmeticEmoteDef>[
  CosmeticEmoteDef(
    itemId: 'emote_gg',
    title: 'GG',
    subtitle: 'Saygılı maç selamı',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    motif: 'handshake',
    assetPath: 'assets/cosmetics/emotes/emote_gg.webp',
    primaryColor: 0xFF132B22,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_hadi',
    title: 'Hadi be!',
    subtitle: 'Kaçan fırsat tepkisi',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    motif: 'spark',
    assetPath: 'assets/cosmetics/emotes/emote_hadi.webp',
    primaryColor: 0xFF1C252E,
    secondaryColor: 0xFFFBBF24,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_helal',
    title: 'Helal!',
    subtitle: 'İyi hamleye alkış',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    motif: 'clap',
    assetPath: 'assets/cosmetics/emotes/emote_helal.webp',
    primaryColor: 0xFF123020,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_yok_artik',
    title: 'Yok artık!',
    subtitle: 'Şaşırtıcı hamle tepkisi',
    rarity: 'standard',
    priceCoins: 0,
    starter: true,
    category: 'classic',
    motif: 'bolt',
    assetPath: 'assets/cosmetics/emotes/emote_yok_artik.webp',
    primaryColor: 0xFF132938,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_eyvah',
    title: 'Eyvah...',
    subtitle: 'Zor pozisyon tepkisi',
    rarity: 'standard',
    priceCoins: 120,
    category: 'classic',
    motif: 'sweat',
    assetPath: 'assets/cosmetics/emotes/emote_eyvah.webp',
    primaryColor: 0xFF1D2935,
    secondaryColor: 0xFF94A3B8,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_rahat_ol',
    title: 'Rahat ol',
    subtitle: 'Soğukkanlı taktik mesajı',
    rarity: 'standard',
    priceCoins: 140,
    category: 'classic',
    motif: 'shades',
    primaryColor: 0xFF142D24,
    secondaryColor: 0xFF6EE7B7,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_sure_bitiyor',
    title: 'Süre!',
    subtitle: 'Kronometre baskısı',
    rarity: 'standard',
    priceCoins: 140,
    category: 'classic',
    motif: 'clock',
    primaryColor: 0xFF2A1F14,
    secondaryColor: 0xFFFB923C,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_tam_isabet',
    title: 'Tam isabet!',
    subtitle: 'Noktayı koyan hamle',
    rarity: 'standard',
    priceCoins: 150,
    category: 'classic',
    motif: 'target',
    primaryColor: 0xFF102B26,
    secondaryColor: 0xFF20D47B,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_bunu_bilemezsin',
    title: 'Bunu bilemezsin',
    subtitle: 'Zor soru meydan okuması',
    rarity: 'rare',
    priceCoins: 220,
    category: 'tema',
    motif: 'smirk',
    primaryColor: 0xFF16283D,
    secondaryColor: 0xFF38BDF8,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_var_inceleme',
    title: 'VAR!',
    subtitle: 'Hakem ekranına bakış',
    rarity: 'rare',
    priceCoins: 220,
    category: 'tema',
    motif: 'var',
    primaryColor: 0xFF1A2234,
    secondaryColor: 0xFF33E6FF,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_kirmizi_kart',
    title: 'Kırmızı!',
    subtitle: 'Sert hamleye kart tepkisi',
    rarity: 'rare',
    priceCoins: 240,
    category: 'tema',
    motif: 'card',
    primaryColor: 0xFF4A1419,
    secondaryColor: 0xFFFF5C68,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_doksandan',
    title: "90'dan!",
    subtitle: 'Son saniye gol sevinci',
    rarity: 'rare',
    priceCoins: 240,
    category: 'tema',
    motif: 'goal',
    primaryColor: 0xFF123124,
    secondaryColor: 0xFFC8FF3D,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_aslan_kukrer',
    title: 'Aslan!',
    subtitle: 'Sarı-Kırmızı tribün tepkisi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tribun',
    motif: 'lion',
    primaryColor: 0xFF6E1313,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_fener_alevi',
    title: 'Fener!',
    subtitle: 'Sarı-Lacivert tribün tepkisi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tribun',
    motif: 'star',
    primaryColor: 0xFF102866,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_kartal_pencesi',
    title: 'Kartal!',
    subtitle: 'Siyah-Beyaz tribün tepkisi',
    rarity: 'epic',
    priceCoins: 320,
    category: 'tribun',
    motif: 'eagle',
    primaryColor: 0xFF171C1F,
    secondaryColor: 0xFFDCE5E8,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_firtina_kopar',
    title: 'Fırtına!',
    subtitle: 'Bordo-Mavi tribün tepkisi',
    rarity: 'epic',
    priceCoins: 300,
    category: 'tribun',
    motif: 'wave',
    primaryColor: 0xFF531127,
    secondaryColor: 0xFF4CC3FF,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_ay_yildiz_selam',
    title: 'Bizim Çocuklar!',
    subtitle: 'Ay-Yıldız millî tepkisi',
    rarity: 'legendary',
    priceCoins: 420,
    category: 'milli',
    motif: 'crescent',
    primaryColor: 0xFF7B1124,
    secondaryColor: 0xFFF8FAFC,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_sampiyon_taci',
    title: 'Kupa Bizim!',
    subtitle: 'Şampiyonluk tacı tepkisi',
    rarity: 'legendary',
    priceCoins: 450,
    category: 'tema',
    motif: 'crown',
    primaryColor: 0xFF3A280A,
    secondaryColor: 0xFFFFD86B,
  ),
  CosmeticEmoteDef(
    itemId: 'emote_sezon_atesi',
    title: 'Sezon Ateşi!',
    subtitle: 'Sezon Rotası Kademe 5 ücretsiz özel tepkisi',
    rarity: 'epic',
    priceCoins: 0,
    unlockSource: 'season_pass',
    seasonStep: 5,
    seasonLane: 'free',
    category: 'sezon',
    motif: 'flame',
    assetPath: 'assets/cosmetics/emotes/emote_sezon_atesi.webp',
    primaryColor: 0xFF4A1809,
    secondaryColor: 0xFFFFB020,
  ),
];

CosmeticEmoteDef? cosmeticEmoteById(String? id, [List<CosmeticEmoteDef>? pool]) {
  if (id == null || id.isEmpty) return null;
  for (final e in (pool ?? allCosmeticEmotes)) {
    if (e.itemId == id) return e;
  }
  if (pool != null) {
    for (final e in allCosmeticEmotes) {
      if (e.itemId == id) return e;
    }
  }
  return null;
}

class StoreFeaturedBundle {
  final String bundleId;
  final String weekKey;
  final int resetsAtMs;

  const StoreFeaturedBundle({
    required this.bundleId,
    required this.weekKey,
    required this.resetsAtMs,
  });
}

class StoreDailyDeal {
  final int slot;
  final String itemType;
  final String itemId;
  final String offerId;
  final String title;
  final String subtitle;
  final String rarity;
  final int originalPriceCoins;
  final int priceCoins;
  final int discountPct;

  const StoreDailyDeal({
    required this.slot,
    required this.itemType,
    required this.itemId,
    required this.offerId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.originalPriceCoins,
    required this.priceCoins,
    required this.discountPct,
  });

  factory StoreDailyDeal.fromMap(Map<String, dynamic> m) => StoreDailyDeal(
    slot: _cInt(m['slot']),
    itemType: m['itemType']?.toString() ?? '',
    itemId: m['itemId']?.toString() ?? '',
    offerId: m['offerId']?.toString() ?? '',
    title: m['title']?.toString() ?? '',
    subtitle: m['subtitle']?.toString() ?? '',
    rarity: m['rarity']?.toString() ?? 'standard',
    originalPriceCoins: _cInt(m['originalPriceCoins']),
    priceCoins: _cInt(m['priceCoins']),
    discountPct: _cInt(m['discountPct']),
  );
}

class StoreBundleItemRef {
  final String itemType;
  final String itemId;
  final String title;
  final String rarity;
  final int priceCoins;
  final bool owned;

  const StoreBundleItemRef({
    required this.itemType,
    required this.itemId,
    required this.title,
    required this.rarity,
    required this.priceCoins,
    required this.owned,
  });

  factory StoreBundleItemRef.fromMap(Map<String, dynamic> m) => StoreBundleItemRef(
    itemType: m['itemType']?.toString() ?? '',
    itemId: m['itemId']?.toString() ?? '',
    title: m['title']?.toString() ?? '',
    rarity: m['rarity']?.toString() ?? 'standard',
    priceCoins: _cInt(m['priceCoins']),
    owned: m['owned'] == true,
  );
}

class StoreBundleOffer {
  final String bundleId;
  final String title;
  final String subtitle;
  final String category;
  final String categoryLabel;
  final String rarity;
  final int discountPct;
  final List<StoreBundleItemRef> items;
  final List<String> ownedItemIds;
  final int totalPriceCoins;
  final int remainingPriceCoins;
  final int finalPriceCoins;
  final bool allOwned;

  const StoreBundleOffer({
    required this.bundleId,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.categoryLabel,
    required this.rarity,
    required this.discountPct,
    required this.items,
    required this.ownedItemIds,
    required this.totalPriceCoins,
    required this.remainingPriceCoins,
    required this.finalPriceCoins,
    required this.allOwned,
  });

  factory StoreBundleOffer.fromMap(Map<String, dynamic> m) {
    final rawItems = m['items'] is List ? m['items'] as List : const [];
    final rawOwned = m['ownedItemIds'] is List ? m['ownedItemIds'] as List : const [];
    return StoreBundleOffer(
      bundleId: m['bundleId']?.toString() ?? '',
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      category: m['category']?.toString() ?? 'tema',
      categoryLabel: m['categoryLabel']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'rare',
      discountPct: _cInt(m['discountPct'], fallback: 25),
      items: [
        for (final r in rawItems.whereType<Map>())
          StoreBundleItemRef.fromMap(Map<String, dynamic>.from(r)),
      ],
      ownedItemIds: [for (final id in rawOwned) id.toString()],
      totalPriceCoins: _cInt(m['totalPriceCoins']),
      remainingPriceCoins: _cInt(m['remainingPriceCoins']),
      finalPriceCoins: _cInt(m['finalPriceCoins']),
      allOwned: m['allOwned'] == true,
    );
  }
}

class StoreCrateTierOdds {
  final String rarity;
  final int count;
  final double chance;

  const StoreCrateTierOdds({
    required this.rarity,
    required this.count,
    required this.chance,
  });

  factory StoreCrateTierOdds.fromMap(Map<String, dynamic> m) => StoreCrateTierOdds(
    rarity: m['rarity']?.toString() ?? 'standard',
    count: _cInt(m['count']),
    chance: (m['chance'] is num) ? (m['chance'] as num).toDouble() : 0.0,
  );
}

class StoreCrateOffer {
  final String crateId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final int unownedCount;
  final String kind;
  final List<StoreCrateTierOdds> tiers;

  const StoreCrateOffer({
    required this.crateId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    required this.unownedCount,
    required this.tiers,
    this.kind = 'cosmetic',
  });

  bool get isTactics => kind == 'tactics' || crateId == 'crate_tactics';

  factory StoreCrateOffer.fromMap(Map<String, dynamic> m) {
    final rawTiers = m['tiers'] is List ? m['tiers'] as List : const [];
    final crateId = m['crateId']?.toString() ?? '';
    return StoreCrateOffer(
      crateId: crateId,
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'rare',
      priceCoins: _cInt(m['priceCoins']),
      unownedCount: _cInt(m['unownedCount']),
      kind: m['kind']?.toString() ??
          (crateId == 'crate_tactics' ? 'tactics' : 'cosmetic'),
      tiers: [
        for (final t in rawTiers.whereType<Map>())
          StoreCrateTierOdds.fromMap(Map<String, dynamic>.from(t)),
      ],
    );
  }
}

class StoreShowcaseSnapshot {
  final int version;
  final bool serverBacked;
  final int serverNowMs;
  final List<CosmeticFrameDef> frames;
  final List<CosmeticVsCardDef> vsCards;
  final List<CosmeticStageDef> stages;
  final List<CosmeticVictoryDef> victories;
  final List<CosmeticEmoteDef> emotes;
  final StoreFeaturedBundle? featuredBundle;
  final List<StoreDailyDeal> dailyDeals;
  final int dailyResetsAtMs;
  final List<StoreBundleOffer> bundles;
  final List<StoreCrateOffer> crates;

  const StoreShowcaseSnapshot({
    required this.version,
    required this.serverBacked,
    required this.serverNowMs,
    required this.frames,
    required this.vsCards,
    this.stages = const [],
    this.victories = const [],
    this.emotes = const [],
    this.featuredBundle,
    required this.dailyDeals,
    required this.dailyResetsAtMs,
    required this.bundles,
    required this.crates,
  });

  const StoreShowcaseSnapshot.empty()
    : version = 0,
      serverBacked = false,
      serverNowMs = 0,
      frames = const [],
      vsCards = const [],
      stages = const [],
      victories = const [],
      emotes = const [],
      featuredBundle = null,
      dailyDeals = const [],
      dailyResetsAtMs = 0,
      bundles = const [],
      crates = const [];

  bool get isEmpty =>
      frames.isEmpty &&
      vsCards.isEmpty &&
      stages.isEmpty &&
      victories.isEmpty &&
      emotes.isEmpty &&
      bundles.isEmpty &&
      crates.isEmpty;

  factory StoreShowcaseSnapshot.fromMap(Map<String, dynamic> m) {
    final rawFrames = m['frames'] is List ? m['frames'] as List : const [];
    final rawCards = m['vsCards'] is List ? m['vsCards'] as List : const [];
    final rawStages = m['stages'] is List ? m['stages'] as List : const [];
    final rawVictories =
        m['victories'] is List ? m['victories'] as List : const [];
    final rawEmotes = m['emotes'] is List ? m['emotes'] as List : const [];
    final rawBundles = m['bundles'] is List ? m['bundles'] as List : const [];
    final rawCrates = m['crates'] is List ? m['crates'] as List : const [];
    final rawFeatured = m['featuredBundle'] is Map
        ? Map<String, dynamic>.from(m['featuredBundle'] as Map)
        : null;
    final rawDaily = m['dailyDeals'] is Map
        ? Map<String, dynamic>.from(m['dailyDeals'] as Map)
        : const <String, dynamic>{};
    final rawDailyItems = rawDaily['items'] is List
        ? rawDaily['items'] as List
        : const [];

    return StoreShowcaseSnapshot(
      version: _cInt(m['version'], fallback: 1),
      serverBacked: true,
      serverNowMs: _cInt(m['serverNowMs']),
      frames: [
        for (final f in rawFrames.whereType<Map>())
          CosmeticFrameDef.fromMap(Map<String, dynamic>.from(f)),
      ],
      vsCards: [
        for (final c in rawCards.whereType<Map>())
          CosmeticVsCardDef.fromMap(Map<String, dynamic>.from(c)),
      ],
      stages: [
        for (final s in rawStages.whereType<Map>())
          CosmeticStageDef.fromMap(Map<String, dynamic>.from(s)),
      ],
      victories: [
        for (final v in rawVictories.whereType<Map>())
          CosmeticVictoryDef.fromMap(Map<String, dynamic>.from(v)),
      ],
      emotes: [
        for (final e in rawEmotes.whereType<Map>())
          CosmeticEmoteDef.fromMap(Map<String, dynamic>.from(e)),
      ],
      featuredBundle: rawFeatured == null
          ? null
          : StoreFeaturedBundle(
              bundleId: rawFeatured['bundleId']?.toString() ?? '',
              weekKey: rawFeatured['weekKey']?.toString() ?? '',
              resetsAtMs: _cInt(rawFeatured['resetsAtMs']),
            ),
      dailyDeals: [
        for (final d in rawDailyItems.whereType<Map>())
          StoreDailyDeal.fromMap(Map<String, dynamic>.from(d)),
      ],
      dailyResetsAtMs: _cInt(rawDaily['resetsAtMs']),
      bundles: [
        for (final b in rawBundles.whereType<Map>())
          StoreBundleOffer.fromMap(Map<String, dynamic>.from(b)),
      ],
      crates: [
        for (final c in rawCrates.whereType<Map>())
          StoreCrateOffer.fromMap(Map<String, dynamic>.from(c)),
      ],
    );
  }

  /// Client-side preview fallback used only when a server/test fixture does not provide
  /// the cosmetics payload yet (`serverBacked` remains `false`).
  factory StoreShowcaseSnapshot.previewCatalog(
    Map<String, EconomyInventoryItem> inventory,
  ) {
    bool owns(String id) =>
        id == starterFrameId ||
        id == starterVsCardId ||
        id == starterStageId ||
        id == starterVictoryId ||
        isStarterEmoteId(id) ||
        (inventory[id]?.quantity ?? 0) > 0;

    StoreBundleOffer makeBundle(
      String id,
      String title,
      String subtitle,
      String category,
      String categoryLabel,
      String rarity,
      List<(String type, String itemId)> refs,
    ) {
      var totalRaw = 0;
      var remRaw = 0;
      final ownedIds = <String>[];
      final items = <StoreBundleItemRef>[];
      for (final (type, itemId) in refs) {
        final owned = owns(itemId);
        var itemTitle = itemId;
        var itemRarity = 'standard';
        var itemPrice = 250;
        if (type == 'frame') {
          final f = cosmeticFrameById(itemId)!;
          itemTitle = f.title;
          itemRarity = f.rarity;
          itemPrice = f.priceCoins;
        } else if (type == 'vs_card') {
          final c = cosmeticVsCardById(itemId)!;
          itemTitle = c.title;
          itemRarity = c.rarity;
          itemPrice = c.priceCoins;
        } else if (type == 'stage') {
          final s = cosmeticStageById(itemId)!;
          itemTitle = s.title;
          itemRarity = s.rarity;
          itemPrice = s.priceCoins;
        } else if (type == 'victory') {
          final v = cosmeticVictoryById(itemId)!;
          itemTitle = v.title;
          itemRarity = v.rarity;
          itemPrice = v.priceCoins;
        } else if (type == 'emote') {
          final e = cosmeticEmoteById(itemId)!;
          itemTitle = e.title;
          itemRarity = e.rarity;
          itemPrice = e.priceCoins;
        } else if (type == 'kit') {
          itemTitle = profileKit(itemId)?.title ?? itemId;
          itemPrice = itemId == 'kit_retro' ? 350 : itemId.contains('midnight') || itemId.contains('ice') ? 250 : 300;
          itemRarity = itemPrice >= 350 ? 'legendary' : 'epic';
        }
        totalRaw += itemPrice;
        if (owned) {
          ownedIds.add(itemId);
        } else {
          remRaw += itemPrice;
        }
        items.add(
          StoreBundleItemRef(
            itemType: type,
            itemId: itemId,
            title: itemTitle,
            rarity: itemRarity,
            priceCoins: itemPrice,
            owned: owned,
          ),
        );
      }
      final finalCoins = (remRaw * 75 / 100).round();
      return StoreBundleOffer(
        bundleId: id,
        title: title,
        subtitle: subtitle,
        category: category,
        categoryLabel: categoryLabel,
        rarity: rarity,
        discountPct: 25,
        items: items,
        ownedItemIds: ownedIds,
        totalPriceCoins: totalRaw,
        remainingPriceCoins: remRaw,
        finalPriceCoins: finalCoins,
        allOwned: ownedIds.length == items.length,
      );
    }

    final bundles = <StoreBundleOffer>[
      makeBundle('set_gs', 'Sarı-Kırmızı Tribün', 'Çerçeve, maç kartı, forma, maç sonu sahnesi ve zafer kutlaması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_gs_tribun'),
        ('vs_card', 'vs_gs_tribun'),
        ('kit', 'kit_galatasaray'),
        ('stage', 'stage_gs_tribun'),
        ('victory', 'victory_gs_tribun'),
      ]),
      makeBundle('set_fb', 'Sarı-Lacivert Tribün', 'Çerçeve, maç kartı, forma, maç sonu sahnesi ve zafer kutlaması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_fb_tribun'),
        ('vs_card', 'vs_fb_tribun'),
        ('kit', 'kit_fenerbahce'),
        ('stage', 'stage_fb_tribun'),
        ('victory', 'victory_fb_tribun'),
      ]),
      makeBundle('set_bjk', 'Siyah-Beyaz Tribün', 'Çerçeve, maç kartı, forma, maç sonu sahnesi ve zafer kutlaması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_bjk_tribun'),
        ('vs_card', 'vs_bjk_tribun'),
        ('kit', 'kit_besiktas'),
        ('stage', 'stage_bjk_tribun'),
        ('victory', 'victory_bjk_tribun'),
      ]),
      makeBundle('set_ts', 'Bordo-Mavi Tribün', 'Çerçeve, maç kartı, forma, maç sonu sahnesi ve zafer kutlaması', 'tribun', 'Tribün Serisi', 'epic', [
        ('frame', 'frame_ts_tribun'),
        ('vs_card', 'vs_ts_tribun'),
        ('kit', 'kit_trabzonspor'),
        ('stage', 'stage_ts_tribun'),
        ('victory', 'victory_ts_tribun'),
      ]),
      makeBundle('set_milli', 'Ay-Yıldız Gecesi', 'Ay-Yıldız halesi, Millî Arena kartı, zafer sahnesi ve kutlama', 'milli', 'Millî Seri', 'legendary', [
        ('frame', 'frame_ay_yildiz'),
        ('vs_card', 'vs_ay_yildiz'),
        ('stage', 'stage_ay_yildiz'),
        ('victory', 'victory_ay_yildiz'),
      ]),
      makeBundle('set_gold', 'Altın Kupa', 'Şampiyonluk tacı, altın kart, forma, podyum sahnesi ve zafer kutlaması', 'tema', 'Şampiyonluk Teması', 'legendary', [
        ('frame', 'frame_champion_gold'),
        ('vs_card', 'vs_champion_gold'),
        ('kit', 'kit_retro'),
        ('stage', 'stage_champion_gold'),
        ('victory', 'victory_champion_gold'),
      ]),
      makeBundle('set_night', 'Gece Stadyumu', 'Zümrüt çerçeve, kart, forma, projektör sahnesi ve kutlama', 'tema', 'Maç Günü Teması', 'epic', [
        ('frame', 'frame_emerald_night'),
        ('vs_card', 'vs_emerald_night'),
        ('kit', 'kit_midnight'),
        ('stage', 'stage_emerald_night'),
        ('victory', 'victory_emerald_night'),
      ]),
      makeBundle('set_ice', 'Buzul Derbi', 'Kış temalı kristal çerçeve, kart, forma ve Buzul Arena kürsüsü', 'tema', 'Kış Teması', 'epic', [
        ('frame', 'frame_glacial'),
        ('vs_card', 'vs_glacial'),
        ('kit', 'kit_ice'),
        ('stage', 'stage_glacial'),
      ]),
    ];

    const crates = <StoreCrateOffer>[
      StoreCrateOffer(
        crateId: 'crate_stadium',
        title: 'Stadyum Kasası',
        subtitle: 'Sahip olmadığın 1 kozmetik · Standart, Nadir veya Epik',
        rarity: 'rare',
        priceCoins: 250,
        unownedCount: 17,
        tiers: [
          StoreCrateTierOdds(rarity: 'standard', count: 8, chance: 0.55),
          StoreCrateTierOdds(rarity: 'rare', count: 5, chance: 0.35),
          StoreCrateTierOdds(rarity: 'epic', count: 4, chance: 0.10),
        ],
      ),
      StoreCrateOffer(
        crateId: 'crate_derby',
        title: 'Derbi Kasası',
        subtitle: 'Tribün & Nadir/Epik ağırlıklı çekiliş',
        rarity: 'epic',
        priceCoins: 500,
        unownedCount: 36,
        tiers: [
          StoreCrateTierOdds(rarity: 'rare', count: 12, chance: 0.50),
          StoreCrateTierOdds(rarity: 'epic', count: 20, chance: 0.38),
          StoreCrateTierOdds(rarity: 'legendary', count: 4, chance: 0.12),
        ],
      ),
      StoreCrateOffer(
        crateId: 'crate_champions',
        title: 'Şampiyonlar Kasası',
        subtitle: 'Yalnızca Epik & Efsanevi elit kozmetik havuzu',
        rarity: 'legendary',
        priceCoins: 900,
        unownedCount: 35,
        tiers: [
          StoreCrateTierOdds(rarity: 'epic', count: 12, chance: 0.65),
          StoreCrateTierOdds(rarity: 'legendary', count: 23, chance: 0.35),
        ],
      ),
      StoreCrateOffer(
        crateId: 'crate_tactics',
        title: 'Taktik Kasası',
        subtitle: 'Anında açılır · 1 garantili Meta Takviye + maç içi destek & Link Coin',
        rarity: 'epic',
        priceCoins: 180,
        unownedCount: 1,
        kind: 'tactics',
        tiers: [
          StoreCrateTierOdds(rarity: 'common', count: 1, chance: 0.14),
          StoreCrateTierOdds(rarity: 'rare', count: 3, chance: 0.50),
          StoreCrateTierOdds(rarity: 'epic', count: 2, chance: 0.28),
          StoreCrateTierOdds(rarity: 'legendary', count: 1, chance: 0.08),
        ],
      ),
    ];

    const dailyDeals = <StoreDailyDeal>[
      StoreDailyDeal(
        slot: 0,
        itemType: 'avatar',
        itemId: 'speedster_bolt',
        offerId: 'avatar_speedster_bolt',
        title: 'Şimşek',
        subtitle: 'Hız tutkunları için Linkball avatarı.',
        rarity: 'epic',
        originalPriceCoins: 300,
        priceCoins: 300,
        discountPct: 0,
      ),
      StoreDailyDeal(
        slot: 1,
        itemType: 'frame',
        itemId: 'frame_floodlight',
        offerId: 'cosmetic_frame_floodlight',
        title: 'Projektör Halkası',
        subtitle: 'Stadyum ışık huzmeleri',
        rarity: 'rare',
        originalPriceCoins: 240,
        priceCoins: 180,
        discountPct: 25,
      ),
      StoreDailyDeal(
        slot: 2,
        itemType: 'vs_card',
        itemId: 'vs_champion_gold',
        offerId: 'cosmetic_vs_champion_gold',
        title: 'Şampiyonlar Altını',
        subtitle: 'Altın Kupa maç girişi kartı',
        rarity: 'legendary',
        originalPriceCoins: 550,
        priceCoins: 550,
        discountPct: 0,
      ),
      StoreDailyDeal(
        slot: 3,
        itemType: 'kit',
        itemId: 'kit_retro',
        offerId: 'kit_retro',
        title: 'Retro Kaptan',
        subtitle: 'Profil forması',
        rarity: 'legendary',
        originalPriceCoins: 350,
        priceCoins: 350,
        discountPct: 0,
      ),
    ];

    return StoreShowcaseSnapshot(
      version: 1,
      serverBacked: false,
      serverNowMs: 0,
      frames: allCosmeticFrames,
      vsCards: allCosmeticVsCards,
      stages: allCosmeticStages,
      victories: allCosmeticVictories,
      emotes: allCosmeticEmotes,
      featuredBundle: const StoreFeaturedBundle(
        bundleId: 'set_gs',
        weekKey: 'preview',
        resetsAtMs: 0,
      ),
      dailyDeals: dailyDeals,
      dailyResetsAtMs: 0,
      bundles: bundles,
      crates: crates,
    );
  }
}

class StoreBundlePurchaseResult {
  final bool purchased;
  final bool alreadyOwned;
  final bool replayed;
  final int priceCoins;
  final int coins;
  final String bundleId;
  final List<String> grantedItemIds;
  final Map<String, EconomyInventoryItem> inventory;

  const StoreBundlePurchaseResult({
    required this.purchased,
    required this.alreadyOwned,
    required this.replayed,
    required this.priceCoins,
    required this.coins,
    required this.bundleId,
    required this.grantedItemIds,
    required this.inventory,
  });
}

class StoreCrateOpenResult {
  final bool opened;
  final bool replayed;
  final int priceCoins;
  final int coins;
  final String crateId;
  final String rewardItemId;
  final String rewardItemType;
  final String rewardTitle;
  final String rewardRarity;
  final EconomyInventoryItem item;
  final BonusMetaBoostDrop? bonusMetaBoost;
  final String? supportRewardItemId;
  final String? supportRewardTitle;
  final int supportOverflowCoins;
  final int bonusCoins;

  const StoreCrateOpenResult({
    required this.opened,
    required this.replayed,
    required this.priceCoins,
    required this.coins,
    required this.crateId,
    required this.rewardItemId,
    required this.rewardItemType,
    required this.rewardTitle,
    required this.rewardRarity,
    required this.item,
    this.bonusMetaBoost,
    this.supportRewardItemId,
    this.supportRewardTitle,
    this.supportOverflowCoins = 0,
    this.bonusCoins = 0,
  });

  bool get isTacticsCrate =>
      crateId == 'crate_tactics' || rewardItemType == 'meta_boost';
}

int _cInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

int _hexColor(Object? raw, int fallback) {
  final s = raw?.toString().trim() ?? '';
  if (s.startsWith('#') && s.length == 7) {
    final parsed = int.tryParse(s.substring(1), radix: 16);
    if (parsed != null) return 0xFF000000 | parsed;
  }
  return fallback;
}
