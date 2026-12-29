import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/free_rewards_models.dart';
import 'package:shared_xi/models/rewarded_ad_models.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/free_rewards_gateway.dart';
import 'package:shared_xi/services/rewarded_ads_gateway.dart';
import 'package:shared_xi/services/rewarded_ads_player.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/daily_wheel_dialog.dart';
import 'package:shared_xi/widgets/free_rewards_hub_dialog.dart';
import 'package:shared_xi/widgets/whats_new_carousel_dialog.dart';

FreeRewardsSnapshot _buildSnapshot({
  bool linked = true,
  bool pro = false,
  bool giftClaimed = false,
  int piggyAccumulated = 25,
  bool piggyClaimed = false,
  bool piggyDoubled = false,
  int piggyPaid = 0,
  int dailyBonusRemaining = 2,
  bool wheelSpun = false,
  int? wheelSliceIndex,
  FreeRewardPayload? wheelReward,
}) {
  final giftReady = !giftClaimed;
  final piggyCanClaim = piggyAccumulated > 0 && !piggyClaimed;
  final bonusReady = dailyBonusRemaining > 0;
  final wheelReady = !wheelSpun;
  return FreeRewardsSnapshot(
    dayKey: '2026-12-06',
    linked: linked,
    pro: pro,
    freeGift: FreeGiftState(
      ready: giftReady,
      claimed: giftClaimed,
      claimedAt: giftClaimed ? 1000 : 0,
      reward: giftClaimed
          ? const FreeRewardPayload(
              id: 'gift_coins_40',
              label: '+40',
              title: '+40 Link Coin',
              kind: 'coins',
              coins: 40,
            )
          : null,
    ),
    piggyBank: PiggyBankState(
      accumulated: piggyAccumulated,
      cap: 50,
      doubledAmount: (piggyAccumulated * 2).clamp(0, 100),
      claimed: piggyClaimed,
      doubled: piggyDoubled,
      paidCoins: piggyPaid,
      matches: piggyAccumulated > 0 ? 3 : 0,
    ),
    dailyBonus: DailyBonusAdState(
      enabled: true,
      amount: 20,
      remaining: dailyBonusRemaining,
      dailyLimit: 2,
      pro: pro,
      testingOnly: false,
    ),
    dailyWheel: DailyWheelState(
      ready: wheelReady,
      spun: wheelSpun,
      spunAt: wheelSpun ? 2000 : 0,
      sliceIndex: wheelSliceIndex,
      reward: wheelReward,
      slices: defaultWheelSlices,
    ),
    readyCount: (giftReady ? 1 : 0) +
        (piggyCanClaim ? 1 : 0) +
        (bonusReady ? 1 : 0) +
        (wheelReady ? 1 : 0),
  );
}

class _FakeFreeRewardsGateway implements FreeRewardsGateway {
  _FakeFreeRewardsGateway({
    bool linked = true,
    bool pro = false,
    int piggyAccumulated = 25,
    bool wheelSpun = false,
    int spinSliceIndex = 7,
  }) : _linked = linked,
       _pro = pro,
       _piggyAccumulated = piggyAccumulated,
       _wheelSpun = wheelSpun,
       _spinSliceIndex = spinSliceIndex;

  final bool _linked;
  final bool _pro;
  final int _piggyAccumulated;
  bool _giftClaimed = false;
  bool _piggyClaimed = false;
  bool _piggyDoubled = false;
  int _piggyPaid = 0;
  int _dailyBonusRemaining = 2;
  bool _wheelSpun;
  final int _spinSliceIndex;

  int statusCalls = 0;
  int claimPiggyCalls = 0;
  int spinWheelCalls = 0;
  int walletCoins = 100;

  @override
  bool get connected => _linked;

  FreeRewardsSnapshot _snapshot() {
    final wheelSlice = defaultWheelSlices[_spinSliceIndex];
    return _buildSnapshot(
      linked: _linked,
      pro: _pro,
      giftClaimed: _giftClaimed,
      piggyAccumulated: _piggyAccumulated,
      piggyClaimed: _piggyClaimed,
      piggyDoubled: _piggyDoubled,
      piggyPaid: _piggyPaid,
      dailyBonusRemaining: _dailyBonusRemaining,
      wheelSpun: _wheelSpun,
      wheelSliceIndex: _wheelSpun ? _spinSliceIndex : null,
      wheelReward: _wheelSpun
          ? FreeRewardPayload(
              id: wheelSlice.id,
              label: wheelSlice.label,
              title: wheelSlice.title,
              kind: wheelSlice.kind,
              coins: wheelSlice.coins,
              supportItemId: wheelSlice.supportItemId,
            )
          : null,
    );
  }

  void completeAdPlacement(String placement) {
    if (placement == 'free_gift_ad') {
      _giftClaimed = true;
      walletCoins += 40;
    } else if (placement == 'piggy_bank_double') {
      _piggyClaimed = true;
      _piggyDoubled = true;
      _piggyPaid = (_piggyAccumulated * 2).clamp(0, 100);
      walletCoins += _piggyPaid;
    } else if (placement == 'free_rewards_daily_bonus') {
      if (_dailyBonusRemaining > 0) {
        _dailyBonusRemaining -= 1;
        walletCoins += 20;
      }
    }
  }

  @override
  Future<FreeRewardsSnapshot> status() async {
    statusCalls += 1;
    return _snapshot();
  }

  @override
  Future<PiggyClaimResult> claimPiggy() async {
    claimPiggyCalls += 1;
    if (_piggyClaimed) {
      return PiggyClaimResult(
        granted: false,
        alreadyClaimed: true,
        coins: _piggyPaid,
        walletCoins: walletCoins,
        status: _snapshot(),
      );
    }
    _piggyClaimed = true;
    _piggyPaid = _piggyAccumulated;
    walletCoins += _piggyPaid;
    return PiggyClaimResult(
      granted: true,
      alreadyClaimed: false,
      coins: _piggyPaid,
      walletCoins: walletCoins,
      status: _snapshot(),
    );
  }

  @override
  Future<WheelSpinResult> spinWheel() async {
    spinWheelCalls += 1;
    final slice = defaultWheelSlices[_spinSliceIndex];
    final reward = FreeRewardPayload(
      id: slice.id,
      label: slice.label,
      title: slice.title,
      kind: slice.kind,
      coins: slice.coins,
      supportItemId: slice.supportItemId,
    );
    final already = _wheelSpun;
    if (!already) {
      _wheelSpun = true;
      walletCoins += slice.coins;
    }
    return WheelSpinResult(
      granted: !already,
      alreadySpun: already,
      sliceIndex: _spinSliceIndex,
      reward: reward,
      walletCoins: walletCoins,
      status: _snapshot(),
    );
  }
}

class _FakeAdsGateway implements RewardedAdsGateway {
  _FakeAdsGateway({
    required this.rewardsGateway,
    this.pro = false,
    this.enabled = true,
  });

  final _FakeFreeRewardsGateway rewardsGateway;
  bool pro;
  bool enabled;
  final List<String> preparedPlacements = <String>[];
  final List<String> cancelledTickets = <String>[];
  String? _lastPlacement;
  int _counter = 0;

  @override
  Future<RewardedAdStatus> status({String? ticketId}) async {
    final snap = await rewardsGateway.status();
    RewardedAdTicket? ticket;
    if (ticketId != null) {
      if (_lastPlacement != null) {
        rewardsGateway.completeAdPlacement(_lastPlacement!);
        _lastPlacement = null;
      }
      ticket = RewardedAdTicket(
        id: ticketId,
        amount: 20,
        status: 'credited',
        unitId: 'unit',
        userId: 'u1',
      );
    }
    return RewardedAdStatus(
      enabled: enabled,
      pro: pro,
      testingOnly: false,
      amount: snap.dailyBonus.amount,
      remaining: snap.dailyBonus.remaining,
      dailyLimit: snap.dailyBonus.dailyLimit,
      ticket: ticket,
    );
  }

  @override
  Future<RewardedAdTicket> prepare(String placement, String requestId) async {
    _counter += 1;
    preparedPlacements.add(placement);
    _lastPlacement = placement;
    return RewardedAdTicket(
      id: 'ticket_$_counter',
      amount: placement == 'piggy_bank_double' ? 50 : 20,
      status: pro ? 'verified' : 'pending',
      unitId: 'unit',
      userId: 'u1',
    );
  }

  @override
  Future<void> cancel(String ticketId) async {
    cancelledTickets.add(ticketId);
    _lastPlacement = null;
  }
}

class _FakeAdsPlayer implements RewardedAdsPlayer {
  bool test = false;
  bool earned = true;
  int loads = 0;
  int shows = 0;
  int disposals = 0;

  @override
  bool get supported => true;

  @override
  Future<bool> get testMode async => test;

  @override
  Future<LoadedRewardedAd> load() async {
    loads += 1;
    return _FakeLoadedAd(this);
  }
}

class _FakeLoadedAd implements LoadedRewardedAd {
  _FakeLoadedAd(this.player);
  final _FakeAdsPlayer player;

  @override
  Future<void> dispose() async {
    player.disposals += 1;
  }

  @override
  Future<bool> show(
    RewardedAdTicket? ticket, {
    required void Function() onStarted,
  }) async {
    player.shows += 1;
    onStarted();
    return player.earned;
  }
}

class _FakeStoreGateway extends StoreGateway {
  const _FakeStoreGateway();

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<StoreCatalogSnapshot> load() async => const StoreCatalogSnapshot(
    catalogVersion: 1,
    wallet: EconomyWallet(coins: 240, lifetimeEarned: 240, lifetimeSpent: 0),
    offers: <StoreOffer>[],
  );
}

HomeResourcesController _testResources() =>
    HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'u1', linked: true),
        readEnergy: () async => const {'available': 5, 'capacity': 5, 'enabled': true},
        watchWallet: () => const Stream.empty(),
      )
      ..account = (uid: 'u1', linked: true)
      ..wallet = const EconomyWallet(
        coins: 500,
        lifetimeEarned: 500,
        lifetimeSpent: 0,
      )
      ..energy = const {'available': 5, 'capacity': 5, 'enabled': true};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final (family, asset) in const [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
    }
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('FreeRewardsModels & Wheel geometry', () {
    test('parses FreeRewardsSnapshot, PiggyClaimResult, and WheelSpinResult', () {
      final snapshot = FreeRewardsSnapshot.fromMap({
        'dayKey': '2026-12-06',
        'linked': true,
        'pro': false,
        'freeGift': {'ready': true, 'claimed': false, 'claimedAt': 0},
        'piggyBank': {
          'accumulated': 32,
          'cap': 50,
          'doubledAmount': 64,
          'claimed': false,
          'doubled': false,
          'paidCoins': 0,
          'matches': 4,
        },
        'dailyBonus': {
          'enabled': true,
          'amount': 20,
          'remaining': 1,
          'dailyLimit': 2,
          'pro': false,
          'testingOnly': false,
        },
        'dailyWheel': {'ready': true, 'spun': false, 'spunAt': 0},
      });

      expect(snapshot.linked, isTrue);
      expect(snapshot.freeGift.ready, isTrue);
      expect(snapshot.piggyBank.canClaim, isTrue);
      expect(snapshot.piggyBank.doubledAmount, 64);
      expect(snapshot.dailyBonus.ready, isTrue);
      expect(snapshot.dailyWheel.slices.length, 8);
      expect(snapshot.readyCount, 4);

      final claim = PiggyClaimResult.fromMap({
        'granted': true,
        'alreadyClaimed': false,
        'coins': 32,
        'walletCoins': 232,
        'status': {'dayKey': '2026-12-06', 'linked': true},
      });
      expect(claim.granted, isTrue);
      expect(claim.coins, 32);
      expect(claim.walletCoins, 232);

      final spin = WheelSpinResult.fromMap({
        'granted': true,
        'alreadySpun': false,
        'sliceIndex': 5,
        'reward': {
          'id': 'hint_strong',
          'label': 'Güçlü',
          'title': '+1 Güçlü İpucu',
          'kind': 'support',
          'coins': 0,
          'supportItemId': 'boost_strong',
          'overflowCoins': 25,
        },
        'walletCoins': 257,
        'status': {'dayKey': '2026-12-06', 'linked': true},
      });
      expect(spin.sliceIndex, 5);
      expect(spin.reward.supportItemId, 'boost_strong');
      expect(spin.reward.overflowCoins, 25);
    });

    test('wheelTargetRotation aligns every slice centered under top pointer', () {
      const count = 8;
      const sweep = (2 * math.pi) / count;
      for (var i = 0; i < count; i++) {
        final angle = wheelTargetRotation(i, count, turns: 5);
        expect(angle, greaterThanOrEqualTo(5 * 2 * math.pi));
        final rotatedMid = (-math.pi / 2 + i * sweep + angle) % (2 * math.pi);
        expect(rotatedMid, closeTo(3 * math.pi / 2, 1e-9));
      }
    });
  });

  group('WhatsNewCarouselDialog', () {
    testWidgets('navigates all 3 slides and opens rewards on final CTA', (tester) async {
      bool? dialogResult;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    dialogResult = await showDialog<bool>(
                      context: context,
                      builder: (_) => const WhatsNewCarouselDialog(),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Ücretsiz Ödüller'), findsOneWidget);
      expect(find.text('YENİ'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('whats-new-next')));
      await tester.pumpAndSettle();
      expect(find.text('Maç Kumbarası'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('whats-new-next')));
      await tester.pumpAndSettle();
      expect(find.text('Günlük Çark'), findsOneWidget);
      expect(find.text('Ücretsiz Ödülleri Aç'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('whats-new-next')));
      await tester.pumpAndSettle();
      expect(dialogResult, isTrue);
    });

    testWidgets('skip button dismisses and maybeShow persists whatsNewSeenVersion', (
      tester,
    ) async {
      final prefs = await AppPreferences.load();
      addTearDown(prefs.dispose);
      expect(prefs.whatsNewSeenVersion, 0);

      var openRewardsCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: PreferencesScope(
            preferences: prefs,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => unawaited(
                      WhatsNewCarouselDialog.maybeShow(
                        context,
                        onOpenFreeRewards: () => openRewardsCount += 1,
                      ),
                    ),
                    child: const Text('Trigger'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.byType(WhatsNewCarouselDialog), findsOneWidget);
      expect(prefs.whatsNewSeenVersion, WhatsNewCarouselDialog.currentVersion);

      await tester.tap(find.byKey(const ValueKey('whats-new-skip')));
      await tester.pumpAndSettle();
      expect(find.byType(WhatsNewCarouselDialog), findsNothing);
      expect(openRewardsCount, 0);

      // Second trigger must stay silent once currentVersion is seen.
      await tester.tap(find.text('Trigger'));
      await tester.pumpAndSettle();
      expect(find.byType(WhatsNewCarouselDialog), findsNothing);
    });
  });

  group('FreeRewardsHubDialog & DailyWheelDialog', () {
    testWidgets('shows Google link banner for guests and triggers onOpenSignIn', (
      tester,
    ) async {
      final gw = _FakeFreeRewardsGateway(linked: false);
      final adsGw = _FakeAdsGateway(rewardsGateway: gw);
      final player = _FakeAdsPlayer();
      var signInTapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              gateway: gw,
              adsGateway: adsGw,
              player: player,
              pollInterval: Duration.zero,
              onOpenSignIn: () => signInTapped += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('free-rewards-guest-banner')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('free-rewards-link-btn')));
      await tester.pumpAndSettle();
      expect(signInTapped, 1);
    });

    testWidgets('Ücretsiz Hediye completes non-Pro rewarded ad and handles early dismiss', (
      tester,
    ) async {
      final gw = _FakeFreeRewardsGateway();
      final adsGw = _FakeAdsGateway(rewardsGateway: gw);
      final player = _FakeAdsPlayer()..earned = false;
      var changed = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              gateway: gw,
              adsGateway: adsGw,
              player: player,
              pollInterval: Duration.zero,
              onChanged: () => changed += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Dismiss ad early -> cancel called, reward remains unclaimed.
      await tester.tap(find.byKey(const ValueKey('free-reward-gift-cta')));
      await tester.pumpAndSettle();
      expect(adsGw.preparedPlacements, ['free_gift_ad']);
      expect(adsGw.cancelledTickets, ['ticket_1']);
      expect(player.loads, 1);
      expect(player.disposals, 1);
      expect(changed, 0);
      expect(find.text('Reklam tamamlanmadı. Ödül hakkın kullanılmadı.'), findsOneWidget);

      // Complete rewarded ad -> verified & refreshed, gift marked claimed.
      player.earned = true;
      await tester.tap(find.byKey(const ValueKey('free-reward-gift-cta')));
      await tester.pumpAndSettle();
      expect(adsGw.preparedPlacements, ['free_gift_ad', 'free_gift_ad']);
      expect(changed, 1);
      expect(find.text('Ücretsiz Hediye: +40 Link Coin'), findsOneWidget);
      expect(find.text('Alındı'), findsAtLeastNWidgets(1));
    });

    testWidgets('Pro user skips ad load/show on Ücretsiz Hediye', (tester) async {
      final gw = _FakeFreeRewardsGateway(pro: true);
      final adsGw = _FakeAdsGateway(rewardsGateway: gw, pro: true);
      final player = _FakeAdsPlayer();
      var changed = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              gateway: gw,
              adsGateway: adsGw,
              player: player,
              pollInterval: Duration.zero,
              onChanged: () => changed += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('free-reward-gift-cta')));
      await tester.pumpAndSettle();
      expect(player.loads, 0);
      expect(player.shows, 0);
      expect(adsGw.preparedPlacements, ['free_gift_ad']);
      expect(changed, 1);
      expect(find.text('Ücretsiz Hediye: +40 Link Coin'), findsOneWidget);
    });

    testWidgets('Maç Kumbarası shows Maç Oyna when 0 and allows 1x claim or 2x Katla', (
      tester,
    ) async {
      // Case 1: 0 accumulated
      final emptyGw = _FakeFreeRewardsGateway(piggyAccumulated: 0);
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              gateway: emptyGw,
              adsGateway: _FakeAdsGateway(rewardsGateway: emptyGw),
              player: _FakeAdsPlayer(),
              pollInterval: Duration.zero,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Maç Oyna'), findsOneWidget);
      expect(find.byKey(const ValueKey('free-reward-piggy-double-cta')), findsNothing);

      // Case 2: 1x claim
      final claimGw = _FakeFreeRewardsGateway(piggyAccumulated: 25);
      var changed = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              key: UniqueKey(),
              gateway: claimGw,
              adsGateway: _FakeAdsGateway(rewardsGateway: claimGw),
              player: _FakeAdsPlayer(),
              pollInterval: Duration.zero,
              onChanged: () => changed += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('+25 Al'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('free-reward-piggy-claim-cta')));
      await tester.pumpAndSettle();
      expect(claimGw.claimPiggyCalls, 1);
      expect(changed, 1);
      expect(find.text('Alındı (+25)'), findsOneWidget);

      // Case 3: 2x Katla
      final doubleGw = _FakeFreeRewardsGateway(piggyAccumulated: 25);
      final doubleAds = _FakeAdsGateway(rewardsGateway: doubleGw);
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              key: UniqueKey(),
              gateway: doubleGw,
              adsGateway: doubleAds,
              player: _FakeAdsPlayer(),
              pollInterval: Duration.zero,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('free-reward-piggy-double-cta')));
      await tester.pumpAndSettle();
      expect(doubleAds.preparedPlacements, ['piggy_bank_double']);
      expect(find.text('Alındı (+50)'), findsOneWidget);
    });

    testWidgets('Günün Bonusu and Günlük Çark update hub state on completion', (
      tester,
    ) async {
      final gw = _FakeFreeRewardsGateway(spinSliceIndex: 7);
      final adsGw = _FakeAdsGateway(rewardsGateway: gw);
      final player = _FakeAdsPlayer();
      var changed = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: FreeRewardsHubDialog(
              gateway: gw,
              adsGateway: adsGw,
              player: player,
              pollInterval: Duration.zero,
              onChanged: () => changed += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Daily bonus ad
      expect(find.text('+20 Link Coin · 2/2 hak'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('free-reward-daily-bonus-cta')));
      await tester.pumpAndSettle();
      expect(adsGw.preparedPlacements, ['free_rewards_daily_bonus']);
      expect(find.text('+20 Link Coin · 1/2 hak'), findsOneWidget);
      expect(changed, 1);

      // Daily Wheel open -> spin -> done
      final wheelCta = find.byKey(const ValueKey('free-reward-wheel-cta'));
      await tester.ensureVisible(wheelCta);
      await tester.pumpAndSettle();
      await tester.tap(wheelCta);
      await tester.pumpAndSettle();
      expect(find.byType(DailyWheelDialog), findsOneWidget);

      final spinBtn = find.byKey(const ValueKey('wheel-spin-btn'));
      await tester.ensureVisible(spinBtn);
      await tester.pumpAndSettle();
      await tester.tap(spinBtn);
      await tester.pumpAndSettle();
      expect(gw.spinWheelCalls, 1);
      expect(find.byKey(const ValueKey('wheel-reward-card')), findsOneWidget);
      expect(find.text('+100 Link Coin'), findsOneWidget);

      final doneBtn = find.byKey(const ValueKey('wheel-done-btn'));
      await tester.ensureVisible(doneBtn);
      await tester.pumpAndSettle();
      await tester.tap(doneBtn);
      await tester.pumpAndSettle();
      expect(find.byType(DailyWheelDialog), findsNothing);
      expect(changed, 2);
      expect(find.text('İncele'), findsOneWidget);
    });
  });

  group('320x640 at 2.0x text scale & dark/light themes', () {
    testWidgets('all promo dialogs render with zero overflow on dark and light themes', (
      tester,
    ) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;

      for (final dark in const [true, false]) {
        final gw = _FakeFreeRewardsGateway();
        final theme = dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light;

        Widget wrap(Widget child) => MaterialApp(
          key: UniqueKey(),
          theme: theme,
          builder: (context, inner) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2.0),
            ),
            child: inner!,
          ),
          home: Scaffold(body: child),
        );

        await tester.pumpWidget(wrap(const WhatsNewCarouselDialog()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrap(
            FreeRewardsHubDialog(
              gateway: gw,
              adsGateway: _FakeAdsGateway(rewardsGateway: gw),
              player: _FakeAdsPlayer(),
              pollInterval: Duration.zero,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          wrap(
            DailyWheelDialog(
              initialState: _buildSnapshot().dailyWheel,
              gateway: gw,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('Entry points on ArenaLobbyPage and StorePage', () {
    testWidgets('ArenaLobbyPage displays arena-free-rewards-card and invokes callback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: ArenaLobbyPage(
              resources: _testResources(),
              loadResources: false,
              active: true,
              onOpenFreeRewards: () => opened += 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('arena-free-rewards-card'));
      expect(card, findsOneWidget);
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();

      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('StorePage displays store-free-rewards-banner and invokes callback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(416, 896);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var opened = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: StorePage(
            gateway: const _FakeStoreGateway(),
            onOpenFreeRewards: () => opened += 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final banner = find.byKey(const ValueKey('store-free-rewards-banner'));
      expect(banner, findsOneWidget);

      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets(
      'free_gift_ad and piggy_bank_double still work when generic rewarded ads are disabled',
      (tester) async {
        tester.view.physicalSize = const Size(416, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final rewards = _FakeFreeRewardsGateway(piggyAccumulated: 25);
        final ads = _FakeAdsGateway(rewardsGateway: rewards, enabled: false);
        final player = _FakeAdsPlayer();

        await tester.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: Scaffold(
              body: FreeRewardsHubDialog(
                gateway: rewards,
                adsGateway: ads,
                player: player,
                pollInterval: Duration.zero,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('free-reward-gift-cta')));
        await tester.pumpAndSettle();
        expect(ads.preparedPlacements, contains('free_gift_ad'));

        await tester.tap(
          find.byKey(const ValueKey('free-reward-piggy-double-cta')),
        );
        await tester.pumpAndSettle();
        expect(ads.preparedPlacements, contains('piggy_bank_double'));

        // Generic daily bonus remains gated when enabled == false.
        final bonusBtn = find.byKey(
          const ValueKey('free-reward-daily-bonus-cta'),
        );
        expect(bonusBtn, findsOneWidget);
        await tester.tap(bonusBtn);
        await tester.pumpAndSettle();
        expect(
          ads.preparedPlacements,
          isNot(contains('free_rewards_daily_bonus')),
        );
        expect(find.text('Ödüllü reklamlar şu anda kapalı.'), findsOneWidget);
      },
    );

    testWidgets(
      'DailyWheelDialog blocks back pop while spinning and returns result on back pop after spin',
      (tester) async {
        final spinCompleter = Completer<WheelSpinResult>();
        final gw = _CompleterWheelGateway(spinCompleter);
        WheelSpinResult? poppedResult;
        var dialogClosed = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () async {
                      poppedResult = await showDailyWheelDialog(
                        context,
                        initialState: _buildSnapshot().dailyWheel,
                        gateway: gw,
                      );
                      dialogClosed = true;
                    },
                    child: const Text('Çarkı aç'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Çarkı aç'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('wheel-spin-btn')));
        await tester.pump();

        // Back button while spinning must NOT close the dialog.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(dialogClosed, isFalse);
        expect(find.byType(DailyWheelDialog), findsOneWidget);

        final spunSnap = _buildSnapshot(
          wheelSpun: true,
          wheelSliceIndex: 6,
          wheelReward: const FreeRewardPayload(
            id: 'meta_boost',
            label: 'Takviye',
            title: '+1 Meta Takviye',
            kind: 'meta_boost',
            coins: 0,
            metaBoostId: 'meta_double_coin',
          ),
        );
        final expected = WheelSpinResult(
          granted: true,
          alreadySpun: false,
          sliceIndex: 6,
          reward: spunSnap.dailyWheel.reward!,
          walletCoins: 100,
          status: spunSnap,
        );
        spinCompleter.complete(expected);
        await tester.pumpAndSettle();

        // Back button after spin finishes closes the dialog AND preserves the result.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(dialogClosed, isTrue);
        expect(poppedResult, isNotNull);
        expect(poppedResult!.sliceIndex, 6);
        expect(poppedResult!.reward.title, '+1 Meta Takviye');
      },
    );
  });
}

class _CompleterWheelGateway implements FreeRewardsGateway {
  _CompleterWheelGateway(this.completer);
  final Completer<WheelSpinResult> completer;

  @override
  bool get connected => true;

  @override
  Future<FreeRewardsSnapshot> status() async => _buildSnapshot();

  @override
  Future<PiggyClaimResult> claimPiggy() => throw UnimplementedError();

  @override
  Future<WheelSpinResult> spinWheel() => completer.future;
}
