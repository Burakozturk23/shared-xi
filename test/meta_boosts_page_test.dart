import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/daily_streak.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/meta_boost_models.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/screens/meta_boosts_page.dart';
import 'package:shared_xi/services/ads_consent_service.dart';
import 'package:shared_xi/services/meta_boost_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/store_showcase_sheets.dart';

class _FakeMetaBoostGateway extends MetaBoostGateway {
  _FakeMetaBoostGateway({required MetaBoostsSnapshot initial})
    : _current = initial;

  @override
  bool get connected => true;

  MetaBoostsSnapshot _current;
  final List<String> activatedBoostIds = <String>[];

  @override
  Future<MetaBoostsSnapshot> fetch() async => _current;

  @override
  Future<ActivateMetaBoostResult> activate({
    required String boostId,
    required String requestId,
  }) async {
    activatedBoostIds.add(boostId);
    final nextInv = Map<String, int>.from(_current.inventory);
    final nextActive = Map<String, ActiveMetaBoost>.from(_current.active);
    var nextExtraSpins = _current.extraSpins;

    nextInv[boostId] = ((nextInv[boostId] ?? 0) - 1).clamp(0, 99);
    if (boostId == 'meta_extra_spin') {
      nextExtraSpins += 1;
    } else if (boostId != 'meta_pass_step') {
      final prev = nextActive[boostId]?.expiresAtMs ?? _current.serverNowMs;
      final base = prev > _current.serverNowMs ? prev : _current.serverNowMs;
      nextActive[boostId] = ActiveMetaBoost(
        boostId: boostId,
        activatedAtMs: _current.serverNowMs,
        expiresAtMs: base + 86400000,
      );
    }

    _current = MetaBoostsSnapshot(
      serverNowMs: _current.serverNowMs,
      fetchedAt: _current.fetchedAt,
      proActive: _current.proActive,
      walletCoins: _current.walletCoins,
      extraSpins: nextExtraSpins,
      catalog: _current.catalog,
      inventory: nextInv,
      active: nextActive,
      multipliers: MetaBoostMultipliers(
        coinMultiplier: nextActive.containsKey('meta_double_coin') ? 2 : 1,
        wheelMultiplier: nextActive.containsKey('meta_double_wheel') ? 2 : 1,
        seasonXpMultiplier: nextActive.containsKey('meta_double_season_xp')
            ? 2
            : 1,
        adFreeActive: nextActive.containsKey('meta_ad_free_day'),
      ),
    );

    return ActivateMetaBoostResult(
      activated: true,
      replayed: false,
      boostId: boostId,
      proWarning: boostId == 'meta_ad_free_day' && _current.proActive
          ? 'Linkball Pro aboneliğin zaten reklamsız deneyim sağlıyor.'
          : null,
      snapshot: _current,
    );
  }
}

MetaBoostsSnapshot _sampleSnapshot({
  required DateTime now,
  bool proActive = false,
  Map<String, int>? inventory,
  Map<String, ActiveMetaBoost>? active,
  int extraSpins = 1,
}) {
  final nowMs = now.millisecondsSinceEpoch;
  return MetaBoostsSnapshot(
    serverNowMs: nowMs,
    fetchedAt: now,
    proActive: proActive,
    walletCoins: 420,
    extraSpins: extraSpins,
    catalog: defaultMetaBoostCatalog,
    inventory:
        inventory ??
        <String, int>{
          'meta_extra_spin': 2,
          'meta_pass_step': 0,
          'meta_double_coin': 2,
          'meta_double_wheel': 0,
          'meta_streak_shield': 1,
          'meta_double_season_xp': 1,
          'meta_ad_free_day': 1,
        },
    active:
        active ??
        <String, ActiveMetaBoost>{
          'meta_double_coin': ActiveMetaBoost(
            boostId: 'meta_double_coin',
            activatedAtMs: nowMs - 3600000,
            expiresAtMs:
                nowMs +
                const Duration(hours: 18, minutes: 24).inMilliseconds,
          ),
        },
    multipliers: const MetaBoostMultipliers(coinMultiplier: 2),
  );
}

Widget _wrap(
  Widget child, {
  Size size = const Size(400, 860),
  double textScale = 1.0,
}) => MaterialApp(
  theme: OrtakSahaTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: child,
  ),
);

void main() {
  tearDown(() {
    MetaBoostService.instance.clear();
  });

  testWidgets(
    'MetaBoostsPage renders 7 boosts, active countdown strip, CTA states and info dialog',
    (tester) async {
      tester.view.physicalSize = const Size(420, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 20, 12, 0);
      final gateway = _FakeMetaBoostGateway(initial: _sampleSnapshot(now: now));
      var openedCrates = false;

      await tester.pumpWidget(
        _wrap(
          MetaBoostsPage(
            gateway: gateway,
            clock: () => now,
            onOpenCrates: () => openedCrates = true,
            onOpenFreeRewards: () {},
          ),
          size: const Size(420, 960),
        ),
      );
      await tester.pump();
      await tester.pump();

      // Active summary strip shows active timed countdown & extra spin count.
      expect(find.byKey(const ValueKey('meta-boosts-active-strip')), findsOneWidget);
      expect(find.textContaining('Çifte Coin · 18s 24d'), findsOneWidget);
      expect(find.text('Ekstra Çark · 1'), findsOneWidget);

      // Stock pills & CTA labels match each state.
      expect(find.text('2 / 5'), findsOneWidget);
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('0 / 5'), findsOneWidget);
      expect(find.text('Kullan'), findsWidgets);
      expect(find.text('+24s Uzat'), findsOneWidget);
      expect(find.text('Otomatik Koruma'), findsOneWidget);
      expect(find.text('Kasalar ve Ödüllerden Kazan'), findsWidgets);

      // Info (i) dialog shows the 3 concise Turkish rules.
      await tester.tap(find.byKey(const ValueKey('meta-boosts-info-btn')));
      await tester.pump();
      expect(find.byKey(const ValueKey('meta-boosts-info-dialog')), findsOneWidget);
      expect(find.textContaining('24 saat'), findsWidgets);
      expect(find.textContaining('Link Coin'), findsWidgets);
      expect(find.textContaining('Seri Kalkanı'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('meta-boosts-info-close-btn')));
      await tester.pump();

      // Activating timed already-active boost (+24s Uzat) extends duration.
      final extendFinder = find.byKey(const ValueKey('meta-boost-cta-meta_double_coin'));
      await tester.ensureVisible(extendFinder);
      await tester.pump();
      await tester.tap(extendFinder);
      await tester.pump();
      expect(gateway.activatedBoostIds, contains('meta_double_coin'));
      expect(find.textContaining('1g 18s'), findsWidgets);

      // Tapping zero-stock boost opens the earn sources bottom sheet.
      final emptyFinder = find.byKey(const ValueKey('meta-boost-cta-meta_pass_step'));
      await tester.ensureVisible(emptyFinder);
      await tester.pump();
      await tester.tap(emptyFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const ValueKey('meta-boost-earn-crates-btn')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('meta-boost-earn-crates-btn')));
      await tester.pump();
      expect(openedCrates, isTrue);
    },
  );

  testWidgets(
    'Pro subscriber gets warning before activating Reklamsız Gün and ad gate suppresses non-rewarded ads',
    (tester) async {
      tester.view.physicalSize = const Size(420, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 20, 12, 0);
      final gateway = _FakeMetaBoostGateway(
        initial: _sampleSnapshot(now: now, proActive: true, active: const {}),
      );

      await tester.pumpWidget(
        _wrap(
          MetaBoostsPage(gateway: gateway, clock: () => now),
          size: const Size(420, 960),
        ),
      );
      await tester.pump();
      await tester.pump();

      final adFreeBtn = find.byKey(const ValueKey('meta-boost-cta-meta_ad_free_day'));
      await tester.scrollUntilVisible(adFreeBtn, 220);
      await tester.ensureVisible(adFreeBtn);
      await tester.pump();
      expect(find.text('Pro ile zaten reklamsız'), findsOneWidget);

      await tester.tap(adFreeBtn);
      await tester.pump();
      expect(find.byKey(const ValueKey('meta-boost-pro-warning-dialog')), findsOneWidget);

      // Cancelling does not call activate.
      await tester.tap(find.text('Vazgeç'));
      await tester.pump();
      expect(gateway.activatedBoostIds, isEmpty);

      // Confirming activates Reklamsız Gün and updates ad suppression gate.
      await tester.tap(adFreeBtn);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('meta-boost-pro-confirm-btn')));
      await tester.pump();
      expect(gateway.activatedBoostIds, ['meta_ad_free_day']);
      expect(
        MetaBoostService.instance.shouldSuppressNonRewardedAds(
          isPro: false,
          now: now,
        ),
        isTrue,
      );
      expect(AdsConsentService.shouldSuppressNonRewardedAds(), isTrue);
    },
  );

  testWidgets(
    'showStoreCrateRevealDialog shows +1 Takviye badge and overflow Link Coin conversion badge',
    (tester) async {
      final grantedResult = StoreCrateOpenResult(
        opened: true,
        replayed: false,
        priceCoins: 500,
        coins: 1500,
        crateId: 'crate_derby',
        rewardItemId: 'frame_gs_tribun',
        rewardItemType: 'frame',
        rewardTitle: 'Tribün Çerçevesi',
        rewardRarity: 'rare',
        item: const EconomyInventoryItem(
          itemId: 'frame_gs_tribun',
          itemType: 'frame',
          sourceType: 'crate',
          sourceId: 'crate_derby',
        ),
        bonusMetaBoost: const BonusMetaBoostDrop(
          boostId: 'meta_double_coin',
          title: 'Çifte Link Coin',
          rarity: 'rare',
          granted: true,
          overflow: false,
          convertedCoins: 0,
          stock: 1,
          maxStock: 3,
        ),
      );

      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showStoreCrateRevealDialog(
                    context,
                    result: grantedResult,
                    avatarForFrame: 'starter_ball',
                    onEquip: (_) async {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('crate-reveal-bonus-boost-badge')),
        findsOneWidget,
      );
      expect(find.text('+1 Takviye · Çifte Link Coin'), findsOneWidget);

      await tester.tap(find.text('Tamam'));
      await tester.pump();

      final overflowResult = StoreCrateOpenResult(
        opened: true,
        replayed: false,
        priceCoins: 500,
        coins: 1560,
        crateId: 'crate_derby',
        rewardItemId: 'frame_gs_tribun',
        rewardItemType: 'frame',
        rewardTitle: 'Tribün Çerçevesi',
        rewardRarity: 'rare',
        item: grantedResult.item,
        bonusMetaBoost: const BonusMetaBoostDrop(
          boostId: 'meta_double_coin',
          title: 'Çifte Link Coin',
          rarity: 'rare',
          granted: true,
          overflow: true,
          convertedCoins: 60,
          stock: 3,
          maxStock: 3,
        ),
      );

      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showStoreCrateRevealDialog(
                    context,
                    result: overflowResult,
                    avatarForFrame: 'starter_ball',
                    onEquip: (_) async {},
                  ),
                  child: const Text('open2'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open2'));
      await tester.pump();
      expect(find.text("+60 Link Coin'e dönüştü"), findsOneWidget);
      expect(find.text('Çifte Link Coin stoğu dolu'), findsOneWidget);
    },
  );

  testWidgets(
    'ArenaLobbyPage shows Seri Kalkanı notification when shieldConsumed is true',
    (tester) async {
      final parsed = DailyStreak.fromMap(<String, dynamic>{
        'streak': 5,
        'best': 8,
        'playedToday': false,
        'shieldConsumed': true,
      });
      expect(parsed.shieldConsumed, isTrue);

      final resources = HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'alice', linked: true),
        readEnergy: () async => const <String, dynamic>{},
        watchWallet: () => const Stream.empty(),
        readStreak: () async => parsed,
      );

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: ArenaLobbyPage(
              resources: resources,
              loadResources: false,
            ),
          ),
        ),
      );
      await resources.start();
      await tester.pump();
      await tester.pump();

      expect(
        find.text('Seri Kalkanı devreye girdi, serin korundu!'),
        findsOneWidget,
      );
      resources.dispose();
    },
  );

  testWidgets(
    'MetaBoostsPage has zero layout overflow at 320px width and 2.0x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final now = DateTime.utc(2026, 11, 20, 12, 0);
      final gateway = _FakeMetaBoostGateway(initial: _sampleSnapshot(now: now));

      await tester.pumpWidget(
        _wrap(
          MetaBoostsPage(gateway: gateway, clock: () => now),
          size: const Size(320, 640),
          textScale: 2.0,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Takviyeler'), findsOneWidget);
    },
  );
}
