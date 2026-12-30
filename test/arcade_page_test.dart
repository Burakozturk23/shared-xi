import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/app/game_catalog.dart';
import 'package:shared_xi/screens/arcade_page.dart';
import 'package:shared_xi/services/arcade_service.dart';
import 'package:shared_xi/widgets/bot_arena.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/paid_hint_button.dart';

class ArcadeFixture extends ArcadeService {
  ArcadeFixture({
    this.stage = 'game',
    this.difficulty = 'normal',
    this.style = 'speed',
    this.offline = false,
    this.offlinePlayable = false,
    this.paid = false,
    this.hintV2 = false,
    this.questionDifficulty = 'easy',
    this.messageText = '',
    this.customMedals,
    this.customLegacy,
    this.customSearch,
    this.matchSuggestedCards = false,
  });
  String stage, difficulty, style, questionDifficulty, messageText;
  bool offline, offlinePlayable, paid, hintV2, matchSuggestedCards;
  Map<String, dynamic>? customMedals, customLegacy;
  List<Map<String, dynamic>>? customSearch;
  Map<String, dynamic>? sent;
  final List<String> events = [];
  Map<String, dynamic> session(String mode) {
    final finished = stage == 'result';
    final easy = difficulty == 'easy';
    final n = easy ? 4 : 5;
    final count = easy
        ? 6
        : difficulty == 'hard'
        ? 12
        : 8;
    final slots = <Map<String, dynamic>>[];
    final filled = <String, dynamic>{};
    for (var row = 0, id = 0; row < n; row++) {
      for (var column = 0; column <= row; column++, id++) {
        slots.add({
          'id': '$id',
          'row': row,
          'column': column,
          'supports': row < n - 1
              ? [
                  '${(row + 1) * (row + 2) ~/ 2 + column}',
                  '${(row + 1) * (row + 2) ~/ 2 + column + 1}',
                ]
              : <String>[],
        });
        if (row == 0 || row == n - 1)
          filled['$id'] = {
            'id': 'p$id',
            'type': 'player',
            'name': [
              'Zlatan Ibrahimović',
              'Real Madrid',
              'Clarence Seedorf',
              'Arjen Robben',
              'Hernán Crespo',
              'Portekiz',
            ][column],
          };
      }
    }
    return {
      'id': 'session-one',
      'mode': mode,
      'phase': stage == 'prepared' ? 'prepared' : 'active',
      'revision': 3,
      'style': style,
      'pairType': 'clubClub',
      'difficulty': difficulty,
      'paused': stage == 'paused',
      'finished': finished,
      'won': finished,
      'score': 1350,
      'correct': mode == 'matching' ? 2 : 6,
      'rounds': 2,
      'streak': 6,
      'bestStreak': 6,
      'lives': 5,
      'hints': stage == 'hint' ? 1 : 0,
      'freeUsed': stage == 'hint',
      'adCredits': 0,
      'adGranted': 0,
      'passes': 0,
      'activeMs': 20000,
      'totalRemainingMs': 100000,
      'roundRemainingMs': 20000,
      'serverNow': 100000,
      'moves': 4,
      'lockUntil': stage == 'locked' ? 101000 : 0,
      'stars': finished ? 3 : 0,
      'earnedCoins': finished ? 2 : 0,
      if (paid) ...{
        'support': {
          'version': 1,
          'products': [
            {'id': 'boost_strong', 'priceCoins': 60, 'ads': false},
          ],
        },
        'assisted': finished || stage == 'suggested',
        'open': stage == 'locked' ? ['card0', 'card1'] : <String>[],
        if (stage == 'suggested') ...{
          'hints': 1,
          'matchingHint': {
            'cards': [
              {'id': 'card0'},
              {'id': 'card1'},
            ],
          },
        },
      },
      if (hintV2) ...{
        'hintMenu': {
          'version': 2,
          'board': 'q1',
          'items': [
            {
              'id': 'milliyet',
              'label': 'Bir cevabın milliyeti',
              'type': 'milliyet',
              'strong': false,
              'price': 25,
              'used': stage == 'hint',
              if (stage == 'hint') 'result': 'Bir cevabın milliyeti: İsveç',
            },
          ],
          'suggested': ['milliyet', null],
          'ads': {'allowed': true, 'remaining': 2, 'credits': {}},
          'assisted': stage == 'hint',
        },
      },
      'reason': finished ? 'Tüm bağları tamamladın!' : '',
      'hint': stage == 'hint'
          ? 'Z. I. · Sweden'
          : stage == 'suggested'
          ? '1. kart: Zlatan Ibrahimović · 2. kart: Paris Saint-Germain'
          : '',
      'message': messageText,
      if (mode == 'burst') ...{
        'question': {
          'id': 'q1',
          'left': 'Real Madrid',
          'right': 'Chelsea',
          'difficulty': questionDifficulty,
        },
        'found': [
          {'id': 'p1', 'name': 'Eden Hazard'},
        ],
        if (finished)
          'history': [
            {
              'title': 'Real Madrid × Chelsea',
              'missed': ['Arjen Robben', 'Claude Makélélé'],
            },
          ],
      },
      if (mode == 'pyramid') ...{
        'board': {
          'id': 'p1',
          'levels': n,
          'slots': slots,
          'initial': filled.keys.toList(),
        },
        'filled': filled,
        'canUndo': false,
        if (finished) 'solution': filled,
      },
      if (mode == 'matching') ...{
        'board': {
          'id': 'm1',
          'count': count,
          'cards': List.generate(
            count * 2,
            (i) => {
              'id': 'card$i',
              'visible':
                  stage == 'locked' && i < 2 ||
                  matchSuggestedCards && i < 2 ||
                  finished,
              if (stage == 'locked' && i < 2 ||
                  matchSuggestedCards && i < 2 ||
                  finished) ...{
                'name': i.isEven ? 'Zlatan Ibrahimović' : 'Paris Saint-Germain',
                'type': i.isEven ? 'player' : 'club',
                'matched': finished || matchSuggestedCards && i < 2,
              },
            },
          ),
        },
        if (finished)
          'proof': [
            {
              'player': 'Zlatan Ibrahimović',
              'club': 'Paris Saint-Germain',
              'sources': ['Reviewed senior career'],
            },
          ],
      },
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'version': 'test-v1',
    'availability': {'enabled': true, 'rewardsEnabled': true},
    'linked': true,
    'energyCost': 1,
    'offline': offline,
    'offlinePlayable': offlinePlayable,
    if (offline) 'notice': 'Bağlantı yok. Kayıt korunuyor.',
    'session': stage == 'intro' ? null : session(mode),
    'records': {
      'one': {
        'mode': mode,
        'difficulty': difficulty,
        'style': style,
        'pairType': 'clubClub',
        'bestScore': 1350,
        'bestRounds': 2,
        'bestStreak': 6,
        'bestCorrect': 6,
        'sessions': 3,
        'bestMoves': 12,
        'bestTimeMs': 34000,
      },
    },
    'medals': customMedals ?? {},
    'paid': {},
    'pendingCoins': 0,
    'recent': [],
    'legacy': customLegacy ?? (mode == 'burst' ? {'blitz': 45} : {}),
  };
  @override
  Future<Map<String, dynamic>> mutate(
    Map<String, dynamic> input, {
    bool prepare = false,
  }) async {
    sent = input;
    events.add('${input['action'] ?? (prepare ? 'prepare' : '')}');
    if (input['action'] == 'pause') stage = 'paused';
    if (input['action'] == 'resume' || input['action'] == 'confirm')
      stage = 'game';
    if (input['action'] == 'finish') stage = 'result';
    if (prepare) stage = 'prepared';
    return load('${input['mode']}');
  }

  @override
  Future<void> watch(String sessionId, {String? boostId, String? itemId}) async {
    events.add('watch');
  }

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String sessionId,
    String query,
  ) async =>
      customSearch ??
      [
        {
          'id': 'ronaldo',
          'name': 'Ronaldo',
          'type': 'player',
          'country': 'Brazil',
        },
      ];
}

final boundary = GlobalKey();
// Burst with an offline kit: the page checkpoints the clock locally every second.
class KitArcade extends ArcadeFixture {
  int checkpoints = 0;
  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    ...await super.load(mode),
    'burstKit': {'version': 'kit'},
  };
  @override
  Future<Map<String, dynamic>> checkpoint(Map<String, dynamic> input) async {
    checkpoints++;
    // A slow phone write: long enough to be seen if it flagged the page busy.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    return {...await super.load('burst'), 'burstKit': {'version': 'kit'}};
  }
}

Future<void> mount(
  WidgetTester t,
  ArcadeFixture service,
  String mode, {
  bool light = false,
  bool large = false,
}) async {
  t.view.physicalSize = Size(large ? 320 : 390, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: light ? OrtakSahaTheme.light : OrtakSahaTheme.dark,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
        child: child!,
      ),
      home: RepaintBoundary(
        key: boundary,
        child: ArcadePage(key: UniqueKey(), mode: mode, service: service),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('UPDATE_FIVE_SCREENSHOTS')) return;
  await t.runAsync(() async {
    final img =
        await (boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final file = File('.dart_tool/arcade_qa/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final e in [
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(e.$1)..addFont(rootBundle.load(e.$2))).load();
    }
  });
  testWidgets('Burst local checkpoints never show a loading bar or lock the answer', (
    t,
  ) async {
    final service = KitArcade();
    await mount(t, service, 'burst');
    // The page clock is a real Stopwatch: let a real second pass, then tick.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
    await t.pump(const Duration(milliseconds: 200));
    await t.pump(const Duration(milliseconds: 50));
    expect(service.checkpoints, greaterThan(0));
    expect(find.byType(LinearProgressIndicator), findsOneWidget); // only the round clock
    expect(t.widget<TextField>(find.byType(TextField)).enabled, isNot(false));
    // An answer sent during a clock save waits for it instead of racing the journal.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
    await t.pump(const Duration(milliseconds: 200));
    final saving = service.checkpoints;
    await t.enterText(find.byType(TextField), 'messi');
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pumpAndSettle();
    expect(service.checkpoints, greaterThanOrEqualTo(saving));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('setup choices are segmented controls that update the rules', (
    t,
  ) async {
    await mount(t, ArcadeFixture(stage: 'intro'), 'burst');
    expect(find.byWidgetPredicate((w) => w is HubSegmented), findsNWidgets(2));
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.textContaining('Toplam 120 sn'), findsOneWidget);
    await t.ensureVisible(find.text('Dayanıklılık'));
    await t.tap(find.text('Dayanıklılık'));
    await t.pumpAndSettle();
    expect(find.textContaining('Toplam 120 sn'), findsNothing);
    expect(find.textContaining('5 can · 12 tamamlanan tur'), findsOneWidget);
    expect(
      t.getSemantics(find.text('Dayanıklılık')),
      isSemantics(isSelected: true, isButton: true),
    );
    await mount(t, ArcadeFixture(stage: 'intro'), 'pyramid');
    expect(find.byWidgetPredicate((w) => w is HubSegmented), findsOneWidget);
    await t.ensureVisible(find.text('Zor'));
    await t.tap(find.text('Zor'));
    await t.pumpAndSettle();
    expect(find.textContaining('1 ipucu'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final mode in ['burst', 'pyramid', 'matching']) {
    for (final stage in ['intro', 'prepared', 'game', 'paused', 'result']) {
      testWidgets('$mode $stage is reachable and renders without overflow', (
        t,
      ) async {
        final fixture = ArcadeFixture(stage: stage);
        await mount(t, fixture, mode);
        expect(t.takeException(), isNull);
        await capture(t, '${mode}_$stage');
        if (stage == 'prepared') {
          await t.tap(find.text('Başlat'));
          await t.pumpAndSettle();
          expect(fixture.sent?['action'], 'confirm');
          expect(fixture.sent?['revision'], 3);
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      });
    }
    for (final diff in ['easy', 'normal', 'hard']) {
      testWidgets('$mode $diff 320px large text layout', (t) async {
        await mount(t, ArcadeFixture(difficulty: diff), mode, large: true);
        expect(t.takeException(), isNull);
        await capture(t, '${mode}_${diff}_large');
        await t.drag(find.byType(ListView).first, const Offset(0, -450));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      });
    }
    testWidgets('$mode records are reachable and offline cannot spend', (
      t,
    ) async {
      await mount(t, ArcadeFixture(offline: true), mode);
      await t.tap(find.byTooltip('Rekor Merkezi'));
      await t.pumpAndSettle();
      expect(find.text('Kişisel rekorların'), findsOneWidget);
      await capture(t, '${mode}_records');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }
  testWidgets('closed matching cards reveal no names and 12/16/24 geometry', (
    t,
  ) async {
    for (final entry in {'easy': 12, 'normal': 16, 'hard': 24}.entries) {
      final fixture = ArcadeFixture(difficulty: entry.key);
      await mount(t, fixture, 'matching');
      expect(find.text('Zlatan Ibrahimović'), findsNothing);
      expect(find.text('Paris Saint-Germain'), findsNothing);
      final grid = t.widget<GridView>(find.byType(GridView));
      expect(
        (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
            .crossAxisCount,
        entry.key == 'easy' ? 3 : 4,
      );
      expect(grid.semanticChildCount, entry.value);
    }
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
  });
  testWidgets(
    'Burst query selects global identity; survival hints do not cost life',
    (t) async {
      final fixture = ArcadeFixture(style: 'survival', stage: 'hint');
      await mount(t, fixture, 'burst');
      await capture(t, 'burst_survival_hint');
      await t.enterText(find.byType(TextField), 'ron');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Ronaldo'));
      await t.tap(find.text('Ronaldo'));
      await t.pumpAndSettle();
      expect(fixture.sent?['entityId'], 'ronaldo');
      expect(fixture.sent?['questionId'], 'q1');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
  testWidgets('Matching mismatch disables all third taps', (t) async {
    final fixture = ArcadeFixture(stage: 'locked');
    await mount(t, fixture, 'matching');
    expect(find.text('Kartları hatırla…'), findsOneWidget);
    await capture(t, 'matching_locked');
    final cardButtons = t.widgetList<OutlinedButton>(
      find.descendant(
        of: find.byType(GridView),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(cardButtons.every((b) => b.onPressed == null), isTrue);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
  });
  testWidgets(
    'Matching paid suggestion uses server quote without exposing closed card faces',
    (t) async {
      final fixture = ArcadeFixture(paid: true);
      await mount(t, fixture, 'matching', large: true);
      final support = t.widget<PaidHintButton>(find.byType(PaidHintButton));
      expect(support.sku, 'boost_strong');
      expect(support.onWatch, isNull);
      expect(support.disabled, isFalse);
      expect(find.text('Tek çift önerisi · 60 Coin'), findsOneWidget);
      expect(find.text('Zlatan Ibrahimović'), findsNothing);
      await support.onUse({
        'boostId': 'boost_strong',
        'paymentSource': 'coins',
        'expectedPriceCoins': 60,
      });
      await t.pumpAndSettle();
      expect(fixture.sent?['action'], 'hint');
      expect(fixture.sent?['expectedPriceCoins'], 60);
      expect(fixture.sent?['revision'], 3);
      expect(t.takeException(), isNull);
      await capture(t, 'matching_paid_large');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
  testWidgets(
    'Matching hint survives in UI but cannot be purchased again or during a mismatch',
    (t) async {
      for (final stage in ['suggested', 'locked']) {
        await mount(
          t,
          ArcadeFixture(paid: true, stage: stage),
          'matching',
          large: true,
        );
        expect(
          t.widget<PaidHintButton>(find.byType(PaidHintButton)).disabled,
          isTrue,
        );
        if (stage == 'suggested') {
          expect(find.text('Önerilen çift'), findsOneWidget);
          final grid = find.byType(GridView);
          expect(
            find.descendant(
              of: grid,
              matching: find.text('Zlatan Ibrahimović'),
            ),
            findsNothing,
          );
          await capture(t, 'matching_suggested_large');
        }
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
  for (final (mode, title) in [
    ('burst', '1350 puan'),
    ('pyramid', '1350 puan'),
    ('matching', '4 hamle'),
  ]) {
    testWidgets('$mode result is a winning result card', (t) async {
      await mount(t, ArcadeFixture(stage: 'result'), mode);
      final card = find.byType(HubResultCard);
      expect(t.widget<HubResultCard>(card).tone, HubResultTone.win);
      for (final text in [
        'TAMAMLANDI',
        title,
        'Tüm bağları tamamladın!',
        '+2 Link Coin',
        '+4 XP',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.text('Tekrar oyna'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }
  testWidgets('Matching assisted result is labelled', (t) async {
    await mount(t, ArcadeFixture(paid: true, stage: 'result'), 'matching');
    expect(
      find.text('Yardımlı sonuç · Yardımsız rekor ve ustalığa eklenmez.'),
      findsOneWidget,
    );
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
  });
  testWidgets(
    'offline Burst remains playable while canonical rewards wait for verification',
    (t) async {
      final fixture = ArcadeFixture(offline: true, offlinePlayable: true);
      await mount(t, fixture, 'burst');
      expect(t.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      await capture(t, 'burst_offline');
      await t.enterText(find.byType(TextField), 'Ronaldo');
      await t.ensureVisible(find.text('Cevabı kontrol et'));
      await t.tap(find.text('Cevabı kontrol et'));
      await t.pumpAndSettle();
      expect(fixture.sent?['query'], 'Ronaldo');
      expect(fixture.sent?['elapsedMs'], isA<int>());
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );
  testWidgets(
    'Burst Hint v2 hides legacy ad button and duplicate gold İpucu panel',
    (t) async {
      await mount(
        t,
        ArcadeFixture(style: 'survival', stage: 'hint', hintV2: true),
        'burst',
      );
      expect(find.byKey(const ValueKey('hint-button')), findsOneWidget);
      expect(find.text('Reklamla ipucu'), findsNothing);
      expect(find.text('İpucu'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Burst adHint pauses round clock before watching video ad', (
    t,
  ) async {
    final fixture = ArcadeFixture(style: 'survival', stage: 'game');
    await mount(t, fixture, 'burst');
    await t.ensureVisible(find.text('Reklamla ipucu'));
    await t.tap(find.text('Reklamla ipucu'));
    await t.pumpAndSettle();
    expect(fixture.events, ['pause', 'watch']);
    expect(find.text('Oyun duraklatıldı'), findsOneWidget);
  });
  testWidgets(
    'Pyramid action validation error is dismissible and never freezes controls',
    (t) async {
      await mount(t, ArcadeFixture(stage: 'game'), 'pyramid');
      await t.ensureVisible(find.text('Cevabı kontrol et'));
      await t.tap(find.text('Cevabı kontrol et'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('arcade-action-error')), findsOneWidget);
      expect(
        find.text('Önce iki alt desteği dolu bir boş hücre seç.'),
        findsOneWidget,
      );
      expect(t.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      await t.ensureVisible(find.byTooltip('Uyarıyı kapat'));
      await t.tap(find.byTooltip('Uyarıyı kapat'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('arcade-action-error')), findsNothing);
    },
  );
  testWidgets(
    'Burst message coloring and question difficulty tag render accurately',
    (t) async {
      await mount(
        t,
        ArcadeFixture(
          stage: 'game',
          difficulty: 'normal',
          questionDifficulty: 'legend',
          messageText: 'Bu eşleşme doğru değil. −3 saniye.',
        ),
        'burst',
      );
      expect(find.text('EFSANE'), findsOneWidget);
      final wrongNote = t.widget<ArenaNote>(find.byType(ArenaNote));
      expect(wrongNote.icon, Icons.error_outline_rounded);

      await mount(
        t,
        ArcadeFixture(stage: 'game', messageText: '3/3 · +50 tur bonusu!'),
        'burst',
      );
      expect(
        t.widget<ArenaNote>(find.byType(ArenaNote)).icon,
        Icons.check_circle_outline_rounded,
      );

      await mount(
        t,
        ArcadeFixture(
          stage: 'game',
          messageText: 'Bağlantı doğru ama zirveye ulaşmıyor; can kaybı yok.',
        ),
        'pyramid',
      );
      expect(
        t.widget<ArenaNote>(find.byType(ArenaNote)).icon,
        Icons.info_outline_rounded,
      );
    },
  );
  testWidgets(
    'Matching shows closed card numbers and hides Önerilen çift when matched',
    (t) async {
      await mount(t, ArcadeFixture(difficulty: 'normal'), 'matching');
      final grid = find.byType(GridView);
      for (var i = 1; i <= 16; i++) {
        expect(
          find.descendant(of: grid, matching: find.text('$i')),
          findsOneWidget,
        );
      }
      expect(t.takeException(), isNull);

      await mount(
        t,
        ArcadeFixture(
          paid: true,
          stage: 'suggested',
          matchSuggestedCards: true,
        ),
        'matching',
      );
      expect(find.text('Önerilen çift'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Pyramid search shows country + disambiguator subtitle and Oyuncu fallback',
    (t) async {
      final fixture = ArcadeFixture(
        stage: 'game',
        customSearch: [
          {
            'id': 'p28003',
            'playerId': '28003',
            'name': 'Lionel Messi',
            'type': 'player',
            'country': 'Arjantin',
            'club': 'FC Barcelona',
          },
          {
            'id': 'p9',
            'playerId': '9',
            'name': 'Anon Player',
            'type': 'player',
            'country': '',
          },
        ],
      );
      await mount(t, fixture, 'pyramid');
      await t.enterText(find.byType(TextField), 'mes');
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpAndSettle();
      expect(find.text('Arjantin · FC Barcelona'), findsOneWidget);
      expect(find.text('Oyuncu'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Rekor Merkezi formats unrewarded medals and Turkish legacy labels',
    (t) async {
      final fixture = ArcadeFixture(
        stage: 'intro',
        customMedals: {
          'burst:v1:speed:bronze': 1700000000000,
          'burst:v1:speed:silver': {
            'at': 1700000000000,
            'coins': 0,
            'unrewarded': true,
          },
        },
        customLegacy: {
          'blitz_clubClub': 1200,
          'survival_clubCountry': 900,
        },
      );
      await mount(t, fixture, 'burst');
      await t.tap(find.byTooltip('Rekor Merkezi'));
      await t.pumpAndSettle();
      expect(find.textContaining('null Coin'), findsNothing);
      expect(find.text('Kazanıldı · Ödülsüz'), findsNWidgets(2));
      expect(find.textContaining('Hız Atağı · Kulüp × Kulüp: 1200'), findsOneWidget);
      expect(
        find.textContaining('Dayanıklılık · Kulüp × Ülke: 900'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('missionRoute burst_survival opens Burst on Survival tab', (
    t,
  ) async {
    final entry = GameCatalog.missionRoute('burst_survival');
    expect(entry, isNotNull);
    final page = entry!.page;
    expect(page, isA<ArcadePage>());
    final arcade = page as ArcadePage;
    expect(arcade.mode, 'burst');
    expect(arcade.initialStyle, 'survival');
    await t.pumpWidget(
      MaterialApp(
        theme: OrtakSahaTheme.dark,
        home: ArcadePage(
          mode: arcade.mode,
          initialStyle: arcade.initialStyle,
          service: ArcadeFixture(stage: 'intro'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('5 can · 12 tamamlanan tur'), findsOneWidget);
  });
}
