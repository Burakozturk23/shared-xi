import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import '../widgets/matchday_rarity.dart';

enum MetaBoostKind { instant, timed, auto }

MetaBoostKind _parseKind(String raw) => switch (raw.trim().toLowerCase()) {
  'timed' => MetaBoostKind.timed,
  'auto' => MetaBoostKind.auto,
  _ => MetaBoostKind.instant,
};

int _mbInt(Object? raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? fallback;
}

Map<String, dynamic> _mbMap(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

@immutable
class MetaBoostDefinition {
  const MetaBoostDefinition({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.description,
    required this.rarity,
    required this.kind,
    required this.durationMs,
    required this.maxStock,
    required this.overflowCoins,
  });

  final String id;
  final String title;
  final String shortTitle;
  final String description;
  final String rarity;
  final MetaBoostKind kind;
  final int durationMs;
  final int maxStock;
  final int overflowCoins;

  bool get isTimed => kind == MetaBoostKind.timed;
  bool get isAuto => kind == MetaBoostKind.auto;
  bool get isInstant => kind == MetaBoostKind.instant;
  bool get isCrateBoost =>
      id == 'meta_crate_speedup' || id == 'meta_crate_upgrade';

  factory MetaBoostDefinition.fromMap(Map<String, dynamic> map) {
    final title = map['title']?.toString() ?? '';
    return MetaBoostDefinition(
      id: map['id']?.toString() ?? '',
      title: title,
      shortTitle: map['shortTitle']?.toString() ?? title,
      description: map['description']?.toString() ?? '',
      rarity: map['rarity']?.toString() ?? 'common',
      kind: _parseKind(map['kind']?.toString() ?? 'instant'),
      durationMs: _mbInt(map['durationMs']),
      maxStock: _mbInt(map['maxStock'], fallback: 3),
      overflowCoins: _mbInt(map['overflowCoins']),
    );
  }
}

const List<MetaBoostDefinition> defaultMetaBoostCatalog = <MetaBoostDefinition>[
  MetaBoostDefinition(
    id: 'meta_extra_spin',
    title: 'Ekstra Çevirme',
    shortTitle: 'Ekstra Çevirme',
    description: 'Günlük Çark için +1 ekstra çevirme hakkı verir.',
    rarity: 'common',
    kind: MetaBoostKind.instant,
    durationMs: 0,
    maxStock: 5,
    overflowCoins: 25,
  ),
  MetaBoostDefinition(
    id: 'meta_pass_step',
    title: 'Rota Basamağı (+1)',
    shortTitle: 'Rota +1',
    description: "Sezon Rotası'nda anında +1 kademe ilerletir.",
    rarity: 'common',
    kind: MetaBoostKind.instant,
    durationMs: 0,
    maxStock: 5,
    overflowCoins: 35,
  ),
  MetaBoostDefinition(
    id: 'meta_double_coin',
    title: 'Çifte Link Coin',
    shortTitle: 'Çifte Coin',
    description: '24 saat boyunca maç ve görev Link Coin kazançlarını 2x yapar.',
    rarity: 'rare',
    kind: MetaBoostKind.timed,
    durationMs: 86400000,
    maxStock: 3,
    overflowCoins: 60,
  ),
  MetaBoostDefinition(
    id: 'meta_double_wheel',
    title: 'Çifte Çark',
    shortTitle: 'Çifte Çark',
    description: '24 saat boyunca Günlük Çark ödüllerini 2x yapar.',
    rarity: 'rare',
    kind: MetaBoostKind.timed,
    durationMs: 86400000,
    maxStock: 3,
    overflowCoins: 50,
  ),
  MetaBoostDefinition(
    id: 'meta_streak_shield',
    title: 'Seri Kalkanı',
    shortTitle: 'Seri Kalkanı',
    description: '1 gün giriş yapmazsan günlük serin bozulmadan otomatik korur.',
    rarity: 'rare',
    kind: MetaBoostKind.auto,
    durationMs: 0,
    maxStock: 3,
    overflowCoins: 50,
  ),
  MetaBoostDefinition(
    id: 'meta_double_season_xp',
    title: 'Çifte Sezon Puanı',
    shortTitle: 'Çifte Sezon',
    description: '24 saat boyunca Sezon Rotası puan kazancını 2x yapar.',
    rarity: 'epic',
    kind: MetaBoostKind.timed,
    durationMs: 86400000,
    maxStock: 3,
    overflowCoins: 80,
  ),
  MetaBoostDefinition(
    id: 'meta_ad_free_day',
    title: 'Reklamsız Gün',
    shortTitle: 'Reklamsız Gün',
    description: '24 saat boyunca geçiş ve banner reklamlarını kapatır.',
    rarity: 'legendary',
    kind: MetaBoostKind.timed,
    durationMs: 86400000,
    maxStock: 2,
    overflowCoins: 120,
  ),
  MetaBoostDefinition(
    id: 'meta_crate_speedup',
    title: 'Kasa Hızlandırıcı',
    shortTitle: 'Kasa -2s',
    description: 'Aktif açılan maç kasasının kalan süresinden 2 saat düşer.',
    rarity: 'common',
    kind: MetaBoostKind.instant,
    durationMs: 0,
    maxStock: 5,
    overflowCoins: 25,
  ),
  MetaBoostDefinition(
    id: 'meta_crate_upgrade',
    title: 'Kasa Yükseltme',
    shortTitle: 'Kasa Yükselt',
    description: 'Seçili slottaki maç kasasını bir üst kademeye yükseltir.',
    rarity: 'epic',
    kind: MetaBoostKind.instant,
    durationMs: 0,
    maxStock: 3,
    overflowCoins: 80,
  ),
];

@immutable
class ActiveMetaBoost {
  const ActiveMetaBoost({
    required this.boostId,
    required this.activatedAtMs,
    required this.expiresAtMs,
  });

  final String boostId;
  final int activatedAtMs;
  final int expiresAtMs;

  bool isActiveAt(int nowMs) => expiresAtMs > nowMs;

  Duration remainingAt(int nowMs) {
    final diff = expiresAtMs - nowMs;
    return diff > 0 ? Duration(milliseconds: diff) : Duration.zero;
  }

  factory ActiveMetaBoost.fromMap(String key, Map<String, dynamic> map) =>
      ActiveMetaBoost(
        boostId: map['boostId']?.toString().isNotEmpty == true
            ? map['boostId'].toString()
            : key,
        activatedAtMs: _mbInt(map['activatedAt']),
        expiresAtMs: _mbInt(map['expiresAt']),
      );
}

@immutable
class MetaBoostMultipliers {
  const MetaBoostMultipliers({
    this.coinMultiplier = 1,
    this.wheelMultiplier = 1,
    this.seasonXpMultiplier = 1,
    this.adFreeActive = false,
  });

  final int coinMultiplier;
  final int wheelMultiplier;
  final int seasonXpMultiplier;
  final bool adFreeActive;

  factory MetaBoostMultipliers.fromMap(Map<String, dynamic> map) =>
      MetaBoostMultipliers(
        coinMultiplier: _mbInt(map['coinMultiplier'], fallback: 1),
        wheelMultiplier: _mbInt(map['wheelMultiplier'], fallback: 1),
        seasonXpMultiplier: _mbInt(map['seasonXpMultiplier'], fallback: 1),
        adFreeActive: map['adFreeActive'] == true,
      );
}

@immutable
class BonusMetaBoostDrop {
  const BonusMetaBoostDrop({
    required this.boostId,
    required this.title,
    required this.rarity,
    required this.granted,
    required this.overflow,
    required this.convertedCoins,
    this.stock = 0,
    this.maxStock = 0,
  });

  final String boostId;
  final String title;
  final String rarity;
  final bool granted;
  final bool overflow;
  final int convertedCoins;
  final int stock;
  final int maxStock;

  factory BonusMetaBoostDrop.fromMap(Map<String, dynamic> map) =>
      BonusMetaBoostDrop(
        boostId: map['boostId']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        rarity: map['rarity']?.toString() ?? 'common',
        granted: map['granted'] == true,
        overflow: map['overflow'] == true,
        convertedCoins: _mbInt(map['convertedCoins']),
        stock: _mbInt(map['stock']),
        maxStock: _mbInt(map['maxStock']),
      );
}

@immutable
class MetaBoostsSnapshot {
  const MetaBoostsSnapshot({
    required this.serverNowMs,
    required this.fetchedAt,
    required this.proActive,
    required this.walletCoins,
    required this.extraSpins,
    required this.catalog,
    required this.inventory,
    required this.active,
    required this.multipliers,
  });

  final int serverNowMs;
  final DateTime fetchedAt;
  final bool proActive;
  final int walletCoins;
  final int extraSpins;
  final List<MetaBoostDefinition> catalog;
  final Map<String, int> inventory;
  final Map<String, ActiveMetaBoost> active;
  final MetaBoostMultipliers multipliers;

  int estimatedNowMs(DateTime now) {
    final elapsed = now.difference(fetchedAt).inMilliseconds;
    return serverNowMs + (elapsed > 0 ? elapsed : 0);
  }

  int stockOf(String boostId) => inventory[boostId] ?? 0;

  ActiveMetaBoost? activeEntryOf(String boostId, DateTime now) {
    final entry = active[boostId];
    if (entry == null) return null;
    return entry.isActiveAt(estimatedNowMs(now)) ? entry : null;
  }

  bool isActive(String boostId, DateTime now) =>
      activeEntryOf(boostId, now) != null;

  List<({MetaBoostDefinition def, ActiveMetaBoost active, Duration remaining})>
  activeTimedBoosts(DateTime now) {
    final nowMs = estimatedNowMs(now);
    final items =
        <({MetaBoostDefinition def, ActiveMetaBoost active, Duration remaining})>[];
    for (final def in catalog) {
      if (!def.isTimed) continue;
      final entry = active[def.id];
      if (entry != null && entry.isActiveAt(nowMs)) {
        items.add((
          def: def,
          active: entry,
          remaining: entry.remainingAt(nowMs),
        ));
      }
    }
    return items;
  }

  factory MetaBoostsSnapshot.fromMap(
    Map<String, dynamic> map, {
    DateTime? fetchedAt,
  }) {
    final rawCatalog = map['catalog'];
    final catalog = <MetaBoostDefinition>[];
    if (rawCatalog is List) {
      for (final item in rawCatalog) {
        final itemMap = _mbMap(item);
        if (itemMap.isNotEmpty) {
          catalog.add(MetaBoostDefinition.fromMap(itemMap));
        }
      }
    }
    final rawInv = _mbMap(map['inventory']);
    final inventory = <String, int>{
      for (final entry in rawInv.entries)
        entry.key: _mbInt(entry.value).clamp(0, 99),
    };
    final rawActive = _mbMap(map['active']);
    final active = <String, ActiveMetaBoost>{};
    for (final entry in rawActive.entries) {
      final activeMap = _mbMap(entry.value);
      if (activeMap.isNotEmpty) {
        active[entry.key] = ActiveMetaBoost.fromMap(entry.key, activeMap);
      }
    }
    final now = fetchedAt ?? DateTime.now();
    return MetaBoostsSnapshot(
      serverNowMs: _mbInt(map['serverNowMs'], fallback: now.millisecondsSinceEpoch),
      fetchedAt: now,
      proActive: map['proActive'] == true,
      walletCoins: _mbInt(map['walletCoins']),
      extraSpins: _mbInt(map['extraSpins']),
      catalog: catalog.isEmpty ? defaultMetaBoostCatalog : catalog,
      inventory: inventory,
      active: active,
      multipliers: MetaBoostMultipliers.fromMap(_mbMap(map['multipliers'])),
    );
  }
}

@immutable
class ActivateMetaBoostResult {
  const ActivateMetaBoostResult({
    required this.activated,
    required this.replayed,
    required this.boostId,
    required this.snapshot,
    this.proWarning,
    this.crateResult,
  });

  final bool activated;
  final bool replayed;
  final String boostId;
  final String? proWarning;
  final Map<String, dynamic>? crateResult;
  final MetaBoostsSnapshot snapshot;
}

/// Concise Turkish countdown formatting for active timed boosts (e.g. `18s 24d`).
String formatMetaBoostRemaining(Duration duration) {
  if (duration <= Duration.zero) return 'Süresi doldu';
  final totalMinutes = duration.inMinutes;
  if (totalMinutes < 1) return '<1d';
  final days = duration.inDays;
  final hours = duration.inHours.remainder(24);
  final mins = duration.inMinutes.remainder(60);
  if (days >= 1) {
    return hours > 0 ? '${days}g ${hours}s' : '${days}g';
  }
  if (hours >= 1) {
    return mins > 0 ? '${hours}s ${mins}d' : '${hours}s';
  }
  return '${mins}d';
}

/// Resolves Ortak Saha / Matchday rarity styling with Turkish Meta Takviye tier labels.
MatchdayRarityStyle metaBoostRarityStyle(
  String rarity,
  PitchColors p, {
  required bool dark,
}) {
  final base = MatchdayRarityStyle.fromKey(rarity, p, dark: dark);
  final label = switch (base.rarity) {
    MatchdayRarity.standard => 'SIRADAN',
    MatchdayRarity.rare => 'NADİR',
    MatchdayRarity.epic => 'DESTANSI',
    MatchdayRarity.legendary => 'EFSANEVİ',
  };
  return MatchdayRarityStyle(
    rarity: base.rarity,
    label: label,
    borderColor: base.borderColor,
    glowColor: base.glowColor,
    badgeBg: base.badgeBg,
    badgeFg: base.badgeFg,
    crownGradient: base.crownGradient,
  );
}
