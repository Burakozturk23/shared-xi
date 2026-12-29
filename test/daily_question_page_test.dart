import 'package:shared_xi/widgets/hint_panel.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/screens/daily_question_page.dart';
import 'package:shared_xi/widgets/energy_sheet.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/paid_hint_button.dart';
import 'package:shared_xi/widgets/share_result.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

Map<String, dynamic> sample() => {
  'question': {
    'id': 'q_test',
    'day': '2026-10-14',
    'category': 'turkey',
    'prompt':
        'Göztepe, Fuar Şehirleri Kupası’nda hangi sezonda yarı finale yükseldi?',
    'options': ['1966–67', '1968–69', '1969–70'],
  },
  'streak': 6,
  'total': 29,
  'pro': false,
  'eliminated': null,
  'result': null,
};
Future<void> capture(WidgetTester t, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('UPDATE_FIVE_SCREENSHOTS')) return;
  await t.runAsync(() async {
    final image =
        await (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final f = File('.dart_tool/energy_qa/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final (name, path) in [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(path))).load();
    }
  });
  testWidgets(
    'paid quiz binds displayed day and price and removes legacy Pro ad button',
    (t) async {
      final value = {
        ...sample(),
        'pro': true,
        'session': {
          'id': 'quiz-run',
          'revision': 0,
          'support': {
            'version': 1,
            'products': [
              {'id': 'boost_eliminate', 'priceCoins': 35, 'ads': true},
            ],
          },
        },
      };
      Map<String, dynamic>? sent;
      await t.pumpWidget(
        MaterialApp(
          home: DailyQuestionPage(
            initialData: value,
            request: (name, input) async {
              expect(name, 'useDailyQuestionHint');
              sent = input;
              return {...value, 'eliminated': 0};
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byType(PaidHintButton).hitTestable(),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pro ipucu · bir yanlışı ele'), findsNothing);
      await t.widget<PaidHintButton>(find.byType(PaidHintButton)).onUse({
        'boostId': 'boost_eliminate',
        'paymentSource': 'coins',
        'expectedPriceCoins': 35,
      });
      await t.pumpAndSettle();
      expect(sent?['day'], '2026-10-14');
      expect(sent?['questionId'], 'q_test');
      expect(sent?['sessionId'], 'quiz-run');
      expect(sent?['expectedPriceCoins'], 35);
      expect(
        t.widget<PaidHintButton>(find.byType(PaidHintButton)).disabled,
        isTrue,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('a wrong answer gets a neutral result card with the answer', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: OrtakSahaTheme.dark,
        home: DailyQuestionPage(
          initialData: {
            ...sample(),
            'result': {
              'correct': false,
              'option': 0,
              'answer': 1,
              'coins': 2,
              'xp': 5,
              'explanation': 'Göztepe 1968–69 sezonunda yarı finale ulaştı.',
              'sources': const [],
            },
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    final card = find.byType(HubResultCard);
    expect(t.widget<HubResultCard>(card).tone, HubResultTone.neutral);
    expect(find.text('YANLIŞ CEVAP'), findsOneWidget);
    expect(find.text('Yeni bir futbol hikâyesi öğrendin.'), findsOneWidget);
    expect(find.text('Doğru cevap: 1968–69'), findsOneWidget);
    expect(find.text('+2 Link Coin'), findsOneWidget);
    // Screen readers announce the verdict as soon as it appears.
    expect(t.getSemantics(card), isSemantics(isLiveRegion: true));
  });
  for (final light in [false, true]) {
    testWidgets(
      'daily quiz selects once, shows receipt, fits narrow screen light=$light',
      (t) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final key = GlobalKey();
        var submits = 0;
        await t.pumpWidget(
          MaterialApp(
            theme: light ? OrtakSahaTheme.light : OrtakSahaTheme.dark,
            home: RepaintBoundary(
              key: key,
              child: DailyQuestionPage(
                initialData: sample(),
                request: (name, input) async {
                  expect(name, 'submitDailyQuestion');
                  expect(input['option'], 1);
                  submits++;
                  return {
                    ...sample(),
                    'streak': 7,
                    'total': 30,
                    'result': {
                      'correct': true,
                      'option': 1,
                      'answer': 1,
                      'coins': 28,
                      'xp': 40,
                      'bonus': true,
                      'explanation':
                          'Göztepe 1968–69 sezonunda yarı finale ulaştı.',
                      'sources': [
                        {'url': 'https://goztepe.org.tr/Kulup/Tarihce'},
                      ],
                    },
                  };
                },
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('Cevabımı gönder'), findsOneWidget);
        expect(
          t
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Cevabımı gönder'),
              )
              .onPressed,
          isNull,
        );
        await capture(t, key, 'question-${light ? "light" : "dark"}');
        await t.tap(find.byKey(const ValueKey('quiz-option-1')));
        await t.pump();
        await t.ensureVisible(find.text('Cevabımı gönder'));
        await t.tap(find.text('Cevabımı gönder'));
        await t.pumpAndSettle();
        expect(submits, 1);
        expect(find.text('Cevabımı gönder'), findsNothing);
        final card = find.byType(HubResultCard);
        expect(card, findsOneWidget);
        expect(t.widget<HubResultCard>(card).tone, HubResultTone.good);
        for (final text in [
          'DOĞRU CEVAP',
          '+28 Link Coin',
          '+40 XP',
          '7 günlük seri bonusu bu ödüle dahil.',
        ]) {
          expect(
            find.descendant(of: card, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.text('Futbol bilgine sağlık!'));
        await t.pumpAndSettle();
        await capture(t, key, 'result-${light ? "light" : "dark"}');
      },
    );
    testWidgets('energy panel has capacity-aware offers light=$light', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final key = GlobalKey();
      await t.pumpWidget(
        MaterialApp(
          theme: light ? OrtakSahaTheme.light : OrtakSahaTheme.dark,
          home: RepaintBoundary(
            key: key,
            child: const Scaffold(
              body: EnergySheet(
                initialData: {
                  'enabled': true,
                  'balance': 4,
                  'reserved': 0,
                  'serverNow': 100000,
                  'nextRefillAt': 1300000,
                  'pro': true,
                  'daily': {'ads': 0, 'purchases': 0, 'pro': false},
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('4 / 6'), findsOneWidget);
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, '+5 enerji · 60 Link Coin'),
            )
            .onPressed,
        isNull,
      );
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, '+2 enerji · 25 Link Coin'),
            )
            .onPressed,
        isNotNull,
      );
      expect(t.takeException(), isNull);
      await capture(t, key, 'energy-${light ? "light" : "dark"}');
    });
  }
  testWidgets('EnergySheet renders Pro depot and enables bonus when balance is full', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: OrtakSahaTheme.dark,
        home: const Scaffold(
          body: EnergySheet(
            initialData: {
              'enabled': true,
              'capacity': 6,
              'balance': 6,
              'reserved': 0,
              'depotEnabled': true,
              'depot': 4,
              'depotCap': 20,
              'serverNow': 100000,
              'nextRefillAt': 100000,
              'pro': true,
              'daily': {'ads': 0, 'purchases': 0, 'pro': false},
              'packages': {
                'small': {'energy': 2, 'coins': 25, 'fits': false},
                'large': {'energy': 5, 'coins': 60, 'fits': false},
              },
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('6 / 6'), findsOneWidget);
    expect(find.byKey(const ValueKey('energy-pro-depot')), findsOneWidget);
    expect(find.text('Pro enerji deposu: 4 / 20'), findsOneWidget);
    final proBtn = find.widgetWithText(
      OutlinedButton,
      'Pro günlük hediyesi · +2 enerji',
    );
    expect(t.widget<OutlinedButton>(proBtn).onPressed, isNotNull);
    expect(
      t
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '+2 enerji · 25 Link Coin'),
          )
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
  });
  testWidgets('v2 quiz shows the hint panel and sends the item', (t) async {
    final value = {
      ...sample(),
      'session': {
        'id': 'quiz-run',
        'revision': 0,
        'support': null,
        'hintMenu': {'version': 2, 'board': 'quiz-run', 'items': [{'id': 'bir_yanlis', 'label': 'Bir yanlışı ele',
          'type': 'ele', 'strong': false, 'price': 25, 'used': false}], 'suggested': ['bir_yanlis', null],
          'ads': {'allowed': true, 'remaining': 1}, 'assisted': false},
      },
    };
    Map<String, dynamic>? sent;
    t.view.physicalSize = const Size(400, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(home: DailyQuestionPage(initialData: value,
        request: (name, input) async {
          sent = input;
          return value;
        })));
    await t.pumpAndSettle();
    expect(find.text('Reklamla bir yanlışı ele'), findsNothing);
    await t.widget<HintButton>(find.byType(HintButton)).onUse('bir_yanlis', 'stock');
    await t.pumpAndSettle();
    expect(sent?['itemId'], 'bir_yanlis');
    expect(sent?['paymentSource'], 'stock');
    expect(sent?['questionId'], 'q_test');
  });

  test('dailyQuestionShare prefers playStreak over legacy streak', () {
    final withPlay = dailyQuestionShare({
      'question': {'day': '2026-10-14'},
      'result': {'correct': true},
      'streak': 1,
      'playStreak': 9,
    });
    expect(withPlay, contains('9 günlük seri'));
    final fallback = dailyQuestionShare({
      'question': {'day': '2026-10-14'},
      'result': {'correct': false},
      'streak': 4,
    });
    expect(fallback, contains('4 günlük seri'));
  });

  testWidgets(
    'ownStreakBonus false updates streak copy and action error does not lock HintButton',
    (t) async {
      final value = {
        ...sample(),
        'ownStreakBonus': false,
        'playStreak': 5,
        'session': {
          'id': 'quiz-run',
          'revision': 0,
          'support': null,
          'hintMenu': {
            'version': 2,
            'board': 'quiz-run',
            'items': [
              {
                'id': 'bir_yanlis',
                'label': 'Bir yanlışı ele',
                'type': 'ele',
                'strong': false,
                'price': 25,
                'used': false,
              },
            ],
            'suggested': ['bir_yanlis', null],
            'ads': {'allowed': true, 'remaining': 1},
            'assisted': false,
          },
        },
      };
      t.view.physicalSize = const Size(400, 2000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        MaterialApp(
          home: DailyQuestionPage(
            initialData: value,
            request: (name, input) async =>
                throw StateError('Yeterli Coin yok.'),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'Her gün tek soruyla ortak günlük serini sürdür. Yanlış cevap da katılım sayılır.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Her 7 günlük seride +20 Coin ve +30 XP'),
        findsNothing,
      );
      await t
          .widget<HintButton>(find.byType(HintButton))
          .onUse('bir_yanlis', 'coins');
      await t.pumpAndSettle();
      expect(find.text('Yeterli Coin yok.'), findsOneWidget);
      expect(t.widget<HintButton>(find.byType(HintButton)).disabled, isFalse);
      expect(
        t
            .widget<FilledButton>(find.byKey(const ValueKey('hint-button')))
            .onPressed,
        isNotNull,
      );
    },
  );
}
