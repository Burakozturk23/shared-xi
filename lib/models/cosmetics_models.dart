import 'economy_models.dart';
import 'store_collection.dart';

const String starterFrameId = 'frame_stadium_ring';
const String starterVsCardId = 'vs_pitch_default';

class CosmeticFrameDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String category;
  final String motif;
  final String? setId;
  final int primaryColor;
  final int secondaryColor;

  const CosmeticFrameDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.category = 'classic',
    this.motif = 'ring',
    this.setId,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticFrameDef.fromMap(Map<String, dynamic> m) => CosmeticFrameDef(
    itemId: m['itemId']?.toString() ?? '',
    title: m['title']?.toString() ?? '',
    subtitle: m['subtitle']?.toString() ?? '',
    rarity: m['rarity']?.toString() ?? 'standard',
    priceCoins: _cInt(m['priceCoins']),
    starter: m['starter'] == true,
    category: m['category']?.toString() ?? 'classic',
    motif: m['motif']?.toString() ?? 'ring',
    setId: m['setId']?.toString(),
    primaryColor: _hexColor(m['primaryColor'], 0xFF8EA298),
    secondaryColor: _hexColor(m['secondaryColor'], 0xFF4A5E54),
  );
}

class CosmeticVsCardDef {
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final String category;
  final String pattern;
  final String? setId;
  final int primaryColor;
  final int secondaryColor;

  const CosmeticVsCardDef({
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.starter = false,
    this.category = 'classic',
    this.pattern = 'pitch',
    this.setId,
    required this.primaryColor,
    required this.secondaryColor,
  });

  factory CosmeticVsCardDef.fromMap(Map<String, dynamic> m) => CosmeticVsCardDef(
    itemId: m['itemId']?.toString() ?? '',
    title: m['title']?.toString() ?? '',
    subtitle: m['subtitle']?.toString() ?? '',
    rarity: m['rarity']?.toString() ?? 'standard',
    priceCoins: _cInt(m['priceCoins']),
    starter: m['starter'] == true,
    category: m['category']?.toString() ?? 'classic',
    pattern: m['pattern']?.toString() ?? 'pitch',
    setId: m['setId']?.toString(),
    primaryColor: _hexColor(m['primaryColor'], 0xFF152A22),
    secondaryColor: _hexColor(m['secondaryColor'], 0xFF33E6FF),
  );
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
  final List<StoreCrateTierOdds> tiers;

  const StoreCrateOffer({
    required this.crateId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    required this.unownedCount,
    required this.tiers,
  });

  factory StoreCrateOffer.fromMap(Map<String, dynamic> m) {
    final rawTiers = m['tiers'] is List ? m['tiers'] as List : const [];
    return StoreCrateOffer(
      crateId: m['crateId']?.toString() ?? '',
      title: m['title']?.toString() ?? '',
      subtitle: m['subtitle']?.toString() ?? '',
      rarity: m['rarity']?.toString() ?? 'rare',
      priceCoins: _cInt(m['priceCoins']),
      unownedCount: _cInt(m['unownedCount']),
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
      featuredBundle = null,
      dailyDeals = const [],
      dailyResetsAtMs = 0,
      bundles = const [],
      crates = const [];

  bool get isEmpty =>
      frames.isEmpty && vsCards.isEmpty && bundles.isEmpty && crates.isEmpty;

  factory StoreShowcaseSnapshot.fromMap(Map<String, dynamic> m) {
    final rawFrames = m['frames'] is List ? m['frames'] as List : const [];
    final rawCards = m['vsCards'] is List ? m['vsCards'] as List : const [];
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
      makeBundle('set_gs', 'Sarı-Kırmızı Tribün', 'Özel çerçeve, maç kartı ve özgün tribün forması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_gs_tribun'),
        ('vs_card', 'vs_gs_tribun'),
        ('kit', 'kit_galatasaray'),
      ]),
      makeBundle('set_fb', 'Sarı-Lacivert Tribün', 'Özel çerçeve, maç kartı ve özgün tribün forması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_fb_tribun'),
        ('vs_card', 'vs_fb_tribun'),
        ('kit', 'kit_fenerbahce'),
      ]),
      makeBundle('set_bjk', 'Siyah-Beyaz Tribün', 'Özel çerçeve, maç kartı ve özgün tribün forması', 'tribun', 'Tribün Serisi', 'legendary', [
        ('frame', 'frame_bjk_tribun'),
        ('vs_card', 'vs_bjk_tribun'),
        ('kit', 'kit_besiktas'),
      ]),
      makeBundle('set_ts', 'Bordo-Mavi Tribün', 'Özel çerçeve, maç kartı ve özgün tribün forması', 'tribun', 'Tribün Serisi', 'epic', [
        ('frame', 'frame_ts_tribun'),
        ('vs_card', 'vs_ts_tribun'),
        ('kit', 'kit_trabzonspor'),
      ]),
      makeBundle('set_milli', 'Ay-Yıldız Gecesi', 'Ay-Yıldız halesi ve Millî Arena maç kartı', 'milli', 'Millî Seri', 'legendary', [
        ('frame', 'frame_ay_yildiz'),
        ('vs_card', 'vs_ay_yildiz'),
      ]),
      makeBundle('set_gold', 'Altın Kupa', 'Şampiyonluk tacı, altın kart ve Retro Kaptan forması', 'tema', 'Şampiyonluk Teması', 'legendary', [
        ('frame', 'frame_champion_gold'),
        ('vs_card', 'vs_champion_gold'),
        ('kit', 'kit_retro'),
      ]),
      makeBundle('set_night', 'Gece Stadyumu', 'Işıklı zümrüt çerçeve, kart ve Gece Sahası forması', 'tema', 'Maç Günü Teması', 'epic', [
        ('frame', 'frame_emerald_night'),
        ('vs_card', 'vs_emerald_night'),
        ('kit', 'kit_midnight'),
      ]),
      makeBundle('set_ice', 'Buzul Derbi', 'Kış temalı kristal çerçeve, kart ve Buz Mavisi forma', 'tema', 'Kış Teması', 'epic', [
        ('frame', 'frame_glacial'),
        ('vs_card', 'vs_glacial'),
        ('kit', 'kit_ice'),
      ]),
    ];

    const crates = <StoreCrateOffer>[
      StoreCrateOffer(
        crateId: 'crate_stadium',
        title: 'Stadyum Kasası',
        subtitle: 'Sahip olmadığın 1 kozmetik · Standart, Nadir veya Epik',
        rarity: 'rare',
        priceCoins: 250,
        unownedCount: 13,
        tiers: [
          StoreCrateTierOdds(rarity: 'standard', count: 4, chance: 0.55),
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
        unownedCount: 22,
        tiers: [
          StoreCrateTierOdds(rarity: 'rare', count: 6, chance: 0.50),
          StoreCrateTierOdds(rarity: 'epic', count: 12, chance: 0.38),
          StoreCrateTierOdds(rarity: 'legendary', count: 4, chance: 0.12),
        ],
      ),
      StoreCrateOffer(
        crateId: 'crate_champions',
        title: 'Şampiyonlar Kasası',
        subtitle: 'Yalnızca Epik & Efsanevi elit kozmetik havuzu',
        rarity: 'legendary',
        priceCoins: 900,
        unownedCount: 24,
        tiers: [
          StoreCrateTierOdds(rarity: 'epic', count: 10, chance: 0.65),
          StoreCrateTierOdds(rarity: 'legendary', count: 14, chance: 0.35),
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
  });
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
