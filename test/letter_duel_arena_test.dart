import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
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
import 'package:shared_xi/widgets/matchday_victory_overlay.dart';
import 'package:shared_xi/widgets/matchday_victory_stage.dart';
import 'package:shared_xi/widgets/matchday_vs_banner.dart';

class _LetterDuelFixture extends PvpService {
  _LetterDuelFixture({
    this.status = 'playing',
    this.phase = 'pick',
    this.myPicked = false,
    this.myLetter,
    this.opponentReady = false,
    this.opponentLetter,
    this.drawReveal = false,
  });

  String status;
  String phase;
  bool myPicked;
  String? myLetter;
  bool opponentReady;
  String? opponentLetter;
  bool drawReveal;
  final bool ranked = true;
  int myScore = 1;
  int rivalScore = 0;
  int round = 1;
  final List<Map<String, dynamic>> sentActions = [];
  Map<String, dynamic>? nextReceipt;
  FirebaseFunctionsException? nextError;
  Completer<Map<String, dynamic>>? pendingPoll;
  int pollCount = 0;
  int? phaseDeadlineOverride;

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

  Map<String, dynamic> _snapshot() {
    final inPick = phase == 'pick' && status != 'finished';
    final rev = drawReveal
        ? {
            'round': round,
            'myLetter': myLetter ?? 'A',
            'opponentLetter': opponentLetter ?? 'J',
            'winnerUid': null,
            'draw': true,
            'elapsedMs': null,
            'elapsedSeconds': null,
            'player': null,
            'examples': [
              {
                'id': '100',
                'name': 'Arda Turan',
                'country': 'Turkey',
                'position': 'MID',
                'club': {'id': '141', 'name': 'Galatasaray', 'badgeKey': 'c_141'},
              },
              {
                'id': '101',
                'name': 'Julian Alvarez',
                'country': 'Argentina',
                'position': 'ATT',
                'club': {'id': '281', 'name': 'Manchester City', 'badgeKey': 'c_281'},
              },
            ],
          }
        : {
            'round': round,
            'myLetter': myLetter ?? 'A',
            'opponentLetter': opponentLetter ?? 'J',
            'winnerUid': 'alice',
            'draw': false,
            'elapsedMs': 3400,
            'elapsedSeconds': 3.4,
            'player': {
              'id': '101',
              'name': 'Julian Alvarez',
              'country': 'Argentina',
              'position': 'ATT',
              'club': {'id': '281', 'name': 'Manchester City', 'badgeKey': 'c_281'},
            },
            'examples': const <Map<String, dynamic>>[],
          };

    return {
      'id': 'LD123456',
      'mode': 'letter_duel',
      'playKind': ranked ? 'ranked' : 'friend',
      'schemaVersion': 1,
      'ruleVersion': 'PVP_RULES_V1',
      'dataRevision': 'rev-1',
      'revision': sentActions.length + 1,
      'status': status,
      'host': 'alice',
      'guest': status == 'waiting' ? null : 'bob',
      'myUid': 'alice',
      'names': {'alice': 'Sen', if (status != 'waiting') 'bob': 'Rakip'},
      'cosmetics': _cosmetics,
      'ready': {'alice': true, 'bob': true},
      'scores': {'alice': myScore, 'bob': rivalScore},
      'serverNow': 10000,
      'startsAt': status == 'countdown' ? 14000 : 5000,
      'endsAt': 181000,
      'letterRules': 1,
      'phase': status == 'countdown' ? 'countdown' : phase,
      'round': round,
      'targetWins': 3,
      'maxRounds': 7,
      'myBoard': status == 'countdown' ? const <String>[] : const ['A', 'C', 'F', 'K', 'M', 'S'],
      'myLetter': myLetter,
      'myPicked': myPicked,
      'opponentPicked': opponentReady,
      'opponentReady': opponentReady,
      'opponentLetter': inPick ? null : (opponentLetter ?? 'J'),
      'pair': inPick || status == 'countdown' ? null : [myLetter ?? 'A', opponentLetter ?? 'J'],
      'phaseStartsAt': 6000,
      'phaseDeadline': phaseDeadlineOverride ??
          (phase == 'pick'
              ? 14000
              : phase == 'guess'
              ? 21000
              : 12500),
      'phaseTotalMs': phase == 'pick'
          ? 8000
          : phase == 'guess'
          ? 15000
          : 2500,
      'currentReveal': phase == 'reveal' || status == 'finished' ? rev : null,
      'rounds': [
        {
          'round': 0,
          'myLetter': 'C',
          'opponentLetter': 'R',
          'winnerUid': 'alice',
          'draw': false,
          'elapsedMs': 2800,
          'elapsedSeconds': 2.8,
          'player': {
            'id': '8198',
            'name': 'Cristiano Ronaldo',
            'country': 'Portugal',
            'position': 'ATT',
            'club': {'id': '418', 'name': 'Real Madrid', 'badgeKey': 'c_418'},
          },
          'examples': const <Map<String, dynamic>>[],
        },
        if (phase == 'reveal' || status == 'finished') rev,
      ],
      if (status == 'finished') ...{
        'result': 'win',
        'winnerUid': 'alice',
        'reason': 'İlk 3 eli alan maçı kazandı.',
        'reward': {'status': 'verified', 'coins': 3, 'xp': 6, 'eloDelta': 16},
      },
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'rev-1',
    'availability': {'friendEnabled': true, 'rankedEnabled': true},
    'linked': true,
    'room': _snapshot(),
  };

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
    if (nextError != null && action != 'poll') {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    if (action == 'pick') {
      myLetter = '${extra['choice']}';
      myPicked = true;
    }
    final receipt = nextReceipt ?? {'accepted': true};
    nextReceipt = null;
    return {'room': _snapshot(), 'receipt': receipt};
  }

  @override
  Future<Map<String, dynamic>> sendEmote(
    Map<String, dynamic> room,
    String emoteId,
  ) async {
    sentActions.add({'action': 'emote', 'emoteId': emoteId});
    final emote = {
      'seq': 1,
      'uid': 'alice',
      'emoteId': emoteId,
      'at': 10000,
    };
    return {
      'ok': true,
      'room': {..._snapshot(), 'lastEmote': emote},
      'receipt': {'accepted': true, 'emote': emote},
    };
  }

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String query, {
    String? roomId,
  }) async => const [
    {
      'id': '101',
      'name': 'Julian Alvarez',
      'country': 'Argentina',
      'position': 'ATT',
    },
    {
      'id': '8198',
      'name': 'Cristiano Ronaldo',
      'country': 'Portugal',
      'position': 'ATT',
    },
  ];
}

Future<void> _mount(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(416, 896),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: w!,
      ),
      home: child,
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (family, path) in const [
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  test('catalog, wire mapping, routing, and GameCatalog expose letter_duel cleanly', () {
    expect(OnlinePlayMode.letterDuel.wireName, 'letter_duel');
    expect(OnlinePlayMode.letterDuel.title, 'Harf Düellosu');
    expect(
      OnlinePlayMode.letterDuel.subtitle,
      'Gizli harfini seç, kesişen baş harflerle ilk futbolcuyu sen bul',
    );
    expect(OnlinePlayMode.letterDuel.group, 'Oyuncu Düelloları');
    expect(OnlinePlayModeX.fromWire('letter_duel'), OnlinePlayMode.letterDuel);

    final page = onlineModePage(OnlinePlayMode.letterDuel, playKind: 'ranked');
    expect(page, isA<PvpPage>());
    expect((page as PvpPage).mode, OnlinePlayMode.letterDuel);

    expect(GameCatalog.games, isNot(contains(GameCatalog.letterDuel)));
    expect(GameCatalog.letterDuel.category, isEmpty);
    expect(
      GameCatalog.groupGames('Harf & Kelime'),
      isNot(contains(GameCatalog.letterDuel)),
    );
    expect(GameCatalog.letterDuel.title, 'Harf Düellosu');
    expect(GameCatalog.missionRoute('letter_duel'), GameCatalog.letterDuel);
  });

  testWidgets('ArenaLobbyPage displays Harf Düellosu in online and friends and hides it in bot pillar', (t) async {
    final res = HomeResourcesController(
      prepare: () async {},
      accounts: () => const Stream.empty(),
      currentAccount: () => (uid: 'u1', linked: true),
      readEnergy: () async => {},
      watchWallet: () => const Stream.empty(),
    );
    addTearDown(res.dispose);
    GameEntry? opened;
    await _mount(
      t,
      Scaffold(
        body: ArenaLobbyPage(
          resources: res,
          loadResources: false,
          onOpen: (g) => opened = g,
        ),
      ),
    );
    final chip = find.text('Harf Düellosu');
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(find.text('HARF DÜELLOSU'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.title, 'Harf Düellosu');
    expect((opened?.page as PvpPage).playKind, 'ranked');

    // Friends pillar keeps Harf Düellosu and opens a friend room.
    await t.tap(find.text('Arkadaşla'));
    await t.pumpAndSettle();
    expect(find.text('Harf Düellosu'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.title, 'Harf Düellosu');
    expect((opened?.page as PvpPage).playKind, 'friend');

    // Bot pillar opens the offline solo BotGameDetailPage (no account gate).
    await t.tap(find.text('Botla Kapış'));
    await t.pumpAndSettle();
    expect(find.text('Harf Düellosu'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('arena-play-cta')));
    await t.pumpAndSettle();
    expect(opened?.page, isA<BotGameDetailPage>());
    expect(
      (opened?.page as BotGameDetailPage).game,
      same(BotGameCatalog.letterDuel),
    );
    expect(opened?.requiresPersistentAccount, isFalse);
    expect(t.takeException(), isNull);
  });

  for (final ranked in [true, false]) {
    testWidgets('OnlineModeSelectionPage ranked=$ranked lists and opens letter_duel with 3D emblem', (t) async {
      await _mount(t, OnlineModeSelectionPage(ranked: ranked));
      final tile = find.byKey(const ValueKey('online-mode-letter_duel'));
      await t.scrollUntilVisible(
        tile,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      final icon = t.widget<ArenaJeModeIcon>(
        find.descendant(of: tile, matching: find.byType(ArenaJeModeIcon)),
      );
      expect(icon.assetPath, kArenaJeModeLetterDuelAsset);
      await t.tap(tile);
      await t.pump();
      await t.pump();
      final pvp = t.widget<PvpPage>(find.byType(PvpPage));
      expect(pvp.mode, OnlinePlayMode.letterDuel);
      expect(pvp.playKind, ranked ? 'ranked' : 'friend');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }

  testWidgets('waiting lobby shows tactical tips for Harf Düellosu', (t) async {
    final fixture = _LetterDuelFixture(status: 'waiting');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: fixture),
    );
    expect(find.byKey(const ValueKey('letter-duel-waiting-tips')), findsOneWidget);
    expect(find.textContaining('Sık kullanılan harfler rakibe de kolaylık sağlar'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pick phase renders 6 tiles, pulsing opponent-ready badge, hides rival letter and locks pick', (t) async {
    final fixture = _LetterDuelFixture(phase: 'pick', opponentReady: true, opponentLetter: 'Z');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: fixture),
    );
    expect(find.byKey(const ValueKey('letter-duel-scoreboard')), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-duel-pick-board')), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-duel-opponent-ready')), findsOneWidget);
    expect(find.text('Rakip hazır'), findsOneWidget);
    // Opponent's secret letter must not appear on screen during pick phase.
    expect(find.text('Z'), findsNothing);
    // Search input bar stays hidden during pick phase.
    expect(find.widgetWithText(TextField, 'Futbolcu ara'), findsNothing);

    await t.tap(find.byKey(const ValueKey('letter-tile-A')));
    await t.pump();
    expect(fixture.sentActions.last, {'action': 'pick', 'choice': 'A', 'round': 1});
    expect(find.byKey(const ValueKey('letter-duel-locked-banner')), findsOneWidget);
    expect(find.textContaining('Harfin kilitlendi (A) — Rakip bekleniyor'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('guess phase opens intersection card, supports one-tap search submit, wrong & repeat feedback', (t) async {
    final fixture = _LetterDuelFixture(
      phase: 'guess',
      myPicked: true,
      myLetter: 'A',
      opponentReady: true,
      opponentLetter: 'J',
    );
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: fixture),
    );
    expect(find.byKey(const ValueKey('letter-duel-intersection-card')), findsOneWidget);
    expect(find.text('SENİN HARFİN'), findsOneWidget);
    expect(find.text('RAKİBİN HARFİ'), findsOneWidget);
    expect(find.text('A... J... veya J... A...'), findsOneWidget);
    expect(
      find.text('Türkçe harfler temel harfle eşleşir (Ç→C, Ş→S, Ö→O, Ü→U, İ→I, Ğ→G)'),
      findsOneWidget,
    );

    // Search and submit a wrong guess -> non-eliminating feedback appears.
    fixture.nextReceipt = {'accepted': true, 'correct': false, 'round': 1};
    await t.enterText(find.widgetWithText(TextField, 'Futbolcu ara'), 'Cris');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    await t.tap(find.text('Cristiano Ronaldo').last);
    await t.pump();
    expect(fixture.sentActions.last, {'action': 'answer', 'playerId': '8198', 'round': 1});
    expect(find.textContaining('Baş harfler kesişimle eşleşmiyor'), findsOneWidget);

    // Repeat player error -> clear Turkish feedback without leaving match.
    fixture.nextError = FirebaseFunctionsException(
      code: 'already-exists',
      message: 'Bu futbolcu önceki ellerde kullanıldı; başka bir isim dene.',
    );
    await t.enterText(find.widgetWithText(TextField, 'Futbolcu ara'), 'Jul');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    await t.tap(find.text('Julian Alvarez'));
    await t.pump();
    expect(find.textContaining('önceki ellerde kullanıldı'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reveal phase renders winner Linkball footballer card with club & time, and draw shows 2 examples',
      (t) async {
    final winFixture = _LetterDuelFixture(phase: 'reveal', myPicked: true, myLetter: 'A', opponentLetter: 'J');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: winFixture),
    );
    expect(find.byKey(const ValueKey('letter-duel-reveal-card')), findsOneWidget);
    expect(find.text('BU ELİ SEN ALDIN · +1'), findsOneWidget);
    expect(find.text('Julian Alvarez'), findsOneWidget);
    expect(find.text('Manchester City'), findsOneWidget);
    expect(find.text('3.4 sn'), findsOneWidget);
    expect(t.takeException(), isNull);

    final drawFixture = _LetterDuelFixture(
      phase: 'reveal',
      myPicked: true,
      myLetter: 'A',
      opponentLetter: 'J',
      drawReveal: true,
    );
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: drawFixture),
      dark: false,
      size: const Size(320, 640),
      textScale: 2.0,
    );
    expect(find.text('SÜRE DOLDU · BERABERE'), findsOneWidget);
    expect(find.text('Örnek cevaplar:'), findsOneWidget);
    expect(find.text('Arda Turan'), findsOneWidget);
    expect(find.text('Julian Alvarez'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('countdown VS banner, in-match emote picker, and victory overlay/stage integrate cleanly', (t) async {
    final cdFixture = _LetterDuelFixture(status: 'countdown', phase: 'countdown');
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: cdFixture),
    );
    expect(find.byType(MatchdayVsBanner), findsOneWidget);
    expect(find.byKey(const ValueKey('match-emote-btn')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('match-emote-btn')));
    await t.pump();
    expect(t.takeException(), isNull);

    final doneFixture = _LetterDuelFixture(status: 'finished', phase: 'reveal')..myScore = 3;
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: doneFixture),
    );
    expect(find.byType(MatchdayVictoryScene), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('victory-overlay-dismiss-btn')));
    await t.pump();
    expect(find.byType(MatchdayVictoryStageCard), findsOneWidget);
    expect(find.byKey(const ValueKey('letter-duel-recap')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('background poll keeps pick tiles interactive and does not overwrite pick', (t) async {
    final stalePoll = Completer<Map<String, dynamic>>();
    final fixture = _LetterDuelFixture(phase: 'pick')..pendingPoll = stalePoll;
    final staleSnapshot = fixture._snapshot();
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: fixture),
    );
    await t.pump(const Duration(seconds: 3));
    expect(fixture.pollCount, greaterThanOrEqualTo(1));
    await t.tap(find.byKey(const ValueKey('letter-tile-A')));
    await t.pumpAndSettle();
    expect(fixture.sentActions.last, {'action': 'pick', 'choice': 'A', 'round': 1});
    expect(find.byKey(const ValueKey('letter-duel-locked-banner')), findsOneWidget);
    // Completing stale poll must not unlock or revert picked letter.
    stalePoll.complete({'room': staleSnapshot, 'receipt': null});
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('letter-duel-locked-banner')), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('guess input blocked message updates to expired when isolated clock reaches 0s', (t) async {
    final fixture = _LetterDuelFixture(
      phase: 'guess',
      myPicked: true,
      myLetter: 'A',
      opponentReady: true,
      opponentLetter: 'J',
    )
      ..phaseDeadlineOverride = 10400 // 0.4s left from serverNow 10000
      ..pendingPoll = Completer<Map<String, dynamic>>();
    await _mount(
      t,
      PvpPage(mode: OnlinePlayMode.letterDuel, playKind: 'ranked', service: fixture),
    );
    expect(find.text('Bu elin süresi doldu'), findsNothing);
    // Advance real Stopwatch clock past 0.4s while keeping room snapshot unchanged.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Bu elin süresi doldu'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
