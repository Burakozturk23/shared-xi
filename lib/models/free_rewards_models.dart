import 'package:flutter/foundation.dart';

import 'rewarded_ad_models.dart';

Map<String, dynamic> _asMap(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

int _asInt(Object? raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? fallback;
}

@immutable
class FreeRewardPayload {
  const FreeRewardPayload({
    required this.id,
    required this.label,
    required this.title,
    required this.kind,
    required this.coins,
    this.supportItemId,
    this.metaBoostId,
    this.doubled = false,
    this.overflowCoins = 0,
  });

  final String id;
  final String label;
  final String title;
  final String kind;
  final int coins;
  final String? supportItemId;
  final String? metaBoostId;
  final bool doubled;
  final int overflowCoins;

  factory FreeRewardPayload.fromMap(Map<String, dynamic> map) {
    final label = map['label']?.toString() ?? '';
    final title = map['title']?.toString() ?? label;
    final sup = map['supportItemId']?.toString();
    final mb = map['metaBoostId']?.toString();
    return FreeRewardPayload(
      id: map['id']?.toString() ?? '',
      label: label,
      title: title,
      kind: map['kind']?.toString() ?? 'coins',
      coins: _asInt(map['coins']),
      supportItemId: sup == null || sup.isEmpty ? null : sup,
      metaBoostId: mb == null || mb.isEmpty ? null : mb,
      doubled: map['doubled'] == true,
      overflowCoins: _asInt(map['overflowCoins']),
    );
  }
}

@immutable
class FreeGiftState {
  const FreeGiftState({
    required this.ready,
    required this.claimed,
    required this.claimedAt,
    this.reward,
  });

  final bool ready;
  final bool claimed;
  final int claimedAt;
  final FreeRewardPayload? reward;

  factory FreeGiftState.fromMap(Map<String, dynamic> map) {
    final rewardMap = _asMap(map['reward']);
    return FreeGiftState(
      ready: map['ready'] == true,
      claimed: map['claimed'] == true,
      claimedAt: _asInt(map['claimedAt']),
      reward: rewardMap.isEmpty ? null : FreeRewardPayload.fromMap(rewardMap),
    );
  }
}

@immutable
class PiggyBankState {
  const PiggyBankState({
    required this.accumulated,
    required this.cap,
    required this.doubledAmount,
    required this.claimed,
    required this.doubled,
    required this.paidCoins,
    required this.matches,
  });

  final int accumulated;
  final int cap;
  final int doubledAmount;
  final bool claimed;
  final bool doubled;
  final int paidCoins;
  final int matches;

  bool get canClaim => accumulated > 0 && !claimed;

  factory PiggyBankState.fromMap(Map<String, dynamic> map) {
    final acc = _asInt(map['accumulated']);
    final cap = _asInt(map['cap'], fallback: 50);
    final dbl = _asInt(map['doubledAmount'], fallback: (acc * 2).clamp(0, cap * 2));
    return PiggyBankState(
      accumulated: acc,
      cap: cap,
      doubledAmount: dbl,
      claimed: map['claimed'] == true,
      doubled: map['doubled'] == true,
      paidCoins: _asInt(map['paidCoins']),
      matches: _asInt(map['matches']),
    );
  }
}

@immutable
class DailyBonusAdState {
  const DailyBonusAdState({
    required this.enabled,
    required this.amount,
    required this.remaining,
    required this.dailyLimit,
    required this.pro,
    required this.testingOnly,
  });

  final bool enabled;
  final int amount;
  final int remaining;
  final int dailyLimit;
  final bool pro;
  final bool testingOnly;

  bool get ready => enabled && remaining > 0;

  factory DailyBonusAdState.fromMap(Map<String, dynamic> map) => DailyBonusAdState(
    enabled: map['enabled'] == true,
    amount: _asInt(map['amount'], fallback: 20),
    remaining: _asInt(map['remaining']),
    dailyLimit: _asInt(map['dailyLimit'], fallback: 2),
    pro: map['pro'] == true,
    testingOnly: map['testingOnly'] == true,
  );
}

@immutable
class WheelSlice {
  const WheelSlice({
    required this.index,
    required this.id,
    required this.label,
    required this.title,
    required this.kind,
    required this.coins,
    this.supportItemId,
    required this.weight,
  });

  final int index;
  final String id;
  final String label;
  final String title;
  final String kind;
  final int coins;
  final String? supportItemId;
  final int weight;

  factory WheelSlice.fromMap(Map<String, dynamic> map, {int fallbackIndex = 0}) {
    final sup = map['supportItemId']?.toString();
    return WheelSlice(
      index: _asInt(map['index'], fallback: fallbackIndex),
      id: map['id']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      title: map['title']?.toString() ?? '',
      kind: map['kind']?.toString() ?? 'coins',
      coins: _asInt(map['coins']),
      supportItemId: sup == null || sup.isEmpty ? null : sup,
      weight: _asInt(map['weight'], fallback: 1),
    );
  }
}

const List<WheelSlice> defaultWheelSlices = <WheelSlice>[
  WheelSlice(index: 0, id: 'coins_10', label: '+10', title: '+10 Link Coin', kind: 'coins', coins: 10, weight: 26),
  WheelSlice(index: 1, id: 'coins_15', label: '+15', title: '+15 Link Coin', kind: 'coins', coins: 15, weight: 24),
  WheelSlice(index: 2, id: 'coins_25', label: '+25', title: '+25 Link Coin', kind: 'coins', coins: 25, weight: 18),
  WheelSlice(index: 3, id: 'hint_basic', label: 'İpucu', title: '+1 Temel İpucu', kind: 'support', coins: 0, supportItemId: 'boost_basic', weight: 11),
  WheelSlice(index: 4, id: 'coins_35', label: '+35', title: '+35 Link Coin', kind: 'coins', coins: 35, weight: 9),
  WheelSlice(index: 5, id: 'hint_strong', label: 'Güçlü', title: '+1 Güçlü İpucu', kind: 'support', coins: 0, supportItemId: 'boost_strong', weight: 6),
  WheelSlice(index: 6, id: 'meta_boost', label: 'Takviye', title: '+1 Meta Takviye', kind: 'meta_boost', coins: 0, weight: 4),
  WheelSlice(index: 7, id: 'jackpot_100', label: '100 ★', title: '+100 Link Coin', kind: 'jackpot', coins: 100, weight: 2),
];

@immutable
class DailyWheelState {
  const DailyWheelState({
    required this.ready,
    required this.spun,
    required this.spunAt,
    this.sliceIndex,
    this.reward,
    this.extraSpins = 0,
    this.doubleActive = false,
    required this.slices,
  });

  final bool ready;
  final bool spun;
  final int spunAt;
  final int? sliceIndex;
  final FreeRewardPayload? reward;
  final int extraSpins;
  final bool doubleActive;
  final List<WheelSlice> slices;

  bool get canSpinNow => !spun || extraSpins > 0;

  factory DailyWheelState.fromMap(Map<String, dynamic> map) {
    final rawSlices = map['slices'];
    final slices = <WheelSlice>[];
    if (rawSlices is List) {
      for (var i = 0; i < rawSlices.length; i++) {
        final item = _asMap(rawSlices[i]);
        if (item.isNotEmpty) slices.add(WheelSlice.fromMap(item, fallbackIndex: i));
      }
    }
    final rewardMap = _asMap(map['reward']);
    return DailyWheelState(
      ready: map['ready'] == true,
      spun: map['spun'] == true,
      spunAt: _asInt(map['spunAt']),
      sliceIndex: map['sliceIndex'] == null ? null : _asInt(map['sliceIndex']),
      reward: rewardMap.isEmpty ? null : FreeRewardPayload.fromMap(rewardMap),
      extraSpins: _asInt(map['extraSpins']),
      doubleActive: map['doubleActive'] == true,
      slices: slices.isEmpty ? defaultWheelSlices : slices,
    );
  }
}

@immutable
class FreeRewardsSnapshot {
  const FreeRewardsSnapshot({
    required this.dayKey,
    required this.linked,
    required this.pro,
    required this.freeGift,
    required this.piggyBank,
    required this.dailyBonus,
    required this.dailyWheel,
    required this.readyCount,
    this.pendingTicket,
  });

  final String dayKey;
  final bool linked;
  final bool pro;
  final FreeGiftState freeGift;
  final PiggyBankState piggyBank;
  final DailyBonusAdState dailyBonus;
  final DailyWheelState dailyWheel;
  final int readyCount;
  final RewardedAdTicket? pendingTicket;

  factory FreeRewardsSnapshot.fromMap(Map<String, dynamic> map) {
    final fg = FreeGiftState.fromMap(_asMap(map['freeGift']));
    final pb = PiggyBankState.fromMap(_asMap(map['piggyBank']));
    final db = DailyBonusAdState.fromMap(_asMap(map['dailyBonus']));
    final dw = DailyWheelState.fromMap(_asMap(map['dailyWheel']));
    final computedReady =
        (fg.ready ? 1 : 0) +
        (pb.canClaim ? 1 : 0) +
        (db.ready ? 1 : 0) +
        (dw.ready ? 1 : 0);
    return FreeRewardsSnapshot(
      dayKey: map['dayKey']?.toString() ?? '',
      linked: map['linked'] == true,
      pro: map['pro'] == true,
      freeGift: fg,
      piggyBank: pb,
      dailyBonus: db,
      dailyWheel: dw,
      readyCount: map['readyCount'] == null ? computedReady : _asInt(map['readyCount']),
      pendingTicket: map['pendingTicket'] is Map
          ? RewardedAdTicket.fromMap(_asMap(map['pendingTicket']))
          : null,
    );
  }
}

@immutable
class PiggyClaimResult {
  const PiggyClaimResult({
    required this.granted,
    required this.alreadyClaimed,
    required this.coins,
    required this.walletCoins,
    required this.status,
  });

  final bool granted;
  final bool alreadyClaimed;
  final int coins;
  final int walletCoins;
  final FreeRewardsSnapshot status;

  factory PiggyClaimResult.fromMap(Map<String, dynamic> map) => PiggyClaimResult(
    granted: map['granted'] == true,
    alreadyClaimed: map['alreadyClaimed'] == true,
    coins: _asInt(map['coins']),
    walletCoins: _asInt(map['walletCoins']),
    status: FreeRewardsSnapshot.fromMap(_asMap(map['status'])),
  );
}

@immutable
class WheelSpinResult {
  const WheelSpinResult({
    required this.granted,
    required this.alreadySpun,
    required this.sliceIndex,
    required this.reward,
    required this.walletCoins,
    required this.status,
  });

  final bool granted;
  final bool alreadySpun;
  final int sliceIndex;
  final FreeRewardPayload reward;
  final int walletCoins;
  final FreeRewardsSnapshot status;

  factory WheelSpinResult.fromMap(Map<String, dynamic> map) => WheelSpinResult(
    granted: map['granted'] == true,
    alreadySpun: map['alreadySpun'] == true,
    sliceIndex: _asInt(map['sliceIndex']),
    reward: FreeRewardPayload.fromMap(_asMap(map['reward'])),
    walletCoins: _asInt(map['walletCoins']),
    status: FreeRewardsSnapshot.fromMap(_asMap(map['status'])),
  );
}
