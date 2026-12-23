import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/store_models.dart';
import 'package:shared_xi/online/online_mode_catalog.dart';
import 'package:shared_xi/online/pvp_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/pvp_service.dart';
import 'package:shared_xi/services/store_gateway.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/cosmetic_frame.dart';
import 'package:shared_xi/widgets/matchday_victory_overlay.dart';
import 'package:shared_xi/widgets/matchday_victory_stage.dart';
import 'package:shared_xi/widgets/matchday_vs_card.dart';

class _OfflineImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(StateError('No network images in widget tests'));
}

class _Phase3FakeStoreGateway extends StoreGateway {
  _Phase3FakeStoreGateway({this.coins = 2500});

  int coins;
  final Map<String, EconomyInventoryItem> items = {};
  String selectedAvatar = 'starter_ball';
  String selectedKit = '';
  String selectedFrame = starterFrameId;
  String selectedVsCard = starterVsCardId;
  String selectedStage = starterStageId;
  String selectedVictory = starterVictoryId;
  List<String> selectedEmotes = List<String>.from(defaultEmoteLoadout);
  final List<String> equippedCalls = [];

  @override
  bool get connected => true;

  @override
  Future<void> view() async {}

  @override
  Future<void> started(StoreOffer o) async {}

  @override
  Future<void> completed(StoreOffer o) async {}

  StoreShowcaseSnapshot _serverShowcase() {
    final p = StoreShowcaseSnapshot.previewCatalog(items);
    return StoreShowcaseSnapshot(
      version: p.version,
      serverBacked: true,
      serverNowMs: 1700000000000,
      frames: p.frames,
      vsCards: p.vsCards,
      stages: p.stages,
      victories: p.victories,
      emotes: p.emotes,
      featuredBundle: p.featuredBundle,
      dailyDeals: p.dailyDeals,
      dailyResetsAtMs: p.dailyResetsAtMs,
      bundles: p.bundles,
      crates: p.crates,
    );
  }

  @override
  Future<StoreCatalogSnapshot> load() async => StoreCatalogSnapshot(
    catalogVersion: 12,
    wallet: EconomyWallet(coins: coins, lifetimeEarned: coins, lifetimeSpent: 0),
    offers: const [],
    inventory: Map<String, EconomyInventoryItem>.from(items),
    selectedAvatarId: selectedAvatar,
    selectedKitId: selectedKit,
    selectedFrameId: selectedFrame,
    selectedVsCardId: selectedVsCard,
    selectedStageId: selectedStage,
    selectedVictoryId: selectedVictory,
    selectedEmotes: List<String>.from(selectedEmotes),
    showcase: _serverShowcase(),
  );

  @override
  Future<EconomyPurchaseResult> purchase(StoreOffer offer) =>
      throw UnimplementedError();

  @override
  Future<EconomyPurchaseResult> purchaseCosmetic({
    required String itemId,
    required int expectedPriceCoins,
  }) async {
    coins -= expectedPriceCoins;
    final type = itemId.startsWith('vs_')
        ? 'vs_card'
        : itemId.startsWith('stage_')
        ? 'stage'
        : itemId.startsWith('victory_')
        ? 'victory'
        : itemId.startsWith('kit_')
        ? 'kit'
        : itemId.startsWith('frame_')
        ? 'frame'
        : itemId.startsWith('emote_')
        ? 'emote'
        : 'avatar';
    final item = EconomyInventoryItem(
      itemId: itemId,
      itemType: type,
      sourceType: 'purchase',
      sourceId: 'cosmetic_$itemId',
    );
    items[itemId] = item;
    return EconomyPurchaseResult(
      purchased: true,
      alreadyOwned: false,
      priceCoins: expectedPriceCoins,
      coins: coins,
      item: item,
    );
  }

  @override
  Future<void> equip(String itemId) async {
    equippedCalls.add(itemId);
    if (itemId == 'frame_none' || itemId.startsWith('frame_')) {
      selectedFrame = itemId == 'frame_none' ? starterFrameId : itemId;
    } else if (itemId == 'vs_none' || itemId.startsWith('vs_')) {
      selectedVsCard = itemId == 'vs_none' ? starterVsCardId : itemId;
    } else if (itemId == 'stage_none' || itemId.startsWith('stage_')) {
      selectedStage = itemId == 'stage_none' ? starterStageId : itemId;
    } else if (itemId == 'victory_none' || itemId.startsWith('victory_')) {
      selectedVictory = itemId == 'victory_none' ? starterVictoryId : itemId;
    } else if (itemId == 'kit_none' || itemId.startsWith('kit_')) {
      selectedKit = itemId == 'kit_none' ? '' : itemId;
    } else if (itemId.startsWith('emote_')) {
      if (!selectedEmotes.contains(itemId)) {
        if (selectedEmotes.length < maxEmoteLoadout) {
          selectedEmotes = [...selectedEmotes, itemId];
        } else {
          selectedEmotes = [
            ...selectedEmotes.sublist(0, maxEmoteLoadout - 1),
            itemId,
          ];
        }
      }
    } else {
      selectedAvatar = itemId;
    }
  }

  @override
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    selectedEmotes = List<String>.from(emoteLoadout.take(maxEmoteLoadout));
    return selectedEmotes;
  }
}

class _Phase3PvpService extends PvpService {
  _Phase3PvpService({required this.withCosmetics});

  final bool withCosmetics;

  Map<String, dynamic> _player(int i) => {
    'id': '${200000 + i}',
    'name': ['Lionel Messi', 'Kevin De Bruyne', 'Cristiano Ronaldo'][i % 3],
    'country': 'Argentina',
    'position': 'MID',
    'rating': 84,
    'cost': 10,
  };

  Map<String, dynamic> _criterion(int i) => {
    'id': 'club:$i',
    'label': ['Galatasaray', 'Fenerbahçe', 'Beşiktaş'][i % 3],
  };

  Map<String, dynamic> roomSnapshot() => {
    'id': withCosmetics ? 'FA030001' : '1E6AC001',
    'mode': 'grid_classic',
    'playKind': 'friend',
    'myUid': 'alice',
    'revision': 9,
    'host': 'alice',
    'guest': 'bob',
    'names': {'alice': 'KaptanAlice', 'bob': 'RakipBob'},
    if (withCosmetics)
      'cosmetics': {
        'alice': {
          'avatarId': 'champion_cup',
          'frameId': 'frame_gs_tribun',
          'vsCardId': 'vs_gs_tribun',
          'kitId': 'kit_galatasaray',
          'stageId': 'stage_gs_tribun',
          'victoryId': 'victory_gs_tribun',
        },
        'bob': {
          'avatarId': 'speedster_bolt',
          'frameId': 'frame_fb_tribun',
          'vsCardId': 'vs_fb_tribun',
          'kitId': 'kit_fenerbahce',
          'stageId': 'stage_fb_tribun',
          'victoryId': 'victory_fb_tribun',
        },
      },
    'status': 'finished',
    'result': 'win',
    'ready': {'alice': true, 'bob': true},
    'choices': {'left': 'club:0', 'right': 'club:1'},
    'scores': {'alice': 5, 'bob': 4},
    'owners': {},
    'used': {},
    'gridRules': 2,
    'gridWrong': {'alice': 0, 'bob': 2},
    'wrongMoves': {'alice': 0, 'bob': 2},
    'serverNow': 100000,
    'startsAt': 5000,
    'endsAt': 95000,
    'turnDeadline': 95000,
    'turnUid': 'alice',
    'rows': List.generate(3, _criterion),
    'cols': List.generate(3, _criterion),
    'criteria': List.generate(2, _criterion),
    'players': List.generate(9, _player),
    'ruleVersion': 'PVP_RULES_V1',
    'dataRevision': 'pvp-phase3-test',
  };

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'pvp-phase3-test',
    'linked': true,
    'availability': {'friendEnabled': true, 'rankedEnabled': true},
    'clubs': List.generate(3, _criterion),
    'countries': [
      {'id': 'country:turkey', 'label': 'Türkiye'},
    ],
  };

  @override
  Future<Map<String, dynamic>> enter(
    String mode,
    String kind,
    String action, {
    String? code,
    bool series = false,
    String profile = 'standard',
  }) async => {'room': roomSnapshot()};

  @override
  Future<Map<String, dynamic>> act(
    Map<String, dynamic> room,
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async => {'room': roomSnapshot()};

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String query, {
    String? roomId,
  }) async => [_player(0), _player(1)];
}

Future<void> _pumpFramed(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool disableAnimations = false,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: OrtakSahaTheme.light,
      darkTheme: OrtakSahaTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
        ),
        child: inner!,
      ),
      home: child,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
  }
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CachedNetworkImageProvider.defaultCacheManager = _OfflineImageCache();

  setUpAll(() async {
    for (final (family, path) in const [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Faz 3 Cosmetics WebP Artwork, Victory Stages & Celebrations', () {
    test('all 31 cosmetic WebP assets load from asset bundle and resolve on defs', () async {
      final expectedPaths = <String>[
        for (final id in [
          'frame_gs_tribun',
          'frame_fb_tribun',
          'frame_bjk_tribun',
          'frame_ts_tribun',
          'frame_ay_yildiz',
          'frame_champion_gold',
          'frame_emerald_night',
          'frame_glacial',
        ])
          'assets/cosmetics/frames/$id.webp',
        for (final id in [
          'vs_gs_tribun',
          'vs_fb_tribun',
          'vs_bjk_tribun',
          'vs_ts_tribun',
          'vs_ay_yildiz',
          'vs_champion_gold',
          'vs_emerald_night',
          'vs_glacial',
        ])
          'assets/cosmetics/vs_cards/$id.webp',
        for (final id in [
          'stage_gs_tribun',
          'stage_fb_tribun',
          'stage_bjk_tribun',
          'stage_ts_tribun',
          'stage_ay_yildiz',
          'stage_champion_gold',
          'stage_emerald_night',
          'stage_glacial',
        ])
          'assets/cosmetics/stages/$id.webp',
        for (final id in [
          'victory_gs_tribun',
          'victory_fb_tribun',
          'victory_bjk_tribun',
          'victory_ts_tribun',
          'victory_ay_yildiz',
          'victory_champion_gold',
          'victory_emerald_night',
        ])
          'assets/cosmetics/victories/$id.webp',
      ];
      expect(expectedPaths.length, 31);
      for (final path in expectedPaths) {
        final data = await rootBundle.load(path);
        expect(data.lengthInBytes, greaterThan(500), reason: path);
      }
      expect(allCosmeticStages.length, 10);
      expect(allCosmeticVictories.length, 8);
      expect(
        cosmeticFrameById('frame_gs_tribun')?.assetPath,
        'assets/cosmetics/frames/frame_gs_tribun.webp',
      );
      expect(
        cosmeticVsCardById('vs_bjk_tribun')?.assetPath,
        'assets/cosmetics/vs_cards/vs_bjk_tribun.webp',
      );
      expect(cosmeticStageById(starterStageId)?.assetPath, isNull);
      expect(cosmeticVictoryById(starterVictoryId)?.assetPath, isNull);
    });

    for (final (label, dark, size, scale, reduceMotion) in const [
      ('dark 390px', true, Size(390, 844), 1.0, false),
      ('light 390px', false, Size(390, 844), 1.0, false),
      ('dark 320x640 1.8x', true, Size(320, 640), 1.8, false),
      ('reduce motion', true, Size(390, 844), 1.0, true),
    ]) {
      testWidgets(
        'Stage card, victory celebration & WebP identity settle without overflow ($label)',
        (tester) async {
          await _pumpFramed(
            tester,
            Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: const [
                  MatchIdentityCard(
                    displayName: 'KaptanBurak',
                    subtitle: 'Altın II · 1.480 ELO',
                    avatarId: 'champion_cup',
                    frameId: 'frame_gs_tribun',
                    vsCardId: 'vs_gs_tribun',
                    kitId: 'kit_galatasaray',
                  ),
                  SizedBox(height: 12),
                  MatchdayVictoryStageCard(
                    stageId: 'stage_gs_tribun',
                    winnerName: 'KaptanBurak',
                    avatarId: 'champion_cup',
                    frameId: 'frame_gs_tribun',
                    kitId: 'kit_galatasaray',
                    scoreText: '5 – 3',
                  ),
                  SizedBox(height: 12),
                  SizedBox(
                    height: 310,
                    child: MatchdayVictoryScene(
                      victoryId: 'victory_champion_gold',
                      winnerName: 'KaptanBurak',
                      avatarId: 'champion_cup',
                      frameId: 'frame_champion_gold',
                      viewerWon: true,
                      scoreLine: '5 – 3',
                    ),
                  ),
                ],
              ),
            ),
            dark: dark,
            size: size,
            textScale: scale,
            disableAnimations: reduceMotion,
          );

          expect(find.byType(MatchIdentityCard), findsOneWidget);
          expect(find.byType(MatchdayVictoryStageCard), findsOneWidget);
          expect(find.byType(MatchdayVictoryScene), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'Store Dolabım shows 6 categories, Sahne & Kutlama previews (win/rival/fullscreen), buy and equip',
      (tester) async {
        final fake = _Phase3FakeStoreGateway(coins: 2500);
        await _pumpFramed(tester, StorePage(gateway: fake));

        await _tapVisible(tester, find.byKey(const ValueKey('store-mode-dolabim')));

        for (final key in [
          'dolabim-cat-frame',
          'dolabim-cat-vs_card',
          'dolabim-cat-stage',
          'dolabim-cat-victory',
          'dolabim-cat-avatar',
          'dolabim-cat-kit',
        ]) {
          expect(find.byKey(ValueKey(key)), findsOneWidget);
        }

        // Switch to Sahne, inspect & buy stage_gs_tribun, then equip it.
        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-stage')));
        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-stage_gs_tribun')));
        expect(find.byType(MatchdayVictoryStageCard), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('sheet-buy-item-btn')));
        expect(fake.items.containsKey('stage_gs_tribun'), isTrue);

        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-stage_gs_tribun')));
        expect(fake.selectedStage, 'stage_gs_tribun');

        // Switch to Kutlama, verify win/rival toggle + fullscreen preview, then buy & equip.
        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-victory')));
        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-victory_gs_tribun')));

        expect(find.text('ZAFER SENİN!'), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('victory-preview-rival')));
        expect(find.text('Kaan KAZANDI'), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('victory-preview-win')));
        expect(find.text('ZAFER SENİN!'), findsOneWidget);

        await _tapVisible(tester, find.byKey(const ValueKey('victory-preview-fullscreen')));
        expect(find.byKey(const ValueKey('victory-fullscreen-scene')), findsOneWidget);
        await _tapVisible(tester, find.byKey(const ValueKey('victory-overlay-dismiss-btn')));
        expect(find.byKey(const ValueKey('victory-fullscreen-scene')), findsNothing);

        await _tapVisible(tester, find.byKey(const ValueKey('sheet-buy-item-btn')));
        expect(fake.items.containsKey('victory_gs_tribun'), isTrue);

        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-item-victory_gs_tribun')));
        expect(fake.selectedVictory, 'victory_gs_tribun');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PvpPage renders winner stage + dismissible one-time overlay when room has cosmetics, none on legacy room',
      (tester) async {
        // 1) Room with Faz 3 stage & victory cosmetics
        await _pumpFramed(
          tester,
          PvpPage(
            key: const ValueKey('pvp-phase3-finished'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: 'FA030001',
            service: _Phase3PvpService(withCosmetics: true),
          ),
        );

        expect(find.byKey(const ValueKey('pvp-victory-stage')), findsOneWidget);
        expect(find.byKey(const ValueKey('pvp-victory-overlay')), findsOneWidget);

        await _tapVisible(tester, find.byKey(const ValueKey('victory-overlay-dismiss-btn')));
        expect(find.byKey(const ValueKey('pvp-victory-overlay')), findsNothing);
        expect(find.byKey(const ValueKey('pvp-victory-stage')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // 2) Legacy room without cosmetics keeps clean HubResultCard only
        await _pumpFramed(
          tester,
          PvpPage(
            key: const ValueKey('pvp-legacy-finished'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: '1E6AC001',
            service: _Phase3PvpService(withCosmetics: false),
          ),
        );

        expect(find.byKey(const ValueKey('pvp-victory-stage')), findsNothing);
        expect(find.byKey(const ValueKey('pvp-victory-overlay')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
