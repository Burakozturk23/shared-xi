import 'package:flutter/foundation.dart';

import 'meta_boost_models.dart';

enum MatchCrateStatus { empty, locked, unlocking, ready }

MatchCrateStatus _parseCrateStatus(String raw) => switch (raw.trim().toLowerCase()) {
  'locked' => MatchCrateStatus.locked,
  'unlocking' => MatchCrateStatus.unlocking,
  'ready' => MatchCrateStatus.ready,
  _ => MatchCrateStatus.empty,
};

int _mcInt(Object? raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? fallback;
}

double _mcDouble(Object? raw, {double fallback = 0.0}) {
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw?.toString() ?? '') ?? fallback;
}

Map<String, dynamic> _mcMap(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

/// Server-aligned dynamic Link Coin instant-open pricing (15 Coin / 30 min, min 10).
int calcInstantOpenCoins(Duration remaining) {
  final ms = remaining.inMilliseconds;
  if (ms <= 0) return 0;
  final minutes = (ms / 60000).ceil();
  final steps = (minutes / 30).ceil();
  final raw = steps * 15;
  return raw < 10 ? 10 : raw;
}

/// Concise Ortak Saha countdown formatting (e.g. `29:08` under 1h, `2s 14d` or `02:14:08`).
String formatCrateCountdown(Duration remaining) {
  if (remaining <= Duration.zero) return 'Hazır';
  final totalSeconds = remaining.inSeconds;
  if (totalSeconds < 3600) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
  final hours = totalSeconds ~/ 3600;
  final mins = (totalSeconds % 3600) ~/ 60;
  return mins > 0 ? '${hours}s ${mins}d' : '${hours}s';
}

/// Short static duration label for locked crates (e.g. `30 dk`, `2s`, `3s`, `4s`, `8s`).
String formatCrateDurationShort(int durationMs) {
  final mins = (durationMs / 60000).round();
  if (mins < 60) return '$mins dk';
  final hours = mins ~/ 60;
  final rem = mins % 60;
  return rem > 0 ? '${hours}s ${rem}d' : '${hours}s';
}

@immutable
class MatchCrateDefinition {
  const MatchCrateDefinition({
    required this.crateId,
    required this.title,
    required this.shortTitle,
    required this.subtitle,
    required this.rarity,
    required this.durationMs,
    required this.coinsMin,
    required this.coinsMax,
    required this.guaranteedMetaBoost,
    required this.metaBoostChance,
    required this.cosmeticChance,
    required this.supportChance,
    this.specialTag,
    this.nextUpgradeId,
  });

  final String crateId;
  final String title;
  final String shortTitle;
  final String subtitle;
  final String? specialTag;
  final String rarity;
  final int durationMs;
  final int coinsMin;
  final int coinsMax;
  final String? nextUpgradeId;
  final bool guaranteedMetaBoost;
  final double metaBoostChance;
  final double cosmeticChance;
  final double supportChance;

  factory MatchCrateDefinition.fromMap(Map<String, dynamic> map) {
    final title = map['title']?.toString() ?? '';
    return MatchCrateDefinition(
      crateId: map['crateId']?.toString() ?? '',
      title: title,
      shortTitle: map['shortTitle']?.toString() ?? title,
      subtitle: map['subtitle']?.toString() ?? '',
      specialTag: map['specialTag']?.toString(),
      rarity: map['rarity']?.toString() ?? 'standard',
      durationMs: _mcInt(map['durationMs'], fallback: 1800000),
      coinsMin: _mcInt(map['coinsMin']),
      coinsMax: _mcInt(map['coinsMax']),
      nextUpgradeId: map['nextUpgradeId']?.toString(),
      guaranteedMetaBoost: map['guaranteedMetaBoost'] == true,
      metaBoostChance: _mcDouble(map['metaBoostChance']),
      cosmeticChance: _mcDouble(map['cosmeticChance']),
      supportChance: _mcDouble(map['supportChance']),
    );
  }
}

const List<MatchCrateDefinition> defaultMatchCrateCatalog = <MatchCrateDefinition>[
  MatchCrateDefinition(
    crateId: 'match_training',
    title: 'Antrenman Kasası',
    shortTitle: 'Antrenman',
    subtitle: '30 dk · Link Coin, Sıradan Takviye veya temel destek',
    rarity: 'standard',
    durationMs: 1800000,
    coinsMin: 20,
    coinsMax: 35,
    nextUpgradeId: 'match_stadium',
    guaranteedMetaBoost: false,
    metaBoostChance: 0.75,
    cosmeticChance: 0,
    supportChance: 0.55,
  ),
  MatchCrateDefinition(
    crateId: 'match_stadium',
    title: 'Stadyum Kasası',
    shortTitle: 'Stadyum',
    subtitle: '2 saat · Sıradan/Nadir Takviye + kozmetik şansı',
    rarity: 'rare',
    durationMs: 7200000,
    coinsMin: 40,
    coinsMax: 65,
    nextUpgradeId: 'match_derby',
    guaranteedMetaBoost: false,
    metaBoostChance: 0.90,
    cosmeticChance: 0.15,
    supportChance: 0.45,
  ),
  MatchCrateDefinition(
    crateId: 'match_tactics',
    title: 'Taktik Kasası',
    shortTitle: 'Taktik',
    specialTag: 'ÖZEL · TAKVİYE',
    subtitle: '3 saat · Garantili Meta Takviye + maç içi destek paketi',
    rarity: 'rare',
    durationMs: 10800000,
    coinsMin: 45,
    coinsMax: 75,
    nextUpgradeId: 'match_derby',
    guaranteedMetaBoost: true,
    metaBoostChance: 1.0,
    cosmeticChance: 0,
    supportChance: 1.0,
  ),
  MatchCrateDefinition(
    crateId: 'match_derby',
    title: 'Derbi Kasası',
    shortTitle: 'Derbi',
    subtitle: '4 saat · Nadir/Destansı Takviye + orta kozmetik şansı',
    rarity: 'epic',
    durationMs: 14400000,
    coinsMin: 75,
    coinsMax: 120,
    nextUpgradeId: 'match_champions',
    guaranteedMetaBoost: true,
    metaBoostChance: 1.0,
    cosmeticChance: 0.35,
    supportChance: 0.65,
  ),
  MatchCrateDefinition(
    crateId: 'match_champions',
    title: 'Şampiyonlar Kasası',
    shortTitle: 'Şampiyonlar',
    subtitle: '8 saat · Destansı/Efsanevi Takviye + yüksek kozmetik şansı',
    rarity: 'legendary',
    durationMs: 28800000,
    coinsMin: 140,
    coinsMax: 220,
    nextUpgradeId: null,
    guaranteedMetaBoost: true,
    metaBoostChance: 1.0,
    cosmeticChance: 0.65,
    supportChance: 0.80,
  ),
];

@immutable
class MatchCrateSlot {
  const MatchCrateSlot({
    required this.slotIndex,
    required this.status,
    this.instanceId = '',
    this.crateId,
    this.title = '',
    this.shortTitle = '',
    this.subtitle = '',
    this.specialTag,
    this.rarity = 'standard',
    this.obtainedAt = 0,
    this.durationMs = 0,
    this.unlockStartedAt = 0,
    this.unlockEndsAt = 0,
    this.adSpeedupsUsed = 0,
    this.maxAdSpeedups = 2,
    this.nextUpgradeId,
    this.nextUpgradeTitle,
    this.upgradedFrom,
  });

  final int slotIndex;
  final MatchCrateStatus status;
  final String instanceId;
  final String? crateId;
  final String title;
  final String shortTitle;
  final String subtitle;
  final String? specialTag;
  final String rarity;
  final int obtainedAt;
  final int durationMs;
  final int unlockStartedAt;
  final int unlockEndsAt;
  final int adSpeedupsUsed;
  final int maxAdSpeedups;
  final String? nextUpgradeId;
  final String? nextUpgradeTitle;
  final String? upgradedFrom;

  bool get isEmpty => status == MatchCrateStatus.empty || crateId == null;
  bool get isLocked => status == MatchCrateStatus.locked;
  bool get isUnlockingOrReady =>
      status == MatchCrateStatus.unlocking || status == MatchCrateStatus.ready;

  MatchCrateStatus effectiveStatusAt(int nowMs) {
    if (isEmpty) return MatchCrateStatus.empty;
    if (status == MatchCrateStatus.ready) return MatchCrateStatus.ready;
    if (status == MatchCrateStatus.unlocking) {
      return unlockEndsAt <= nowMs
          ? MatchCrateStatus.ready
          : MatchCrateStatus.unlocking;
    }
    return MatchCrateStatus.locked;
  }

  Duration remainingAt(int nowMs) {
    if (isEmpty) return Duration.zero;
    if (status == MatchCrateStatus.locked) {
      return Duration(milliseconds: durationMs);
    }
    final ms = unlockEndsAt - nowMs;
    return ms > 0 ? Duration(milliseconds: ms) : Duration.zero;
  }

  double progressAt(int nowMs) {
    if (isEmpty || durationMs <= 0) return 0;
    final st = effectiveStatusAt(nowMs);
    if (st == MatchCrateStatus.ready) return 1;
    if (st != MatchCrateStatus.unlocking) return 0;
    final rem = remainingAt(nowMs).inMilliseconds;
    return ((durationMs - rem) / durationMs).clamp(0.0, 1.0);
  }

  int instantOpenCoinsAt(int nowMs) {
    final st = effectiveStatusAt(nowMs);
    if (st == MatchCrateStatus.empty || st == MatchCrateStatus.ready) return 0;
    return calcInstantOpenCoins(remainingAt(nowMs));
  }

  bool canAdSpeedupAt(int nowMs) =>
      effectiveStatusAt(nowMs) == MatchCrateStatus.unlocking &&
      adSpeedupsUsed < maxAdSpeedups;

  bool canUpgradeAt(int nowMs) {
    final st = effectiveStatusAt(nowMs);
    return (st == MatchCrateStatus.locked || st == MatchCrateStatus.unlocking) &&
        nextUpgradeId != null &&
        nextUpgradeId!.isNotEmpty;
  }

  factory MatchCrateSlot.empty(int slotIndex) => MatchCrateSlot(
    slotIndex: slotIndex,
    status: MatchCrateStatus.empty,
  );

  factory MatchCrateSlot.fromMap(Map<String, dynamic> map, {int fallbackIndex = 0}) {
    final idx = _mcInt(map['slotIndex'], fallback: fallbackIndex);
    final status = _parseCrateStatus(map['status']?.toString() ?? 'empty');
    final crateId = map['crateId']?.toString();
    if (status == MatchCrateStatus.empty || crateId == null || crateId.isEmpty) {
      return MatchCrateSlot.empty(idx);
    }
    final title = map['title']?.toString() ?? crateId;
    return MatchCrateSlot(
      slotIndex: idx,
      status: status,
      instanceId: map['instanceId']?.toString() ?? '',
      crateId: crateId,
      title: title,
      shortTitle: map['shortTitle']?.toString() ?? title,
      subtitle: map['subtitle']?.toString() ?? '',
      specialTag: map['specialTag']?.toString(),
      rarity: map['rarity']?.toString() ?? 'standard',
      obtainedAt: _mcInt(map['obtainedAt']),
      durationMs: _mcInt(map['durationMs']),
      unlockStartedAt: _mcInt(map['unlockStartedAt']),
      unlockEndsAt: _mcInt(map['unlockEndsAt']),
      adSpeedupsUsed: _mcInt(map['adSpeedupsUsed']),
      maxAdSpeedups: _mcInt(map['maxAdSpeedups'], fallback: 2),
      nextUpgradeId: map['nextUpgradeId']?.toString(),
      nextUpgradeTitle: map['nextUpgradeTitle']?.toString(),
      upgradedFrom: map['upgradedFrom']?.toString(),
    );
  }
}

@immutable
class MatchCrateCosmeticDrop {
  const MatchCrateCosmeticDrop({
    required this.itemId,
    required this.itemType,
    required this.title,
    required this.rarity,
    required this.isNew,
    required this.fallbackCoins,
  });

  final String itemId;
  final String itemType;
  final String title;
  final String rarity;
  final bool isNew;
  final int fallbackCoins;

  factory MatchCrateCosmeticDrop.fromMap(Map<String, dynamic> map) =>
      MatchCrateCosmeticDrop(
        itemId: map['itemId']?.toString() ?? '',
        itemType: map['itemType']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        rarity: map['rarity']?.toString() ?? 'rare',
        isNew: map['isNew'] == true,
        fallbackCoins: _mcInt(map['fallbackCoins']),
      );
}

@immutable
class MatchCrateSupportDrop {
  const MatchCrateSupportDrop({
    required this.itemId,
    required this.title,
    required this.overflowCoins,
    required this.full,
  });

  final String itemId;
  final String title;
  final int overflowCoins;
  final bool full;

  factory MatchCrateSupportDrop.fromMap(Map<String, dynamic> map) =>
      MatchCrateSupportDrop(
        itemId: map['itemId']?.toString() ?? '',
        title: map['title']?.toString() ?? '',
        overflowCoins: _mcInt(map['overflowCoins']),
        full: map['full'] == true,
      );
}

@immutable
class MatchCrateReward {
  const MatchCrateReward({
    required this.crateId,
    required this.crateTitle,
    required this.crateRarity,
    required this.coins,
    required this.totalCoinsAwarded,
    this.metaBoost,
    this.cosmetic,
    this.support,
    this.priceCoins = 0,
  });

  final String crateId;
  final String crateTitle;
  final String crateRarity;
  final int coins;
  final int totalCoinsAwarded;
  final BonusMetaBoostDrop? metaBoost;
  final MatchCrateCosmeticDrop? cosmetic;
  final MatchCrateSupportDrop? support;
  final int priceCoins;

  factory MatchCrateReward.fromMap(Map<String, dynamic> map) {
    final mbMap = _mcMap(map['metaBoost']);
    final cosMap = _mcMap(map['cosmetic']);
    final supMap = _mcMap(map['support']);
    return MatchCrateReward(
      crateId: map['crateId']?.toString() ?? '',
      crateTitle: map['crateTitle']?.toString() ?? '',
      crateRarity: map['crateRarity']?.toString() ?? 'standard',
      coins: _mcInt(map['coins']),
      totalCoinsAwarded: _mcInt(map['totalCoinsAwarded'], fallback: _mcInt(map['coins'])),
      metaBoost: mbMap.isEmpty ? null : BonusMetaBoostDrop.fromMap(mbMap),
      cosmetic: cosMap.isEmpty ? null : MatchCrateCosmeticDrop.fromMap(cosMap),
      support: supMap.isEmpty ? null : MatchCrateSupportDrop.fromMap(supMap),
      priceCoins: _mcInt(map['priceCoins']),
    );
  }
}

@immutable
class MatchCratesSnapshot {
  const MatchCratesSnapshot({
    required this.serverNowMs,
    required this.fetchedAt,
    required this.walletCoins,
    required this.slots,
    required this.catalog,
    required this.speedupBoostStock,
    required this.upgradeBoostStock,
    this.maxAdSpeedupsPerCrate = 2,
    this.adSpeedupMinutes = 60,
    this.boostSpeedupMinutes = 120,
  });

  final int serverNowMs;
  final DateTime fetchedAt;
  final int walletCoins;
  final List<MatchCrateSlot> slots;
  final List<MatchCrateDefinition> catalog;
  final int speedupBoostStock;
  final int upgradeBoostStock;
  final int maxAdSpeedupsPerCrate;
  final int adSpeedupMinutes;
  final int boostSpeedupMinutes;

  int estimatedNowMs(DateTime now) {
    final elapsed = now.difference(fetchedAt).inMilliseconds;
    return serverNowMs + (elapsed > 0 ? elapsed : 0);
  }

  MatchCrateDefinition? definitionFor(String? crateId) {
    if (crateId == null || crateId.isEmpty) return null;
    for (final def in catalog) {
      if (def.crateId == crateId) return def;
    }
    for (final def in defaultMatchCrateCatalog) {
      if (def.crateId == crateId) return def;
    }
    return null;
  }

  int get occupiedCount => slots.where((s) => !s.isEmpty).length;

  bool hasUnlockingSlot(DateTime now) => slots.any(
    (s) => s.status == MatchCrateStatus.unlocking || s.status == MatchCrateStatus.ready,
  );

  MatchCrateSlot? activeCountdownSlot(DateTime now) {
    final nowMs = estimatedNowMs(now);
    for (final s in slots) {
      if (s.effectiveStatusAt(nowMs) == MatchCrateStatus.unlocking) return s;
    }
    return null;
  }

  List<MatchCrateSlot> upgradeableSlots(DateTime now) {
    final nowMs = estimatedNowMs(now);
    return [for (final s in slots) if (s.canUpgradeAt(nowMs)) s];
  }

  factory MatchCratesSnapshot.empty({DateTime? now}) {
    final t = now ?? DateTime.now();
    return MatchCratesSnapshot(
      serverNowMs: t.millisecondsSinceEpoch,
      fetchedAt: t,
      walletCoins: 0,
      slots: List<MatchCrateSlot>.generate(4, MatchCrateSlot.empty),
      catalog: defaultMatchCrateCatalog,
      speedupBoostStock: 0,
      upgradeBoostStock: 0,
    );
  }

  factory MatchCratesSnapshot.fromMap(
    Map<String, dynamic> map, {
    DateTime? fetchedAt,
  }) {
    final now = fetchedAt ?? DateTime.now();
    final rawSlots = map['slots'] is List ? map['slots'] as List : const [];
    final slots = List<MatchCrateSlot>.generate(4, (i) {
      if (i < rawSlots.length && rawSlots[i] is Map) {
        return MatchCrateSlot.fromMap(
          Map<String, dynamic>.from(rawSlots[i] as Map),
          fallbackIndex: i,
        );
      }
      return MatchCrateSlot.empty(i);
    });
    final rawCatalog = map['catalog'] is List ? map['catalog'] as List : const [];
    final catalog = <MatchCrateDefinition>[
      for (final item in rawCatalog.whereType<Map>())
        MatchCrateDefinition.fromMap(Map<String, dynamic>.from(item)),
    ];
    final boostStock = _mcMap(map['crateBoostStock']);
    return MatchCratesSnapshot(
      serverNowMs: _mcInt(map['serverNowMs'], fallback: now.millisecondsSinceEpoch),
      fetchedAt: now,
      walletCoins: _mcInt(map['walletCoins']),
      slots: slots,
      catalog: catalog.isEmpty ? defaultMatchCrateCatalog : catalog,
      speedupBoostStock: _mcInt(boostStock['meta_crate_speedup']),
      upgradeBoostStock: _mcInt(boostStock['meta_crate_upgrade']),
      maxAdSpeedupsPerCrate: _mcInt(map['maxAdSpeedupsPerCrate'], fallback: 2),
      adSpeedupMinutes: _mcInt(map['adSpeedupMinutes'], fallback: 60),
      boostSpeedupMinutes: _mcInt(map['boostSpeedupMinutes'], fallback: 120),
    );
  }
}

@immutable
class MatchCrateOpenResponse {
  const MatchCrateOpenResponse({
    required this.opened,
    required this.replayed,
    required this.crateId,
    required this.reward,
    required this.snapshot,
    this.priceCoins = 0,
  });

  final bool opened;
  final bool replayed;
  final String crateId;
  final int priceCoins;
  final MatchCrateReward reward;
  final MatchCratesSnapshot snapshot;
}

@immutable
class MatchCrateAdSpeedupResponse {
  const MatchCrateAdSpeedupResponse({
    required this.slotIndex,
    required this.reducedMs,
    required this.replayed,
    required this.snapshot,
  });

  final int slotIndex;
  final int reducedMs;
  final bool replayed;
  final MatchCratesSnapshot snapshot;
}

/// Parsed `reward.awardedCrate` from PvP settlement payload.
@immutable
class AwardedMatchCrateNotice {
  const AwardedMatchCrateNotice({
    required this.granted,
    required this.full,
    this.slotIndex,
    this.crateId,
    this.title = '',
    this.rarity = 'standard',
    this.durationMs = 0,
    this.message = '',
  });

  final bool granted;
  final bool full;
  final int? slotIndex;
  final String? crateId;
  final String title;
  final String rarity;
  final int durationMs;
  final String message;

  static AwardedMatchCrateNotice? tryParse(Object? raw) {
    final map = _mcMap(raw);
    if (map.isEmpty) return null;
    return AwardedMatchCrateNotice(
      granted: map['granted'] == true,
      full: map['full'] == true,
      slotIndex: map['slotIndex'] == null ? null : _mcInt(map['slotIndex']),
      crateId: map['crateId']?.toString(),
      title: map['title']?.toString() ?? '',
      rarity: map['rarity']?.toString() ?? 'standard',
      durationMs: _mcInt(map['durationMs']),
      message: map['message']?.toString() ?? '',
    );
  }
}
