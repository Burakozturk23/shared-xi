import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/app/bot_game_catalog.dart';
import 'package:shared_xi/app/game_catalog.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/online/online_mode_catalog.dart';
import 'package:shared_xi/online/online_mode_route.dart';
import 'package:shared_xi/online/online_mode_selection_page.dart';
import 'package:shared_xi/online/pvp_page.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/screens/bot_game_detail_page.dart';
import 'package:shared_xi/services/pvp_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/arena_je_assets.dart';
import 'package:shared_xi/widgets/club_identity_badge.dart';
import 'package:shared_xi/widgets/country_badge.dart';
import 'package:shared_xi/widgets/matchday_victory_overlay.dart';
import 'package:shared_xi/widgets/matchday_victory_stage.dart';
import 'package:shared_xi/widgets/matchday_vs_banner.dart';
import 'package:shared_xi/widgets/player_portrait.dart';

class _AuctionFixture extends PvpService {
  _AuctionFixture({
    this.status = 'playing',
    this.phase = 'bid',
    this.highBid = 3,
    this.highBidder = 'bob',
    this.mustBid = false,
    this.soldOutcome,
    this.budgetTie = false,
  });

  String status;
  String phase;
  int lotIndex = 2;
  int myBudget = 16;
  int rivalBudget = 15;
  int highBid;
  String? highBidder;
  int? myBid = 2;
  int? rivalBid = 3;
  bool myPassed = false;
  bool rivalPassed = false;
  bool mustBid;
  Map<String, dynamic>? soldOutcome;
  bool budgetTie;
  bool rivalFull = false;
  Completer<Map<String, dynamic>>? pendingPoll;
  int pollCount = 0;
  final List<Map<String, dynamic>> sentActions = [];

  Map<String, dynamic> get _cosmetics => {
    'alice': {
      'avatarId': 'starter_ball',
      'frameId': 'frame_tactic_grid',
      'vsCardId': 'vs_tactic_board',
      'stageId': 'stage_emerald_night',
      'victoryId': 'victory_pitch_default',
      'kitId': '',
      'elo': 1240,
      'emoteLoadout': ['emote_gg', 'emote_helal'],
    },
    'bob': {
      'avatarId': 'tactician_board',
      'frameId': 'frame_tactic_grid',
      'vsCardId': 'vs_tactic_board',
      'stageId': 'stage_emerald_night',
      'victoryId': 'victory_pitch_default',
      'kitId': '',
      'elo': 1190,
      'emoteLoadout': ['emote_gg', 'emote_helal'],
    },
  };

  List<Map<String, dynamic>> _squad(bool mine, {required bool reveal}) {
    if (status == 'finished') {
      final base = mine
          ? [
              ('101', 'Lionel Messi', 'ATT', 'Argentina', '131', 'FC Barcelona', 'c_131', 6, 95),
              ('102', 'Luka Modrić', 'MID', 'Croatia', '418', 'Real Madrid', 'c_418', 4, 88),
              ('103', 'Virgil van Dijk', 'DEF', 'Netherlands', '31', 'Liverpool FC', 'c_31', 3, 87),
              ('104', 'Alisson Becker', 'GK', 'Brazil', '31', 'Liverpool FC', 'c_31', 2, 86),
              ('105', 'Hakan Çalhanoğlu', 'MID', 'Turkey', '46', 'Inter', 'c_46', 1, 84),
            ]
          : [
              ('201', 'Cristiano Ronaldo', 'ATT', 'Portugal', '418', 'Real Madrid', 'c_418', 6, 93),
              ('202', 'Kevin De Bruyne', 'MID', 'Belgium', '281', 'Manchester City', 'c_281', 5, 91),
              ('203', 'Rúben Dias', 'DEF', 'Portugal', '281', 'Manchester City', 'c_281', 3, 86),
              ('204', 'Thibaut Courtois', 'GK', 'Belgium', '418', 'Real Madrid', 'c_418', 3, 86),
              ('205', 'Nicolo Barella', 'MID', 'Italy', '46', 'Inter', 'c_46', 2, 84),
            ];
      return [
        for (var i = 0; i < base.length; i++)
          {
            'lot': i,
            'price': base[i].$8,
            'player': {
              'id': base[i].$1,
              'name': base[i].$2,
              'position': base[i].$3,
              'country': base[i].$4,
              'club': {
                'id': base[i].$5,
                'name': base[i].$6,
                'badgeKey': base[i].$7,
              },
              if (reveal) 'value': base[i].$9,
            },
          },
      ];
    }
    return [
      {
        'lot': mine ? 0 : 1,
        'price': mine ? 4 : 5,
        'player': mine
            ? {
                'id': '101',
                'name': 'Cristiano Ronaldo',
                'position': 'ATT',
                'country': 'Portugal',
                'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
              }
            : {
                'id': '201',
                'name': 'Kevin De Bruyne',
                'position': 'MID',
                'country': 'Belgium',
                'club': {
                  'id': '281',
                  'name': 'Manchester City',
                  'badgeKey': 'c_281',
                },
              },
      },
    ];
  }

  Map<String, dynamic> _snapshot() {
    final finished = status == 'finished';
    final mySq = _squad(true, reveal: finished);
    final rivalSq = rivalFull
        ? List.generate(
            5,
            (i) => {
              'lot': i,
              'price': 2,
              'player': {
                'id': '90$i',
                'name': 'Rival $i',
                'position': 'MID',
                'country': 'Spain',
                'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
              },
            },
          )
        : _squad(false, reveal: finished);
    final remSlots = (5 - mySq.length).clamp(0, 5);
    final maxBid = remSlots > 0 && !myPassed && phase == 'bid' && !finished
        ? (myBudget - (remSlots - 1)).clamp(0, 20)
        : 0;
    final minBid = phase == 'bid' && !finished && !myPassed && highBidder != 'alice'
        ? (highBid + 1).clamp(1, 20)
        : 0;
    final canBid = phase == 'bid' &&
        !finished &&
        status == 'playing' &&
        !myPassed &&
        highBidder != 'alice' &&
        minBid > 0 &&
        minBid <= maxBid;
    final canPass = phase == 'bid' &&
        !finished &&
        status == 'playing' &&
        !myPassed &&
        highBidder != 'alice' &&
        !mustBid;

    final myVal = budgetTie ? 440 : 440;
    final rivalVal = budgetTie ? 440 : 432;

    return {
      'id': 'AUCT1234',
      'mode': 'player_auction',
      'playKind': 'ranked',
      'schemaVersion': 1,
      'ruleVersion': 'PVP_RULES_V1',
      'dataRevision': 'test-v1',
      'revision': 5 + sentActions.length,
      'status': status,
      'host': 'alice',
      'guest': status == 'waiting' ? null : 'bob',
      'myUid': 'alice',
      'names': {'alice': 'Kaptan', 'bob': 'Rakip'},
      'cosmetics': _cosmetics,
      'ready': {'alice': true, 'bob': true},
      'scores': finished ? {'alice': myVal, 'bob': rivalVal} : {'alice': 0, 'bob': 0},
      'startsAt': status == 'countdown' ? 14000 : 5000,
      'endsAt': 600000,
      'serverNow': 10000,
      'auctionRules': 1,
      'phase': status == 'countdown' ? 'countdown' : finished ? 'finished' : phase,
      'lotIndex': lotIndex,
      'totalLots': 14,
      'remainingLots': 14 - lotIndex,
      'squadTarget': 5,
      'initialBudget': 20,
      'currentPlayer': status == 'playing' && phase != 'finished'
          ? {
              'id': '300',
              'name': 'Luka Modrić',
              'country': 'Croatia',
              'position': 'MID',
              'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
            }
          : null,
      'highBid': highBid,
      'highBidder': highBidder,
      'myBid': myBid,
      'rivalBid': rivalBid,
      'myPassed': myPassed,
      'rivalPassed': rivalPassed,
      'myBudget': finished ? (budgetTie ? 4 : 4) : myBudget,
      'rivalBudget': finished ? (budgetTie ? 1 : 1) : rivalBudget,
      'myRemainingSlots': remSlots,
      'rivalRemainingSlots': (5 - rivalSq.length).clamp(0, 5),
      'maxBid': maxBid,
      'minBid': canBid ? minBid : 0,
      'canBid': canBid,
      'canPass': canPass,
      'mustBid': mustBid,
      'phaseStartsAt': 8000,
      'phaseDeadline': phase == 'sold' ? 11500 : 15000,
      'phaseTotalMs': phase == 'sold' ? 1500 : 7000,
      'mySquad': mySq,
      'rivalSquad': rivalSq,
      'lastOutcome': soldOutcome,
      'history': const <Map<String, dynamic>>[],
      if (finished) ...{
        'winnerUid': 'alice',
        'result': 'win',
        'reason': 'İki kadro da 5/5 tamamlandı.',
        'totalValues': {'alice': myVal, 'bob': rivalVal},
        'reward': {'status': 'verified', 'coins': 3, 'xp': 6, 'eloDelta': 15},
      },
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'test-v1',
    'availability': {
      'friendEnabled': true,
      'rankedEnabled': true,
      'rewardsEnabled': true,
      'eloEnabled': true,
    },
    'linked': true,
    'activeId': status == 'setup' ? null : 'AUCT1234',
    'activePlayKind': 'ranked',
    'history': const <Map<String, dynamic>>[],
    'clubs': const <Map<String, dynamic>>[],
    'countries': const <Map<String, dynamic>>[],
    if (status != 'setup') 'room': _snapshot(),
  };

  @override
  Future<Map<String, dynamic>> enter(
    String mode,
    String playKind,
    String action, {
    String? code,
    String profile = 'standard',
  }) async => {'room': _snapshot()};

  @override
  Future<Map<String, dynamic>> act(
    Map<String, dynamic> room,
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async {
    if (action == 'poll') {
      pollCount++;
      if (pendingPoll != null) {
        final c = pendingPoll!;
        pendingPoll = null;
        return c.future;
      }
      return {'room': _snapshot(), 'receipt': null};
    }
    sentActions.add({'action': action, ...extra});
    if (action == 'bid') {
      final amt = (extra['amount'] as num).toInt();
      highBid = amt;
      highBidder = 'alice';
      myBid = amt;
    } else if (action == 'pass') {
      myPassed = true;
      phase = 'sold';
      soldOutcome = {
        'lot': lotIndex,
        'winnerUid': 'bob',
        'price': highBid,
        'unsold': false,
        'player': {
          'id': '300',
          'name': 'Luka Modrić',
          'country': 'Croatia',
          'position': 'MID',
          'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
        },
      };
    }
    return {
      'room': _snapshot(),
      'receipt': {'accepted': true},
    };
  }
}

Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  bool light = false,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: light ? OrtakSahaTheme.light : OrtakSahaTheme.dark,
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: widget!,
      ),
      home: child,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final (family, path) in [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  test('catalog, wire mapping, routing, and GameCatalog expose player_auction cleanly', () {
    expect(OnlinePlayMode.playerAuction.wireName, 'player_auction');
    expect(OnlinePlayMode.playerAuction.title, 'Açık Artırma');
    expect(
      OnlinePlayMode.playerAuction.subtitle,
      '20 bütçeyle 14 futbolcudan en değerli 5’liyi kur',
    );
    expect(OnlinePlayMode.playerAuction.group, 'Oyuncu Düelloları');
    expect(OnlinePlayModeX.fromWire('player_auction'), OnlinePlayMode.playerAuction);

    final page = onlineModePage(OnlinePlayMode.playerAuction, playKind: 'ranked');
    expect(page, isA<PvpPage>());
    expect((page as PvpPage).mode, OnlinePlayMode.playerAuction);
    expect(GameCatalog.games, isNot(contains(GameCatalog.playerAuction)));
    expect(GameCatalog.playerAuction.category, isEmpty);
    expect(
      GameCatalog.groupGames('Kadro & Yönetim'),
      isNot(contains(GameCatalog.playerAuction)),
    );
    expect(GameCatalog.missionRoute('player_auction'), GameCatalog.playerAuction);
  });

  testWidgets('ArenaLobbyPage displays Açık Artırma in online and friends and hides it in bot pillar', (t) async {
    GameEntry? opened;
    final resources = HomeResourcesController(
      prepare: () async {},
      accounts: () => const Stream.empty(),
      currentAccount: () => (uid: 'u1', linked: true),
      readEnergy: () async => {},
      watchWallet: () => const Stream.empty(),
    );
    addTearDown(resources.dispose);
    await _mount(
      t,
      Scaffold(
        body: ArenaLobbyPage(
          resources: resources,
          loadResources: false,
          onOpen: (entry) => opened = entry,
        ),
      ),
    );
    final chip = find.text('Açık Artırma');
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(find.text('AÇIK ARTIRMA'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.title, 'Açık Artırma');
    expect((opened?.page as PvpPage).playKind, 'ranked');

    // Friends pillar keeps Açık Artırma and opens a friend room.
    await t.tap(find.text('Arkadaşla'));
    await t.pumpAndSettle();
    expect(find.text('Açık Artırma'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.title, 'Açık Artırma');
    expect((opened?.page as PvpPage).playKind, 'friend');

    // Bot pillar opens the offline solo BotGameDetailPage (no account gate).
    await t.tap(find.text('Botla Kapış'));
    await t.pumpAndSettle();
    expect(find.text('Açık Artırma'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.page, isA<BotGameDetailPage>());
    expect(
      (opened?.page as BotGameDetailPage).game,
      same(BotGameCatalog.playerAuction),
    );
    expect(opened?.requiresPersistentAccount, isFalse);
    expect(t.takeException(), isNull);
  });

  for (final ranked in [true, false]) {
    testWidgets('OnlineModeSelectionPage ranked=$ranked lists and opens player_auction with 3D emblem', (t) async {
      await _mount(t, OnlineModeSelectionPage(ranked: ranked));
      final tile = find.byKey(const ValueKey('online-mode-player_auction'));
      await t.scrollUntilVisible(
        tile,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      final icon = t.widget<ArenaJeModeIcon>(
        find.descendant(of: tile, matching: find.byType(ArenaJeModeIcon)),
      );
      expect(icon.assetPath, kArenaJeModePlayerAuctionAsset);
      await t.tap(tile);
      await t.pump();
      await t.pump();
      final pvp = t.widget<PvpPage>(find.byType(PvpPage));
      expect(pvp.mode, OnlinePlayMode.playerAuction);
      expect(pvp.playKind, ranked ? 'ranked' : 'friend');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }

  testWidgets('waiting lobby shows strategy tips for Açık Artırma', (t) async {
    final fixture = _AuctionFixture(status: 'waiting');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: fixture),
    );
    expect(find.byKey(const ValueKey('player-auction-waiting-tips')), findsOneWidget);
    expect(find.textContaining('Bütçeni erken harcarsan'), findsOneWidget);
    await t.tap(find.text('1/3'));
    await t.pump();
    expect(find.textContaining('kadron eksik kalmaz'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'live bid phase uses copyright-safe card, opens squad sheet, supports +1/stepper/bid/pass',
    (t) async {
      final fixture = _AuctionFixture();
      await _mount(
        t,
        PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: fixture),
      );
      expect(find.byKey(const ValueKey('player-auction-scoreboard')), findsOneWidget);
      expect(find.text('Futbolcu 3/14'), findsOneWidget);
      expect(find.text('Bütçe 16'), findsOneWidget);
      expect(find.text('Bütçe 15'), findsOneWidget);
      // Copyright safety: zero real player photo widgets in Açık Artırma.
      expect(find.byType(PlayerPortrait), findsNothing);
      expect(find.byType(ClubIdentityBadge), findsOneWidget);
      expect(find.byType(CountryBadge), findsOneWidget);
      expect(find.text('Luka Modrić'), findsOneWidget);
      expect(find.text('DEĞER GİZLİ · ?'), findsOneWidget);
      // Reserve reminder and controls.
      expect(find.textContaining('En fazla 13'), findsOneWidget);
      expect(find.text('Teklif Ver · 4'), findsOneWidget);

      // Tapping filled 1/5 squad slots opens mini bottom sheet.
      await t.tap(find.byKey(const ValueKey('auction-my-squad-slots')));
      await t.pumpAndSettle();
      expect(find.text('Cristiano Ronaldo'), findsOneWidget);
      expect(find.text('Değer puanları maç sonunda açılır.'), findsOneWidget);
      Navigator.of(t.element(find.text('Cristiano Ronaldo'))).pop();
      await t.pumpAndSettle();

      // Stepper + raises selected amount 4 -> 5, then submit sends 5.
      await t.ensureVisible(find.byKey(const ValueKey('auction-bid-plus')));
      await t.tap(find.byKey(const ValueKey('auction-bid-plus')));
      await t.pump();
      expect(find.text('Teklif Ver · 5'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('auction-submit-bid')));
      await t.pumpAndSettle();
      expect(fixture.sentActions.last['action'], 'bid');
      expect(fixture.sentActions.last['amount'], 5);
      expect(find.text('Öndesin · 5'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('quick +1 bids minBid and mustBid disables Geç cleanly', (t) async {
    final fixture = _AuctionFixture(highBid: 2, highBidder: 'bob', mustBid: true);
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: fixture),
    );
    expect(find.textContaining('pas kapalı'), findsOneWidget);
    final passBtn = t.widget<OutlinedButton>(find.byKey(const ValueKey('auction-pass')));
    expect(passBtn.onPressed, isNull);

    await t.ensureVisible(find.byKey(const ValueKey('auction-quick-plus-one')));
    await t.tap(find.byKey(const ValueKey('auction-quick-plus-one')));
    await t.pumpAndSettle();
    expect(fixture.sentActions.last['action'], 'bid');
    expect(fixture.sentActions.last['amount'], 3);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('sold transition banner and 320px/2x large-text light mode fit without overflow', (t) async {
    final wonFixture = _AuctionFixture(
      phase: 'sold',
      soldOutcome: {
        'lot': 2,
        'winnerUid': 'alice',
        'price': 6,
        'unsold': false,
        'player': {
          'id': '300',
          'name': 'Luka Modrić',
          'country': 'Croatia',
          'position': 'MID',
          'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
        },
      },
    );
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: wonFixture),
      light: true,
      size: const Size(320, 640),
      textScale: 2.0,
    );
    expect(find.byKey(const ValueKey('auction-sold-banner')), findsOneWidget);
    expect(find.text('Senin kadrona katıldı · 6'), findsOneWidget);
    expect(t.takeException(), isNull);

    final unsoldFixture = _AuctionFixture(
      phase: 'sold',
      soldOutcome: {
        'lot': 3,
        'winnerUid': null,
        'price': 0,
        'unsold': true,
        'player': {
          'id': '301',
          'name': 'Darwin Núñez',
          'country': 'Uruguay',
          'position': 'ATT',
          'club': {'id': '31', 'name': 'Liverpool FC', 'badgeKey': 'c_31'},
        },
      },
    );
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: unsoldFixture),
      light: true,
      size: const Size(320, 640),
      textScale: 2.0,
    );
    expect(find.text('Satılmadı'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('countdown VS banner, emote button, and finished victory stage + 5v5 recap integrate', (t) async {
    final cdFixture = _AuctionFixture(status: 'countdown', phase: 'countdown');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: cdFixture),
    );
    expect(find.byType(MatchdayVsBanner), findsOneWidget);
    expect(find.byKey(const ValueKey('match-emote-btn')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('match-emote-btn')));
    await t.pump();
    expect(t.takeException(), isNull);

    final doneFixture = _AuctionFixture(status: 'finished', phase: 'finished', budgetTie: true);
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: doneFixture),
      size: const Size(560, 960),
    );
    expect(find.byType(MatchdayVictoryScene), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('victory-overlay-dismiss-btn')));
    await t.pump();
    expect(find.byType(MatchdayVictoryStageCard), findsOneWidget);
    expect(find.byKey(const ValueKey('player-auction-recap')), findsOneWidget);
    expect(find.textContaining('kalan bütçesi fazla olan kazandı'), findsOneWidget);
    expect(find.text('95'), findsOneWidget);
    expect(find.byType(PlayerPortrait), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opening lot shows Açılış (1) and rival 5/5 shows 1 Birime Al', (t) async {
    final openFixture = _AuctionFixture(highBid: 0, highBidder: null)
      ..myBid = null
      ..rivalBid = null;
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: openFixture),
    );
    expect(find.text('Açılış (1)'), findsOneWidget);
    expect(find.text('Teklif Ver · 1'), findsOneWidget);

    final rivalFullFixture = _AuctionFixture(highBid: 0, highBidder: null)
      ..myBid = null
      ..rivalBid = null
      ..rivalFull = true
      ..rivalPassed = true;
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: rivalFullFixture),
    );
    expect(find.text('1 Birime Al'), findsOneWidget);
    expect(find.textContaining('Rakip 5/5 dolu'), findsOneWidget);
    final plusBtn = t.widget<IconButton>(find.byKey(const ValueKey('auction-bid-plus')));
    expect(plusBtn.onPressed, isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('background poll does not lock bids or overwrite newer user bid state', (t) async {
    final stalePoll = Completer<Map<String, dynamic>>();
    final fixture = _AuctionFixture(highBid: 2, highBidder: 'bob')
      ..pendingPoll = stalePoll;
    final staleSnapshot = fixture._snapshot();
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.playerAuction, playKind: 'ranked', service: fixture),
    );
    // Advance past fastPoll (2s) so a background poll starts and stays in-flight.
    await t.pump(const Duration(seconds: 3));
    expect(fixture.pollCount, greaterThanOrEqualTo(1));
    // Controls remain interactive while poll is pending!
    expect(find.text('Teklif Ver · 3'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('auction-submit-bid')));
    await t.pumpAndSettle();
    expect(fixture.sentActions.last['action'], 'bid');
    expect(fixture.sentActions.last['amount'], 3);
    expect(find.text('Öndesin · 3'), findsOneWidget);
    // Completing the older stale poll must NOT revert state back to bob leading at 2.
    stalePoll.complete({'room': staleSnapshot, 'receipt': null});
    await t.pumpAndSettle();
    expect(find.text('Öndesin · 3'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
