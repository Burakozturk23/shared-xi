import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/match_crate_models.dart';
import 'package:shared_xi/models/meta_boost_models.dart';
import 'package:shared_xi/models/rewarded_ad_models.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/services/match_crate_service.dart';
import 'package:shared_xi/services/meta_boost_service.dart';
import 'package:shared_xi/services/rewarded_ads_gateway.dart';
import 'package:shared_xi/services/rewarded_ads_player.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/match_crate_shelf.dart';
import 'package:shared_xi/widgets/match_crate_sheet.dart';

class _FakeMatchCrateGateway extends MatchCrateGateway {
  _FakeMatchCrateGateway(this.snapshot);

  MatchCratesSnapshot snapshot;
  final List<String> calls = <String>[];

  @override
  bool get connected => true;

  @override
  Future<MatchCratesSnapshot> fetch() async {
    calls.add('fetch');
    return snapshot;
  }

  @override
  Future<MatchCratesSnapshot> startUnlock(int slotIndex) async {
    calls.add('startUnlock:$slotIndex');
    final s = snapshot.slots[slotIndex];
    final nextSlots = List<MatchCrateSlot>.from(snapshot.slots);
    nextSlots[slotIndex] = MatchCrateSlot(
      slotIndex: slotIndex,
      status: MatchCrateStatus.unlocking,
      instanceId: s.instanceId,
      crateId: s.crateId,
      title: s.title,
      shortTitle: s.shortTitle,
      subtitle: s.subtitle,
      rarity: s.rarity,
      durationMs: s.durationMs,
      unlockStartedAt: snapshot.serverNowMs,
      unlockEndsAt: snapshot.serverNowMs + s.durationMs,
      adSpeedupsUsed: s.adSpeedupsUsed,
      maxAdSpeedups: s.maxAdSpeedups,
      nextUpgradeId: s.nextUpgradeId,
      nextUpgradeTitle: s.nextUpgradeTitle,
    );
    snapshot = MatchCratesSnapshot(
      serverNowMs: snapshot.serverNowMs,
      fetchedAt: snapshot.fetchedAt,
      walletCoins: snapshot.walletCoins,
      slots: nextSlots,
      catalog: snapshot.catalog,
      speedupBoostStock: snapshot.speedupBoostStock,
      upgradeBoostStock: snapshot.upgradeBoostStock,
    );
    return snapshot;
  }

  @override
  Future<MatchCrateOpenResponse> open({
    required int slotIndex,
    required String requestId,
  }) async {
    calls.add('open:$slotIndex');
    final s = snapshot.slots[slotIndex];
    final nextSlots = List<MatchCrateSlot>.from(snapshot.slots);
    nextSlots[slotIndex] = MatchCrateSlot.empty(slotIndex);
    snapshot = MatchCratesSnapshot(
      serverNowMs: snapshot.serverNowMs,
      fetchedAt: snapshot.fetchedAt,
      walletCoins: snapshot.walletCoins + 55,
      slots: nextSlots,
      catalog: snapshot.catalog,
      speedupBoostStock: snapshot.speedupBoostStock,
      upgradeBoostStock: snapshot.upgradeBoostStock,
    );
    return MatchCrateOpenResponse(
      opened: true,
      replayed: false,
      crateId: s.crateId ?? 'match_stadium',
      reward: MatchCrateReward(
        crateId: s.crateId ?? 'match_stadium',
        crateTitle: s.title,
        crateRarity: s.rarity,
        coins: 55,
        totalCoinsAwarded: 55,
        metaBoost: const BonusMetaBoostDrop(
          boostId: 'meta_double_coin',
          title: 'Çifte Link Coin',
          rarity: 'rare',
          granted: true,
          overflow: false,
          convertedCoins: 0,
          stock: 1,
          maxStock: 3,
        ),
        cosmetic: const MatchCrateCosmeticDrop(
          itemId: 'frame_floodlight',
          itemType: 'frame',
          title: 'Projektör Halkası',
          rarity: 'rare',
          isNew: true,
          fallbackCoins: 0,
        ),
      ),
      snapshot: snapshot,
    );
  }

  @override
  Future<MatchCrateOpenResponse> instantOpen({
    required int slotIndex,
    required int expectedPriceCoins,
    required String requestId,
  }) async {
    calls.add('instantOpen:$slotIndex:$expectedPriceCoins');
    final s = snapshot.slots[slotIndex];
    final nextSlots = List<MatchCrateSlot>.from(snapshot.slots);
    nextSlots[slotIndex] = MatchCrateSlot.empty(slotIndex);
    snapshot = MatchCratesSnapshot(
      serverNowMs: snapshot.serverNowMs,
      fetchedAt: snapshot.fetchedAt,
      walletCoins: snapshot.walletCoins - expectedPriceCoins + 60,
      slots: nextSlots,
      catalog: snapshot.catalog,
      speedupBoostStock: snapshot.speedupBoostStock,
      upgradeBoostStock: snapshot.upgradeBoostStock,
    );
    return MatchCrateOpenResponse(
      opened: true,
      replayed: false,
      crateId: s.crateId ?? 'match_tactics',
      priceCoins: expectedPriceCoins,
      reward: MatchCrateReward(
        crateId: s.crateId ?? 'match_tactics',
        crateTitle: s.title,
        crateRarity: s.rarity,
        coins: 60,
        totalCoinsAwarded: 120,
        metaBoost: const BonusMetaBoostDrop(
          boostId: 'meta_double_coin',
          title: 'Çifte Link Coin',
          rarity: 'rare',
          granted: true,
          overflow: true,
          convertedCoins: 60,
          stock: 3,
          maxStock: 3,
        ),
      ),
      snapshot: snapshot,
    );
  }

  @override
  Future<MatchCrateAdSpeedupResponse> speedupWithAd({
    required String ticketId,
    required int slotIndex,
  }) async {
    calls.add('speedupWithAd:$slotIndex:$ticketId');
    final s = snapshot.slots[slotIndex];
    final nextSlots = List<MatchCrateSlot>.from(snapshot.slots);
    nextSlots[slotIndex] = MatchCrateSlot(
      slotIndex: slotIndex,
      status: MatchCrateStatus.unlocking,
      instanceId: s.instanceId,
      crateId: s.crateId,
      title: s.title,
      shortTitle: s.shortTitle,
      subtitle: s.subtitle,
      rarity: s.rarity,
      durationMs: s.durationMs,
      unlockStartedAt: s.unlockStartedAt,
      unlockEndsAt: s.unlockEndsAt - 3600000,
      adSpeedupsUsed: s.adSpeedupsUsed + 1,
      maxAdSpeedups: s.maxAdSpeedups,
      nextUpgradeId: s.nextUpgradeId,
      nextUpgradeTitle: s.nextUpgradeTitle,
    );
    snapshot = MatchCratesSnapshot(
      serverNowMs: snapshot.serverNowMs,
      fetchedAt: snapshot.fetchedAt,
      walletCoins: snapshot.walletCoins,
      slots: nextSlots,
      catalog: snapshot.catalog,
      speedupBoostStock: snapshot.speedupBoostStock,
      upgradeBoostStock: snapshot.upgradeBoostStock,
    );
    return MatchCrateAdSpeedupResponse(
      slotIndex: slotIndex,
      reducedMs: 3600000,
      replayed: false,
      snapshot: snapshot,
    );
  }
}

class _FakeAdsGateway implements RewardedAdsGateway {
  @override
  Future<void> cancel(String ticketId) async {}

  @override
  Future<RewardedAdTicket> prepare(String placement, String requestId) async =>
      RewardedAdTicket(
    id: 'a' * 48,
    userId: 'alice',
    unitId: 'ca-app-pub-1234567890123456/1234567890',
    amount: 0,
    status: 'pending',
  );

  @override
  Future<RewardedAdStatus> status({String? ticketId}) async => RewardedAdStatus(
    pro: false,
    enabled: true,
    testingOnly: false,
    amount: 0,
    dailyLimit: 8,
    remaining: 7,
    pendingCoins: 0,
    ticket: RewardedAdTicket(
      id: ticketId ?? ('a' * 48),
      userId: 'alice',
      unitId: 'ca-app-pub-1234567890123456/1234567890',
      amount: 0,
      status: 'verified',
    ),
  );
}

class _FakeLoadedAd implements LoadedRewardedAd {
  @override
  Future<void> dispose() async {}

  @override
  Future<bool> show(
    RewardedAdTicket? ticket, {
    required void Function() onStarted,
  }) async {
    onStarted();
    return true;
  }
}

class _FakeAdsPlayer implements RewardedAdsPlayer {
  @override
  bool get supported => true;

  @override
  Future<bool> get testMode async => false;

  @override
  Future<LoadedRewardedAd> load() async => _FakeLoadedAd();
}

MatchCratesSnapshot _sampleSnapshot(DateTime now) {
  final nowMs = now.millisecondsSinceEpoch;
  return MatchCratesSnapshot(
    serverNowMs: nowMs,
    fetchedAt: now,
    walletCoins: 300,
    speedupBoostStock: 2,
    upgradeBoostStock: 1,
    catalog: defaultMatchCrateCatalog,
    slots: <MatchCrateSlot>[
      MatchCrateSlot(
        slotIndex: 0,
        status: MatchCrateStatus.ready,
        instanceId: 'mc_0',
        crateId: 'match_stadium',
        title: 'Stadyum Kasası',
        shortTitle: 'Stadyum',
        subtitle: '2 saat · Sıradan/Nadir Takviye + kozmetik şansı',
        rarity: 'rare',
        durationMs: 7200000,
        unlockStartedAt: nowMs - 7200000,
        unlockEndsAt: nowMs - 1000,
        nextUpgradeId: 'match_derby',
        nextUpgradeTitle: 'Derbi Kasası',
      ),
      MatchCrateSlot(
        slotIndex: 1,
        status: MatchCrateStatus.unlocking,
        instanceId: 'mc_1',
        crateId: 'match_derby',
        title: 'Derbi Kasası',
        shortTitle: 'Derbi',
        subtitle: '4 saat · Nadir/Destansı Takviye + orta kozmetik şansı',
        rarity: 'epic',
        durationMs: 14400000,
        unlockStartedAt: nowMs - 1800000,
        unlockEndsAt: nowMs + 12600000,
        adSpeedupsUsed: 0,
        maxAdSpeedups: 2,
        nextUpgradeId: 'match_champions',
        nextUpgradeTitle: 'Şampiyonlar Kasası',
      ),
      MatchCrateSlot(
        slotIndex: 2,
        status: MatchCrateStatus.locked,
        instanceId: 'mc_2',
        crateId: 'match_tactics',
        title: 'Taktik Kasası',
        shortTitle: 'Taktik',
        specialTag: 'ÖZEL · TAKVİYE',
        subtitle: '3 saat · Garantili Meta Takviye + maç içi destek paketi',
        rarity: 'rare',
        durationMs: 10800000,
        nextUpgradeId: 'match_derby',
        nextUpgradeTitle: 'Derbi Kasası',
      ),
      MatchCrateSlot.empty(3),
    ],
  );
}

HomeResourcesController _emptyResources() => HomeResourcesController(
  prepare: () async {},
  accounts: () => const Stream<ResourceAccount>.empty(),
  currentAccount: () => (uid: 'alice', linked: true),
  readEnergy: () async => const <String, dynamic>{},
  watchWallet: () => const Stream.empty(),
);

void main() {
  tearDown(() {
    MatchCrateService.instance.clear();
    MetaBoostService.instance.clear();
  });

  testWidgets(
    'MatchCrateShelf renders all 4 slot states (ready, unlocking, locked, empty) and opens free ready crate reveal',
    (tester) async {
      final now = DateTime.utc(2026, 12, 16, 10, 0);
      final snap = _sampleSnapshot(now);
      final fake = _FakeMatchCrateGateway(snap);

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Padding(
                padding: const EdgeInsets.all(16),
                child: MatchCrateShelf(
                  snapshot: snap,
                  clock: () => now,
                  onSlotTap: (slot) {
                    showMatchCrateDetailSheet(
                      ctx,
                      initialSnapshot: snap,
                      slotIndex: slot.slotIndex,
                      gateway: fake,
                      adsGateway: _FakeAdsGateway(),
                      adsPlayer: _FakeAdsPlayer(),
                      clock: () => now,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('match-crate-shelf')), findsOneWidget);
      expect(find.text('3/4'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-ready-0')), findsOneWidget);
      expect(find.text('AÇ!'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-timer-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-ad-badge-1')), findsOneWidget);
      expect(find.text('-60dk'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-ad-badge-0')), findsNothing);
      expect(find.byKey(const ValueKey('match-crate-ad-badge-2')), findsNothing);
      expect(find.text('3s'), findsOneWidget);
      expect(find.text('Maç kazan'), findsOneWidget);

      // Tap ready slot 0 -> detail sheet -> tap "Kasayı Aç" -> reveal dialog!
      await tester.tap(find.byKey(const ValueKey('match-crate-slot-0')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('match-crate-detail-sheet')), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-sheet-visual')), findsOneWidget);
      expect(
        tester.widgetList<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('match-crate-sheet-visual')),
            matching: find.byType(Image),
          ),
        ).any((img) {
          final p = img.image;
          return p is ResizeImage &&
              p.width == 256 &&
              p.imageProvider is AssetImage &&
              (p.imageProvider as AssetImage).assetName ==
                  'assets/arena_je/crate_match_stadium.webp';
        }),
        isTrue,
      );
      expect(find.text('Stadyum Kasası'), findsOneWidget);
      expect(find.byKey(const ValueKey('crate-sheet-open-free-btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('crate-sheet-open-free-btn')));
      await tester.pumpAndSettle();

      expect(fake.calls, contains('open:0'));
      expect(find.byKey(const ValueKey('match-crate-reveal-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-reveal-visual')), findsOneWidget);
      expect(
        tester.widgetList<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('match-crate-reveal-visual')),
            matching: find.byType(Image),
          ),
        ).any((img) {
          final p = img.image;
          return p is ResizeImage &&
              p.width == 256 &&
              p.imageProvider is AssetImage &&
              (p.imageProvider as AssetImage).assetName ==
                  'assets/arena_je/crate_match_stadium.webp';
        }),
        isTrue,
      );
      expect(find.text('+55 Link Coin'), findsOneWidget);
      expect(find.text('+1 Takviye · Çifte Link Coin'), findsOneWidget);
      expect(find.text('YENİ!'), findsOneWidget);
      expect(find.text('Projektör Halkası'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MatchCrate detail sheet supports AdMob SSV 1h speedup and dynamic Link Coin instant-open',
    (tester) async {
      final now = DateTime.utc(2026, 12, 16, 10, 0);
      final snap = _sampleSnapshot(now);
      final fake = _FakeMatchCrateGateway(snap);

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  onPressed: () {
                    showMatchCrateDetailSheet(
                      ctx,
                      initialSnapshot: snap,
                      slotIndex: 1,
                      gateway: fake,
                      adsGateway: _FakeAdsGateway(),
                      adsPlayer: _FakeAdsPlayer(),
                      clock: () => now,
                    );
                  },
                  child: const Text('Open Slot 1'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Slot 1'));
      await tester.pumpAndSettle();

      // Verify quick Meta Boost V2 shortcuts appear inside detail sheet.
      expect(find.byKey(const ValueKey('crate-sheet-boost-speedup-btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('crate-sheet-boost-upgrade-btn')), findsOneWidget);

      // Watch rewarded ad to shorten 1 hour.
      await tester.tap(find.byKey(const ValueKey('crate-sheet-ad-speedup-btn')));
      await tester.pumpAndSettle();
      expect(fake.calls.any((c) => c.startsWith('speedupWithAd:1:')), isTrue);
      expect(find.text('Kasa süresi 1 saat kısaltıldı!'), findsOneWidget);

      // Instant open with dynamic Link Coin.
      await tester.ensureVisible(
        find.byKey(const ValueKey('crate-sheet-instant-open-btn')),
      );
      await tester.tap(find.byKey(const ValueKey('crate-sheet-instant-open-btn')));
      await tester.pumpAndSettle();
      expect(fake.calls.any((c) => c.startsWith('instantOpen:1:')), isTrue);
      expect(find.byKey(const ValueKey('match-crate-reveal-dialog')), findsOneWidget);
      expect(find.text("+60 Link Coin'e dönüştü"), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ArenaLobbyPage displays ActiveMetaBoostStrip and 4-slot MatchCrateShelf with zero overflow at 320px/2.0x',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.utc(2026, 12, 16, 10, 0);
      final nowMs = now.millisecondsSinceEpoch;
      final res = _emptyResources();
      addTearDown(res.dispose);

      MetaBoostService.instance.applySnapshot(
        MetaBoostsSnapshot(
          serverNowMs: nowMs,
          fetchedAt: now,
          proActive: false,
          walletCoins: 200,
          extraSpins: 0,
          catalog: defaultMetaBoostCatalog,
          inventory: const {'meta_double_coin': 1},
          active: {
            'meta_double_coin': ActiveMetaBoost(
              boostId: 'meta_double_coin',
              activatedAtMs: nowMs - 3600000,
              expiresAtMs: nowMs + 18 * 3600000,
            ),
          },
          multipliers: const MetaBoostMultipliers(
            coinMultiplier: 2,
            wheelMultiplier: 1,
            seasonXpMultiplier: 1,
            adFreeActive: false,
          ),
        ),
      );

      final fake = _FakeMatchCrateGateway(_sampleSnapshot(now));

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 720),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: ArenaLobbyPage(
                resources: res,
                loadResources: false,
                matchCrateGateway: fake,
                now: () => now,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        find.byKey(const ValueKey('arena-meta-boosts-card')),
        findsOneWidget,
      );
      expect(find.textContaining('2x Coin'), findsOneWidget);
      final shelfFinder = find.byKey(const ValueKey('match-crate-shelf'));
      await tester.scrollUntilVisible(
        shelfFinder,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(shelfFinder, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'MatchCrateShelf maps all 5 crate WebP assets (cacheWidth 256), shows ready halo, and clears -60dk across sizes/themes',
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.utc(2026, 12, 21, 12, 0);
      final nowMs = now.millisecondsSinceEpoch;

      MatchCrateSlot slotFor(int index, String id, MatchCrateStatus status) =>
          MatchCrateSlot(
            slotIndex: index,
            status: status,
            instanceId: 'inst_$id',
            crateId: id,
            title: id,
            shortTitle: id.replaceFirst('match_', ''),
            subtitle: '',
            rarity: id == 'match_champions'
                ? 'legendary'
                : id == 'match_derby'
                ? 'epic'
                : id == 'match_training'
                ? 'standard'
                : 'rare',
            durationMs: 2 * 3600000,
            unlockStartedAt:
                status == MatchCrateStatus.unlocking ? nowMs - 600000 : 0,
            unlockEndsAt: status == MatchCrateStatus.unlocking
                ? nowMs + 6000000
                : status == MatchCrateStatus.ready
                ? nowMs - 1000
                : 0,
            adSpeedupsUsed: 0,
            maxAdSpeedups: 2,
          );

      final expectedIds = const [
        'match_training',
        'match_stadium',
        'match_tactics',
        'match_derby',
        'match_champions',
      ];

      bool hasResizedCrateAsset(String crateId) {
        final target = 'assets/arena_je/crate_$crateId.webp';
        for (final img in tester.widgetList<Image>(find.byType(Image))) {
          final provider = img.image;
          if (provider is ResizeImage && provider.width == 256) {
            final inner = provider.imageProvider;
            if (inner is AssetImage && inner.assetName == target) {
              return true;
            }
          }
        }
        return false;
      }

      // First batch: first 4 crate IDs including ready & unlocking slots.
      final snapA = MatchCratesSnapshot(
        serverNowMs: nowMs,
        fetchedAt: now,
        walletCoins: 300,
        slots: [
          slotFor(0, expectedIds[0], MatchCrateStatus.ready),
          slotFor(1, expectedIds[1], MatchCrateStatus.unlocking),
          slotFor(2, expectedIds[2], MatchCrateStatus.locked),
          slotFor(3, expectedIds[3], MatchCrateStatus.locked),
        ],
        catalog: const [],
        speedupBoostStock: 0,
        upgradeBoostStock: 0,
      );

      for (final dark in const [true, false]) {
        for (final (size, scale) in const [
          (Size(320, 640), 1.0),
          (Size(360, 640), 2.0),
          (Size(700, 400), 2.0),
          (Size(416, 896), 1.0),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: MatchCrateShelf(
                    snapshot: snapA,
                    clock: () => now,
                    onSlotTap: (_) {},
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          for (var i = 0; i < 4; i++) {
            expect(hasResizedCrateAsset(expectedIds[i]), isTrue);
          }
          expect(
            find.byKey(const ValueKey('match-crate-ready-glow-0')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('match-crate-ad-badge-1')),
            findsOneWidget,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'dark=$dark size=$size scale=$scale',
          );
        }
      }

      // Second batch: verify 5th crate ID (match_champions).
      final snapB = MatchCratesSnapshot(
        serverNowMs: nowMs,
        fetchedAt: now,
        walletCoins: 300,
        slots: [
          slotFor(0, expectedIds[4], MatchCrateStatus.ready),
          MatchCrateSlot.empty(1),
          MatchCrateSlot.empty(2),
          MatchCrateSlot.empty(3),
        ],
        catalog: const [],
        speedupBoostStock: 0,
        upgradeBoostStock: 0,
      );
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: MatchCrateShelf(
              snapshot: snapB,
              clock: () => now,
              onSlotTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(hasResizedCrateAsset('match_champions'), isTrue);
      expect(
        find.byKey(const ValueKey('match-crate-ready-glow-0')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'showMatchCrateRevealDialog renders 3D WebP crate visual cleanly with disableAnimations',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: FilledButton(
                    onPressed: () => showMatchCrateRevealDialog(
                      ctx,
                      reward: const MatchCrateReward(
                        crateId: 'match_champions',
                        crateTitle: 'Şampiyonlar Kasası',
                        crateRarity: 'legendary',
                        coins: 180,
                        totalCoinsAwarded: 180,
                      ),
                    ),
                    child: const Text('Aç'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Aç'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('match-crate-reveal-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('match-crate-reveal-visual')), findsOneWidget);
      expect(
        tester.widgetList<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('match-crate-reveal-visual')),
            matching: find.byType(Image),
          ),
        ).any((img) {
          final p = img.image;
          return p is ResizeImage &&
              p.width == 256 &&
              p.imageProvider is AssetImage &&
              (p.imageProvider as AssetImage).assetName ==
                  'assets/arena_je/crate_match_champions.webp';
        }),
        isTrue,
      );
      expect(find.byKey(const ValueKey('match-crate-reveal-ok-btn')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('match-crate-reveal-ok-btn')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'locked crate shows Önce Hazır Kasayı Aç when another slot is ready',
    (tester) async {
      final now = DateTime.utc(2026, 12, 16, 10, 0);
      final snap = _sampleSnapshot(now);
      final fake = _FakeMatchCrateGateway(snap);
      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: FilledButton(
                  onPressed: () => showMatchCrateDetailSheet(
                    ctx,
                    initialSnapshot: snap,
                    slotIndex: 2,
                    gateway: fake,
                    adsGateway: _FakeAdsGateway(),
                    adsPlayer: _FakeAdsPlayer(),
                    clock: () => now,
                  ),
                  child: const Text('open-locked'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open-locked'));
      await tester.pumpAndSettle();
      final btn = find.byKey(const ValueKey('crate-sheet-start-unlock-btn'));
      expect(btn, findsOneWidget);
      expect(tester.widget<FilledButton>(btn).onPressed, isNull);
      expect(find.text('Önce Hazır Kasayı Aç'), findsOneWidget);
    },
  );
}
