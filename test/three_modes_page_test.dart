import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/screens/three_modes_page.dart';
import 'package:shared_xi/services/three_modes_service.dart';
import 'package:shared_xi/theme/app_theme.dart';
import 'package:shared_xi/widgets/hub_ui.dart';

class FakeModes extends ThreeModesService {
  FakeModes(this.mode, {this.active = false});
  final String mode;
  bool active;
  String? searched;
  Map<String, dynamic>? lastMutation;
  final List<String> positions = [
    'FWD',
    'FWD',
    'FWD',
    'MID',
    'MID',
    'MID',
    'DEF',
    'DEF',
    'DEF',
    'DEF',
    'GK',
  ];
  Map<String, dynamic> get session => {
    'id': 'test-run',
    'mode': mode,
    'entry': 'random',
    'targetId': 'A',
    'title': mode == 'squad_vault' ? 'Gizli kulüp' : 'A harfi',
    'formation': '433',
    'formations': ['433', '442', '352', '4231', '451'],
    'revision': 0,
    'finished': false,
    'score': 0,
    'wrong': 0,
    'hints': [],
    'freeHint': true,
    'adCredits': 0,
    'adRemaining': 2,
    'remaining': 5,
    'stars': 5,
    'coverage': 'Doğrulanamayan bağlar yanlış sayılmaz.',
    'historyNote': 'Farklı dönemlerin kadrosu; aynı sezon değildir.',
    'slots': List.generate(
      11,
      (i) => {
        'slot': i,
        'position': positions[i],
        'player': null,
        'country': mode == 'squad_vault' && i < 3
            ? ['Brazil', 'England', 'France'][i]
            : null,
      },
    ),
  };
  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'version': 'test',
    'mode': mode,
    'session': active ? session : null,
    'linked': true,
    'dailyUsed': false,
    'leagueSnapshot': 'test',
    if (mode == 'letter11')
      'passport': [
        {'at': 5, 'coins': 20, 'xp': 40, 'claimed': false},
      ],
    'entries': [
      {
        'id': 'A',
        'name': mode == 'squad_vault' ? 'Kilitli kasa' : 'A',
        'formations': ['433', '442'],
        'count': 120,
        'league': 'Premier League',
        'record': null,
      },
    ],
  };
  @override
  Future<Map<String, dynamic>> mutate(
    String name,
    Map<String, dynamic> input,
  ) async {
    lastMutation = input;
    active = true;
    return {'session': session};
  }

  @override
  Future<Map<String, dynamic>> search(Map<String, dynamic> input) async {
    searched = '${input['query']}';
    return {
      'results': [
        {
          'id': 1,
          'name': mode == 'squad_vault' ? 'Arsenal' : 'Lionel Messi',
          'country': 'Argentina',
          'position': 'FWD',
          'league': 'Premier League',
        },
      ],
    };
  }

  @override
  Future<void> watchHint(
    String mode,
    String sessionId, {
    String? boostId,
    String? itemId,
  }) async {}
}

/// A finished run whose result earned the Altın medal and rewards.
class FinishedModes extends FakeModes {
  FinishedModes(super.mode) : super(active: true);
  @override
  Map<String, dynamic> get session => {
    ...super.session,
    'finished': true,
    'won': true,
    'result': {
      'score': mode == 'squad_vault' ? 4 : 11,
      'newMedals': mode == 'squad_vault' ? [] : ['3'],
      'coins': 10,
      'xp': 20,
    },
  };
}

/// A vault opened on the last guess after hints: won, zero stars.
class ZeroStarVault extends FinishedModes {
  ZeroStarVault() : super('squad_vault');
  @override
  Map<String, dynamic> get session => {
    ...super.session,
    'stars': 0,
    'remaining': 0,
    'result': {'score': 0, 'newMedals': [], 'coins': 0, 'xp': 0},
  };
}

final boundary = GlobalKey();
Future<void> open(
  WidgetTester t,
  FakeModes f, {
  double width = 390,
  double scale = 1,
  bool light = false,
}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: RepaintBoundary(
        key: boundary,
        child: ThreeModesPage(mode: f.mode, service: f),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('UPDATE_FIVE_SCREENSHOTS')) return;
  await t.runAsync(() async {
    final image =
        await (boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('.dart_tool/three_modes_qa/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final emoji = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
    if (emoji.existsSync()) {
      await (FontLoader('Noto Color Emoji')
            ..addFont(emoji.readAsBytes().then((b) => ByteData.sublistView(b))))
          .load();
    }
    for (final entry in [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(entry.$1)..addFont(rootBundle.load(entry.$2))).load();
    }
  });
  for (final (mode, unit) in [('letter11', 'harf'), ('squad_vault', 'kasa')]) {
    testWidgets('$mode landing shows a collection tile and labelled choices', (
      t,
    ) async {
      await open(t, FakeModes(mode));
      expect(find.text('KOLEKSİYON'), findsOneWidget);
      expect(find.text('0 / 1'), findsOneWidget);
      expect(find.text('$unit tamamlandı'), findsOneWidget);
      final segmented = find.byWidgetPredicate((w) => w is HubSegmented);
      // Both modes pick a difficulty; only Harf 11 picks a formation.
      expect(segmented, findsOneWidget);
      expect(find.text('ZORLUK'), findsOneWidget);
      if (mode == 'squad_vault') {
        expect(find.text('FORMASYON'), findsNothing);
      } else {
        expect(find.text('FORMASYON'), findsOneWidget);
        await t.ensureVisible(find.text('Kolay'));
        await t.tap(find.text('Kolay'));
        await t.pumpAndSettle();
        expect(
          t.getSemantics(find.text('Kolay')),
          isSemantics(isSelected: true, isButton: true),
        );
      }
      expect(t.takeException(), isNull);
    });
  }
  for (final (mode, title, subtitle) in [
    ('letter11', '11/11 kadro', 'Yeni madalya: Altın'),
    ('squad_vault', '4 yıldız', null),
  ]) {
    testWidgets('$mode finished run shows a result card', (t) async {
      await open(t, FinishedModes(mode));
      await t.scrollUntilVisible(
        find.byType(HubResultCard),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      final card = find.byType(HubResultCard);
      expect(
        t.widget<HubResultCard>(card).tone,
        mode == 'squad_vault' ? HubResultTone.good : HubResultTone.gold,
      );
      for (final text in [
        'OYUN TAMAMLANDI',
        title,
        ?subtitle,
        '+10 Link Coin',
        '+20 XP',
      ]) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      await capture(t, '${mode}_result');
      expect(t.takeException(), isNull);
    });
  }
  for (final mode in ['letter11', 'squad_vault']) {
    testWidgets(
      '$mode landing and resumed pitch render in both themes and large type',
      (t) async {
        for (final light in [false, true]) {
          final fake = FakeModes(mode);
          await open(t, fake, light: light);
          await capture(t, '${mode}_${light ? 'light' : 'dark'}_home');
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
          await open(t, FakeModes(mode, active: true), light: light);
          await capture(t, '${mode}_${light ? 'light' : 'dark'}_pitch');
          expect(t.takeException(), isNull);
          await t.pumpWidget(const SizedBox());
        }
        await open(t, FakeModes(mode, active: true), width: 320, scale: 2);
        await t.drag(find.byType(ListView).first, const Offset(0, -700));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
    );
  }
  test("vault share card never names today's club", () {
    final daily = vaultShare({
      'entry': 'daily',
      'day': '2026-10-31',
      'title': 'Galatasaray',
      'won': true,
      'stars': 3,
      'remaining': 3,
      'hints': [
        {'kind': 'flag'},
      ],
    });
    expect(daily, contains('Günün kasası · 31.10.2026'));
    expect(daily, contains('⭐⭐⭐☆☆ · 2/5 tahmin'));
    expect(daily, contains('💡 1 ipucu'));
    expect(daily, isNot(contains('Galatasaray')));
    final lost = vaultShare({
      'entry': 'random',
      'title': 'Galatasaray',
      'won': false,
      'stars': 0,
      'remaining': 0,
      'hints': [],
    });
    expect(lost, contains('Galatasaray'));
    expect(lost, contains('🔒 Kasa açılmadı · 5/5 tahmin'));
  });
  testWidgets('a vault opened with no stars left explains the missing reward', (
    t,
  ) async {
    await open(t, ZeroStarVault());
    final note = find.text(
      'Kasayı açtın ama yıldızın kalmadı; ödül için en az 1 yıldız gerekir.',
    );
    await t.scrollUntilVisible(
      note,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(note, findsOneWidget);
    await t.scrollUntilVisible(
      find.text('Paylaş'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Paylaş'), findsOneWidget);
  });
  test('letter share card shows the score, never the players', () {
    final text = letterShare({
      'title': 'K harfi',
      'entry': 'daily',
      'day': '2026-10-31',
      'score': 9,
      'wrong': 2,
      'hints': [
        {'kind': 'shape'},
      ],
    });
    expect(text, contains('Linkball · Harf 11 · K'));
    expect(text, contains('Günün harfi · 31.10.2026'));
    expect(text, contains('🟩🟩🟩🟩🟩🟩🟩🟩🟩⬜⬜ 9/11'));
    expect(text, contains('2 yanlış · 1 ipucu'));
  });
  testWidgets('Harf Pasaportu shows progress and the next reward', (t) async {
    await open(t, FakeModes('letter11'));
    final tile = find.text('Harf Pasaportu');
    await t.scrollUntilVisible(
      tile,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(tile);
    await t.pumpAndSettle();
    await t.tap(tile);
    await t.pumpAndSettle();
    final next = find.text('Sıradaki ödül 5 harfte: +20 coin, +40 XP');
    await t.scrollUntilVisible(
      next,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('0 / 1 harf tamamlandı'), findsOneWidget);
    expect(next, findsOneWidget);
  });
  testWidgets(
    'search keeps unrelated known players visible and validates only selected identity',
    (t) async {
      final fake = FakeModes('letter11', active: true);
      await open(t, fake);
      await t.scrollUntilVisible(
        find.byType(TextField),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(find.byType(TextField), 'Messi');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      expect(fake.searched, 'Messi');
      await t.ensureVisible(find.text('Lionel Messi'));
      await t.tap(find.text('Lionel Messi'));
      await t.pumpAndSettle();
      expect(fake.lastMutation!['action'], 'place');
      expect(fake.lastMutation!['playerId'], 1);
      expect(fake.lastMutation!['slot'], 0);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'daily entry and vault guess use the same persisted server contract',
    (t) async {
      final fake = FakeModes('letter11');
      await open(t, fake);
      final daily = find.text('Günün harfi · Ücretsiz');
      await t.scrollUntilVisible(
        daily,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(daily);
      await t.pumpAndSettle();
      await t.tap(daily);
      await t.pumpAndSettle();
      expect(fake.lastMutation!['entry'], 'daily');
      // Today's letter lands on the slot-machine reel first.
      expect(find.text('GÜNÜN HARFİ'), findsOneWidget);
      expect(find.text('A harfi'), findsWidgets);
      await t.tap(find.text('Kadroyu kur'));
      await t.pumpAndSettle();
      expect(find.text('GÜNÜN HARFİ'), findsNothing);
      await t.pumpWidget(const SizedBox());
      final vault = FakeModes('squad_vault', active: true);
      await open(t, vault);
      await t.scrollUntilVisible(
        find.byType(TextField),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(find.byType(TextField), 'Arsenal');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.ensureVisible(find.widgetWithText(ListTile, 'Arsenal'));
      await t.tap(find.widgetWithText(ListTile, 'Arsenal'));
      await t.pumpAndSettle();
      expect(vault.lastMutation!['action'], 'guess');
      expect(vault.lastMutation!['clubId'], 1);
    },
  );

  testWidgets(
    'Harf 11 wrong place keeps selected slot; correct place advances to next empty slot after current',
    (t) async {
      final f = _StatefulLetterModes();
      await open(t, f);
      // Select slot 3 (first MID slot).
      await t.tap(find.text('Orta saha').first);
      await t.pumpAndSettle();
      // First attempt is wrong: wrong increments, slot stays at 3.
      f.nextWrong = true;
      await t.scrollUntilVisible(
        find.byType(TextField),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.enterText(find.byType(TextField), 'Messi');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Lionel Messi'));
      await t.tap(find.text('Lionel Messi'));
      await t.pumpAndSettle();
      expect(f.sentSlots, [3]);

      // Second attempt is also sent to slot 3 (did not jump back to 0).
      f.nextWrong = false;
      await t.enterText(find.byType(TextField), 'Messi');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Lionel Messi'));
      await t.tap(find.text('Lionel Messi'));
      await t.pumpAndSettle();
      expect(f.sentSlots, [3, 3]);

      // After slot 3 is filled, a third placement advances to slot 4 (not 0).
      await t.enterText(find.byType(TextField), 'Messi');
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpAndSettle();
      final resultTile = find.widgetWithText(ListTile, 'Lionel Messi');
      await t.ensureVisible(resultTile);
      await t.tap(resultTile);
      await t.pumpAndSettle();
      expect(f.sentSlots, [3, 3, 4]);

      // Select filled slot 3 again: hint button must be disabled with helper note.
      await t.drag(find.byType(ListView).first, const Offset(0, 700));
      await t.pumpAndSettle();
      await t.tap(find.text('Lionel Messi').first);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('İpucu için boş bir mevki seç'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('İpucu için boş bir mevki seç'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('hint-button')))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'collection rows and detail sheet show bestAssisted and hide empty bestFormation',
    (t) async {
      await open(t, _AssistedRecordModes('squad_vault'));
      final vaultArchive = find.text('Kasa arşivi ve ligler');
      await t.scrollUntilVisible(
        vaultArchive,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(vaultArchive);
      await t.pumpAndSettle();
      await t.tap(vaultArchive);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Kilitli kasa'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Yardımlı: 3★ · Temiz rekor yok'), findsOneWidget);
      await t.ensureVisible(find.text('Kilitli kasa'));
      await t.tap(find.text('Kilitli kasa'));
      await t.pumpAndSettle();
      expect(find.text('Yardımlı: 3★ · Temiz rekor yok'), findsWidgets);
      expect(find.text(''), findsNothing);
      await t.pumpWidget(const SizedBox());

      await open(t, _AssistedRecordModes('letter11'));
      final letterArchive = find.text('Harf Pasaportu');
      await t.scrollUntilVisible(
        letterArchive,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.ensureVisible(letterArchive);
      await t.pumpAndSettle();
      await t.tap(letterArchive);
      await t.pumpAndSettle();
      final assistedLetter = find.textContaining('Yardımlı: 9/11 · Temiz rekor yok');
      await t.scrollUntilVisible(
        assistedLetter,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(assistedLetter, findsOneWidget);
      await t.ensureVisible(assistedLetter);
      await t.tap(assistedLetter);
      await t.pumpAndSettle();
      expect(find.text('Yardımlı: 9/11 · Temiz rekor yok'), findsWidgets);
    },
  );
}

class _StatefulLetterModes extends FakeModes {
  _StatefulLetterModes() : super('letter11', active: true);
  bool nextWrong = false;
  int _score = 0;
  int _wrong = 0;
  int _rev = 0;
  final Set<int> _filled = {};
  final List<int> sentSlots = [];

  @override
  Map<String, dynamic> get session => {
    ...super.session,
    'revision': _rev,
    'score': _score,
    'wrong': _wrong,
    'hintMenu': {
      'version': 2,
      'board': 'b1',
      'items': [
        {
          'id': 'milliyet',
          'label': 'Milliyet',
          'type': 'milliyet',
          'strong': false,
          'price': 25,
          'used': false,
          'result': null,
        },
      ],
      'suggested': ['milliyet', null],
      'ads': {'allowed': true, 'remaining': 1, 'credits': {}},
      'assisted': false,
    },
    'slots': List.generate(
      11,
      (i) => {
        'slot': i,
        'position': positions[i],
        'player': _filled.contains(i)
            ? {'id': 1, 'name': 'Lionel Messi', 'country': 'Argentina'}
            : null,
        'country': null,
      },
    ),
  };

  @override
  Future<Map<String, dynamic>> mutate(
    String name,
    Map<String, dynamic> input,
  ) async {
    lastMutation = input;
    if (input['action'] == 'place') {
      final slot = (input['slot'] as num).toInt();
      sentSlots.add(slot);
      _rev++;
      if (nextWrong) {
        _wrong++;
      } else {
        _score++;
        _filled.add(slot);
      }
    }
    return {'session': session};
  }
}

class _AssistedRecordModes extends FakeModes {
  _AssistedRecordModes(super.mode);

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    ...await super.load(mode),
    'entries': [
      {
        'id': 'A',
        'name': mode == 'squad_vault' ? 'Kilitli kasa' : 'A',
        'difficulty': 'easy',
        'formations': ['433', '442'],
        'count': 120,
        'league': 'Premier League',
        'record': {
          'best': 0,
          'bestAssisted': mode == 'squad_vault' ? 3 : 9,
          'bestFormation': '',
          'solved': false,
        },
      },
    ],
  };
}
