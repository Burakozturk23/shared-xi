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
import 'package:shared_xi/widgets/matchday_emote.dart';

class _OfflineImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(StateError('No network images in widget tests'));
}

class _Phase4FakeStoreGateway extends StoreGateway {
  _Phase4FakeStoreGateway({this.coins = 2500});

  int coins;
  final Map<String, EconomyInventoryItem> items = {};
  String selectedAvatar = 'starter_ball';
  String selectedKit = '';
  String selectedFrame = starterFrameId;
  String selectedVsCard = starterVsCardId;
  String selectedStage = starterStageId;
  String selectedVictory = starterVictoryId;
  List<String> selectedEmotes = List<String>.from(defaultEmoteLoadout);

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
    final item = EconomyInventoryItem(
      itemId: itemId,
      itemType: itemId.startsWith('emote_') ? 'emote' : 'frame',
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
    if (itemId.startsWith('emote_')) {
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
    }
  }

  @override
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    selectedEmotes = List<String>.from(emoteLoadout.take(maxEmoteLoadout));
    return selectedEmotes;
  }
}

class _Phase4PvpService extends PvpService {
  _Phase4PvpService();

  final List<String> sentEmotes = [];
  int _seq = 0;
  Map<String, dynamic>? lastEmote;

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
    'id': 'FA040001',
    'mode': 'grid_classic',
    'playKind': 'friend',
    'myUid': 'alice',
    'revision': 5,
    'host': 'alice',
    'guest': 'bob',
    'names': {'alice': 'KaptanAlice', 'bob': 'RakipBob'},
    'cosmetics': {
      'alice': {
        'avatarId': 'champion_cup',
        'frameId': 'frame_gs_tribun',
        'vsCardId': 'vs_gs_tribun',
        'kitId': 'kit_galatasaray',
        'stageId': 'stage_gs_tribun',
        'victoryId': 'victory_gs_tribun',
        'emoteLoadout': [
          'emote_gg',
          'emote_helal',
          'emote_var_inceleme',
          'emote_yok_artik',
        ],
      },
      'bob': {
        'avatarId': 'speedster_bolt',
        'frameId': 'frame_fb_tribun',
        'vsCardId': 'vs_fb_tribun',
        'kitId': 'kit_fenerbahce',
        'stageId': 'stage_fb_tribun',
        'victoryId': 'victory_fb_tribun',
        'emoteLoadout': ['emote_gg', 'emote_var_inceleme'],
      },
    },
    'status': 'playing',
    'ready': {'alice': true, 'bob': true},
    'choices': {'left': 'club:0', 'right': 'club:1'},
    'scores': {'alice': 2, 'bob': 1},
    'owners': {},
    'used': {},
    'gridRules': 2,
    'gridWrong': {'alice': 0, 'bob': 0},
    'wrongMoves': {'alice': 0, 'bob': 0},
    'serverNow': 100000,
    'startsAt': 5000,
    'endsAt': 195000,
    'turnDeadline': 195000,
    'turnUid': 'alice',
    'rows': List.generate(3, _criterion),
    'cols': List.generate(3, _criterion),
    'criteria': List.generate(2, _criterion),
    'players': List.generate(9, _player),
    'ruleVersion': 'PVP_RULES_V1',
    'dataRevision': 'pvp-phase4-test',
    if (lastEmote != null) 'lastEmote': lastEmote,
  };

  void pushRivalEmote(String emoteId) {
    lastEmote = {
      'seq': ++_seq,
      'uid': 'bob',
      'emoteId': emoteId,
      'at': 101000 + _seq * 1000,
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'pvp-phase4-test',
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
  Future<Map<String, dynamic>> sendEmote(
    Map<String, dynamic> room,
    String emoteId,
  ) async {
    sentEmotes.add(emoteId);
    lastEmote = {
      'seq': ++_seq,
      'uid': 'alice',
      'emoteId': emoteId,
      'at': 100500 + _seq * 1000,
    };
    return {
      'ok': true,
      'room': roomSnapshot(),
      'receipt': {'accepted': true, 'emote': lastEmote},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String query, {
    String? roomId,
  }) async => [_player(0), _player(1)];
}

Future<void> _pumpEmoteHarness(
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
    await tester.pump(const Duration(milliseconds: 250));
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

  group('Faz 4 Maç İçi Tepkiler', () {
    test('allCosmeticEmotes defines 19 distinct items and 4 starters', () {
      expect(allCosmeticEmotes.length, 19);
      expect(defaultEmoteLoadout.length, 4);
      expect(allCosmeticEmotes.map((e) => e.itemId).toSet().length, 19);
      for (final id in defaultEmoteLoadout) {
        expect(isStarterEmoteId(id), isTrue);
      }
      expect(cosmeticEmoteById('emote_var_inceleme')?.title, 'VAR!');
    });

    for (final (label, dark, size, scale, reduceMotion) in const [
      ('dark', true, Size(390, 844), 1.0, false),
      ('light', false, Size(390, 844), 1.0, false),
      ('narrow 320x640 1.8x', true, Size(320, 640), 1.8, false),
      ('reduce-motion', true, Size(390, 844), 1.0, true),
    ]) {
      testWidgets(
        'renders all 18 emotes, deck panel, picker, and toast cleanly under $label',
        (tester) async {
          await _pumpEmoteHarness(
            tester,
            Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  MatchdayEmoteDeckPanel(
                    loadout: const [
                      'emote_gg',
                      'emote_hadi',
                      'emote_helal',
                      'emote_var_inceleme',
                    ],
                    emotes: allCosmeticEmotes,
                    busy: false,
                    onSaveLoadout: (_) async {},
                  ),
                  const SizedBox(height: 12),
                  MatchdayEmotePickerOverlay(
                    loadout: const [
                      'emote_gg',
                      'emote_hadi',
                      'emote_helal',
                      'emote_var_inceleme',
                      'emote_aslan_kukrer',
                      'emote_sampiyon_taci',
                    ],
                    muted: false,
                    cooldownRemainingMs: 1400,
                    onSelectEmote: (_) {},
                    onToggleMute: () {},
                    onClose: () {},
                  ),
                  const SizedBox(height: 12),
                  const MatchdayEmoteToast(
                    emoteId: 'emote_sampiyon_taci',
                    senderName: 'Rakip',
                    isMine: false,
                    seq: 1,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in allCosmeticEmotes)
                        MatchdayEmoteArtwork(emote: e, size: 48),
                    ],
                  ),
                ],
              ),
            ),
            dark: dark,
            size: size,
            textScale: scale,
            disableAnimations: reduceMotion,
          );

          expect(find.byType(MatchdayEmoteDeckPanel), findsOneWidget);
          expect(find.byType(MatchdayEmotePickerOverlay), findsOneWidget);
          expect(
            find.byKey(
              const ValueKey('match-emote-bubble'),
              skipOffstage: false,
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'Store Dolabım 7th Tepkiler tab supports remove, swap-reorder, buy and deck toggle',
      (tester) async {
        final fake = _Phase4FakeStoreGateway(coins: 1200);
        await _pumpEmoteHarness(tester, StorePage(gateway: fake));

        await _tapVisible(tester, find.byKey(const ValueKey('store-mode-dolabim')));
        expect(find.byKey(const ValueKey('dolabim-cat-emote')), findsOneWidget);

        await _tapVisible(tester, find.byKey(const ValueKey('dolabim-cat-emote')));
        expect(find.byKey(const ValueKey('emote-slot-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('emote-slot-5')), findsOneWidget);

        // Remove starter emote_hadi from deck.
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('emote-slot-remove-emote_hadi')),
        );
        expect(fake.selectedEmotes, [
          'emote_gg',
          'emote_helal',
          'emote_yok_artik',
        ]);

        // Tap-to-swap slot 0 and slot 1.
        await _tapVisible(tester, find.byKey(const ValueKey('emote-slot-0')));
        await _tapVisible(tester, find.byKey(const ValueKey('emote-slot-1')));
        expect(fake.selectedEmotes, [
          'emote_helal',
          'emote_gg',
          'emote_yok_artik',
        ]);

        // Buy paid emote_var_inceleme and add it to the deck on tap.
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('dolabim-item-emote_var_inceleme')),
        );
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('sheet-buy-item-btn')),
        );
        expect(fake.items.containsKey('emote_var_inceleme'), isTrue);

        await _tapVisible(
          tester,
          find.byKey(const ValueKey('dolabim-item-emote_var_inceleme')),
        );
        expect(fake.selectedEmotes, [
          'emote_helal',
          'emote_gg',
          'emote_yok_artik',
          'emote_var_inceleme',
        ]);

        // Tapping an already-decked emote opens sheet with 'Desteden Çıkar'.
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('dolabim-item-emote_gg')),
        );
        expect(find.text('Desteden Çıkar'), findsOneWidget);
        await _tapVisible(
          tester,
          find.byKey(const ValueKey('sheet-equip-item-btn')),
        );
        expect(fake.selectedEmotes.contains('emote_gg'), isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PvpPage sends live emote, displays bubble, receives rival emote and suppresses when muted',
      (tester) async {
        final pvp = _Phase4PvpService();
        await _pumpEmoteHarness(
          tester,
          PvpPage(
            key: const ValueKey('pvp-phase4-live'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: 'FA040001',
            service: pvp,
          ),
          settle: false,
        );

        expect(find.byKey(const ValueKey('match-emote-btn')), findsOneWidget);

        // Open picker & send emote_gg.
        await tester.tap(find.byKey(const ValueKey('match-emote-btn')));
        await tester.pump();
        expect(find.byKey(const ValueKey('match-emote-pick-emote_gg')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('match-emote-pick-emote_gg')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(pvp.sentEmotes, ['emote_gg']);
        final bubbleFinder = find.byKey(const ValueKey('match-emote-bubble'));
        expect(bubbleFinder, findsOneWidget);
        expect(
          find.descendant(of: bubbleFinder, matching: find.text('GG')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: bubbleFinder, matching: find.text('SEN')),
          findsOneWidget,
        );

        // Bubble auto-hides after 2800ms.
        await tester.pump(const Duration(seconds: 3));
        expect(find.byKey(const ValueKey('match-emote-bubble')), findsNothing);

        // Receive rival emote via poll.
        pvp.pushRivalEmote('emote_var_inceleme');
        await tester.tap(find.byTooltip('Yenile'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byKey(const ValueKey('match-emote-bubble')), findsOneWidget);
        expect(find.text('VAR!'), findsOneWidget);

        // Open picker and mute rival emotes.
        await tester.tap(find.byKey(const ValueKey('match-emote-btn')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('match-emote-mute-btn')));
        await tester.pump();
        expect(find.byKey(const ValueKey('match-emote-bubble')), findsNothing);

        // Close picker, send another rival emote, verify suppressed while muted.
        await tester.tap(find.byTooltip('Kapat'));
        await tester.pump();
        pvp.pushRivalEmote('emote_hadi');
        await tester.tap(find.byTooltip('Yenile'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const ValueKey('match-emote-bubble')), findsNothing);

        // Clean unmount cancels all timers.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
