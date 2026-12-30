import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/screens/choice_page.dart';
import 'package:shared_xi/services/choice_service.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/paid_hint_button.dart';
import 'package:shared_xi/widgets/share_result.dart';

class ChoiceFixture extends ChoiceService {
  ChoiceFixture({
    this.stage = 'game',
    this.type = 'objective',
    this.size = 5,
    this.offline = false,
    this.gated = false,
    this.training = false,
    this.community = false,
    this.joker = false,
    this.extraMetrics = false,
    this.metric = 'peak_market_value',
    this.linked = true,
    this.hintV2Assisted = false,
    this.withSeasonKeys = false,
    this.failWatch = false,
    this.failMutate = false,
    this.customRecords,
    this.customArchive,
  });
  String stage, type;
  final bool extraMetrics, linked, hintV2Assisted, withSeasonKeys, failWatch, failMutate;
  final String metric;
  final Map<String, dynamic>? customRecords;
  final List<Map<String, dynamic>>? customArchive;
  int size;
  bool offline, gated, training, community, joker;
  Map<String, dynamic>? sent;
  Map<String, dynamic> player(int i) => {
    'id': 'p$i',
    'name': withSeasonKeys && i == 0
        ? 'Galatasaray'
        : [
            'Lionel Messi',
            'Cristiano Ronaldo',
            'Zlatan Ibrahimović',
            'Kevin De Bruyne',
            'Kylian Mbappé',
          ][i % 5],
    if (withSeasonKeys) 'seasonKey': i == 0 ? '99/00' : '11/12',
    'country': i == 1 ? 'Turkey' : 'Argentina',
    'position': 'Attack',
  };
  Map<String, dynamic> session(String mode) {
    final result = stage == 'result';
    return {
      'id': 'session1',
      'mode': mode,
      'phase': stage == 'prepared' ? 'prepared' : 'active',
      'revision': 1,
      'finished': result,
      'completed': result,
      'createdAt': 1000,
      'completedAt': result ? 100000 : null,
      if (training && !hintV2Assisted) ...{
        'training': true,
        'practice': true,
        'support': {
          'version': 1,
          'products': [
            {'id': 'boost_basic', 'priceCoins': 25, 'ads': true},
          ],
        },
      },
      if (hintV2Assisted) ...{
        'training': true,
        'practice': true,
        'hintMenu': {
          'version': 2,
          'board': 'q1',
          'items': [
            {
              'id': 'aralik',
              'label': 'Değer aralığı',
              'type': 'donem',
              'strong': false,
              'price': 25,
              'used': true,
              'result': 'Gizli değer €100M–€150M aralığında.',
            },
          ],
          'suggested': [null, null],
          'ads': {'allowed': true, 'remaining': 2, 'credits': {}},
          'assisted': true,
        },
      },
      'dataVersion': 'test-v1',
      'earnedCoins': result ? 2 : 0,
      'rewardKeys': [],
      if (mode == 'this_or_that') ...{
        'bracketId': 'prime_battles_32',
        'size': 16,
        'type': 'player',
        'roundSize': 16,
        'leftId': 'p0',
        'rightId': 'p1',
        'matchNumber': 1,
        'orderedCandidateIds': List.generate(16, (i) => 'p$i'),
        'candidates': {for (var i = 0; i < 16; i++) 'p$i': player(i)},
        'championId': result ? 'p0' : null,
        'history': result
            ? [
                {
                  'matchNumber': 15,
                  'leftId': 'p0',
                  'rightId': 'p1',
                  'winnerId': 'p0',
                },
              ]
            : [],
      },
      if (mode == 'higher_lower') ...{
        'metricId': metric,
        'streak': 10,
        'answered': result || stage == 'reveal',
        'correct': !result && !joker,
        if (joker) 'jokerUsed': true,
        'question': {
          'id': 'q1',
          'left': player(0),
          'right': player(1),
          'leftValue': metric == 'birth_year' ? 1987 : 180000000,
          if (result || stage == 'reveal') 'rightValue': 120000000,
          'knownSide': 0,
          'difficulty': 'hard',
        },
      },
      if (mode == 'blind_ranking') ...{
        'type': type,
        'size': size,
        'metricId': metric,
        'themeId': 'favorites',
        if (!result) 'current': player(0),
        'placements': result
            ? List.generate(
                size,
                (i) => {'slot': i, 'candidateId': 'p$i', 'player': player(i)},
              )
            : [],
        if (result && type == 'objective') ...{
          'score': 80,
          'exactMatches': 3,
          'comparable': 10,
          'values': {
            for (var i = 0; i < size; i++) 'p$i': (size - i) * 10000000,
          },
        },
      },
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode, {int offset = 0}) async => {
    'version': 'test-v1',
    'availability': {'enabled': true, 'rewardsEnabled': true},
    'linked': linked,
    'energyCost': 1,
    'offline': offline,
    'notice': offline ? 'Çevrimdışı kayıt korunuyor.' : null,
    'session': stage == 'intro' ? null : session(mode),
    if (community && stage == 'result' && mode == 'this_or_that')
      'community': {
        'total': 40,
        'championShare': 25,
        'top': [
          {
            'id': 'p0',
            'name': withSeasonKeys ? 'Galatasaray' : 'Lionel Messi',
            if (withSeasonKeys) 'seasonKey': '99/00',
            'share': 25,
          },
          {'id': 'p1', 'name': 'Cristiano Ronaldo', 'share': 20},
        ],
      },
    'records': customRecords ?? {},
    'archive': customArchive ?? [],
    'daily': {},
    'catalog': {
      'themes': [
        {
          'id': 'prime_battles_32',
          'title': 'Zirve Sezonlar',
          'type': 'player',
          'candidateCount': 128,
          'formats': [
            16,
            32,
            64,
            128,
          ].map((n) => {'size': n, 'approved': !gated}).toList(),
        },
      ],
      'metrics': [
        {
          'id': 'peak_market_value',
          'label': 'Zirve Piyasa Değeri',
          'unit': 'EUR',
          'gatePassed': !gated,
          'reason': 'Kaynak incelemesi bekleniyor.',
        },
        if (extraMetrics)
          {
            'id': 'international_caps',
            'label': 'Millî maç',
            'group': 'Millî takım',
            'unit': 'maç',
            'gatePassed': true,
            'scopeLabel': 'Son veri 2025/26',
            'higherLabel': 'Daha çok',
            'lowerLabel': 'Daha az',
          },
        if (metric == 'birth_year')
          {
            'id': 'birth_year',
            'label': 'Doğum yılı',
            'group': 'Oyuncu',
            'unit': '',
            'gatePassed': true,
            'higherLabel': 'Daha genç',
            'lowerLabel': 'Daha yaşlı',
          },
        if (metric == 'height_cm')
          {
            'id': 'height_cm',
            'label': 'Boy',
            'group': 'Oyuncu',
            'unit': 'cm',
            'gatePassed': true,
            'higherLabel': 'Daha uzun',
            'lowerLabel': 'Daha kısa',
          },
      ],
      'personal': [
        {'id': 'favorites', 'label': 'Genel Favoriler'},
      ],
    },
  };
  @override
  Future<Map<String, dynamic>> mutate(
    Map<String, dynamic> input, {
    bool prepare = false,
  }) async {
    if (failMutate) throw StateError('Deneme hatası oluştu.');
    sent = input;
    if (prepare) stage = 'prepared';
    if (input['action'] == 'confirm') stage = 'game';
    if (input['action'] == 'guess') stage = 'reveal';
    if (input['action'] == 'finish') stage = 'result';
    return load('${input['mode']}');
  }

  @override
  Future<void> watchHint(
    Map<String, dynamic> session,
    String boostId, {
    String? itemId,
  }) async {
    if (failWatch) throw StateError('Reklam yüklenemedi.');
  }
}

final boundary = GlobalKey();
Future<void> mount(
  WidgetTester t,
  ChoiceFixture service,
  String mode, {
  bool light = false,
  bool large = false,
  bool records = false,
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
        child: ChoicePage(
          key: UniqueKey(),
          mode: mode,
          service: service,
          recordsInitially: records,
        ),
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
    final file = File('.dart_tool/choice_qa/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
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
  for (final mode in ['higher_lower', 'blind_ranking']) {
    testWidgets(
      '$mode training support binds current question and refuses offline spending',
      (t) async {
        final fixture = ChoiceFixture(training: true);
        await mount(t, fixture, mode, large: true);
        await t.scrollUntilVisible(
          find.byType(PaidHintButton).hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final button = t.widget<PaidHintButton>(find.byType(PaidHintButton));
        expect(button.disabled, isFalse);
        await button.onUse({
          'boostId': 'boost_basic',
          'paymentSource': 'coins',
          'expectedPriceCoins': 25,
        });
        await t.pumpAndSettle();
        expect(fixture.sent?['action'], 'hint');
        expect(
          fixture.sent?['questionId'],
          mode == 'higher_lower' ? 'q1' : 'p0',
        );
        expect(fixture.sent?['expectedPriceCoins'], 25);
        expect(t.takeException(), isNull);
        await mount(t, ChoiceFixture(training: true, offline: true), mode);
        expect(
          t.widget<PaidHintButton>(find.byType(PaidHintButton)).disabled,
          isTrue,
        );
      },
    );
  }
  testWidgets('fixed setup choices are labelled segmented controls', (t) async {
    bool segmented(Widget w) => w is HubSegmented;
    await mount(t, ChoiceFixture(stage: 'intro'), 'blind_ranking');
    expect(find.byWidgetPredicate(segmented), findsNWidgets(2));
    expect(find.text('SIRALAMA TÜRÜ'), findsOneWidget);
    expect(find.text('LİSTE'), findsOneWidget);
    await t.ensureVisible(find.text('10 oyuncu'));
    await t.tap(find.text('10 oyuncu'));
    await t.pumpAndSettle();
    expect(
      t.getSemantics(find.text('10 oyuncu')),
      isSemantics(isSelected: true, isButton: true),
    );
    await t.pumpWidget(const SizedBox.shrink());
    await mount(t, ChoiceFixture(stage: 'intro'), 'this_or_that');
    expect(find.byWidgetPredicate(segmented), findsNWidgets(2));
    expect(find.text('KATEGORİ'), findsOneWidget);
    expect(find.text('TURNUVA BOYUTU'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final mode in ['this_or_that', 'higher_lower', 'blind_ranking']) {
    for (final stage in ['intro', 'prepared', 'game', 'result']) {
      testWidgets('$mode $stage reachable without overflow', (t) async {
        final fixture = ChoiceFixture(stage: stage);
        await mount(t, fixture, mode);
        expect(t.takeException(), isNull);
        await capture(t, '${mode}_$stage');
        if (stage == 'prepared') {
          await t.tap(find.text('Başlat'));
          await t.pumpAndSettle();
          expect(fixture.sent?['action'], 'confirm');
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      });
    }
    testWidgets('$mode 320px large text setup and gameplay', (t) async {
      for (final stage in ['intro', 'game']) {
        await mount(t, ChoiceFixture(stage: stage), mode, large: true);
        expect(t.takeException(), isNull);
        await capture(t, '${mode}_${stage}_large');
        if (mode == 'blind_ranking' && stage == 'intro') {
          await t.ensureVisible(find.text('Benim Sıralamam'));
          await t.tap(find.text('Benim Sıralamam'));
          await t.pumpAndSettle();
          expect(find.text('Genel Favoriler'), findsOneWidget);
          expect(t.takeException(), isNull);
          await t.ensureVisible(find.text('İstatistik Sıralaması'));
          await t.tap(find.text('İstatistik Sıralaması'));
          await t.pumpAndSettle();
          expect(find.text('Genel Favoriler'), findsNothing);
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      }
    });
    testWidgets('$mode collection is reachable', (t) async {
      await mount(t, ChoiceFixture(), mode, records: true);
      expect(find.text('Koleksiyon ve rekorlar'), findsOneWidget);
      expect(t.takeException(), isNull);
      await capture(t, '${mode}_records');
    });
  }
  testWidgets('ranking slot selection previews before explicit confirmation', (
    t,
  ) async {
    final fixture = ChoiceFixture();
    await mount(t, fixture, 'blind_ranking');
    await t.tap(find.text('2. Boş sıra'));
    await t.pumpAndSettle();
    expect(fixture.sent, isNull);
    await t.ensureVisible(find.text('2. sıraya yerleştir'));
    await capture(t, 'ranking_preview');
    await t.tap(find.text('2. sıraya yerleştir'));
    await t.pumpAndSettle();
    expect(fixture.sent?['action'], 'place');
    expect(fixture.sent?['slot'], 1);
    expect(fixture.sent?['candidateId'], 'p0');
  });
  for (final (mode, tone, kicker, title) in [
    ('this_or_that', HubResultTone.gold, 'ŞAMPİYONUN', 'Lionel Messi'),
    ('higher_lower', HubResultTone.good, 'SERİ TAMAMLANDI', '10 doğru'),
    ('blind_ranking', HubResultTone.good, 'SIRALAMA SONUCU', '80 / 100'),
  ]) {
    testWidgets('$mode outcome leads with a result card', (t) async {
      await mount(t, ChoiceFixture(stage: 'result'), mode);
      final card = find.byType(HubResultCard);
      expect(t.widget<HubResultCard>(card).tone, tone);
      for (final text in [kicker, title, '+2 Link Coin', '+4 XP']) {
        expect(
          find.descendant(of: card, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      // The score and champion live in the card only, not twice.
      expect(find.text(title), findsOneWidget);
      expect(find.text('Yeni oyun'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('personal ten-player result has no objective score', (t) async {
    await mount(
      t,
      ChoiceFixture(stage: 'result', type: 'personal', size: 10),
      'blind_ranking',
    );
    expect(find.text('Benim Sıralamam'), findsOneWidget);
    expect(find.textContaining('/ 100'), findsNothing);
    expect(find.textContaining('tam sıra'), findsNothing);
    await capture(t, 'personal_result');
  });
  testWidgets('higher/lower hides value until guess and then requires next', (
    t,
  ) async {
    final fixture = ChoiceFixture();
    await mount(t, fixture, 'higher_lower');
    expect(find.text('€180M'), findsOneWidget);
    expect(find.text('€120M'), findsNothing);
    await t.ensureVisible(find.text('Daha düşük'));
    await t.tap(find.text('Daha düşük'));
    await t.pumpAndSettle();
    expect(find.text('€120M'), findsOneWidget);
    expect(find.text('Sonraki çift'), findsOneWidget);
    expect(find.text('Daha düşük'), findsNothing);
    await capture(t, 'higher_reveal');
  });
  testWidgets('statistics are chosen from grouped cards that state their scope', (
    t,
  ) async {
    await mount(t, ChoiceFixture(stage: 'intro', extraMetrics: true), 'higher_lower');
    expect(find.text('MİLLÎ TAKIM'), findsOneWidget);
    await t.ensureVisible(find.text('Millî maç'));
    await t.tap(find.text('Millî maç'));
    await t.pumpAndSettle();
    expect(
      t.getSemantics(find.text('Millî maç')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(find.text('Son veri 2025/26'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('a statistic names its own answers: younger or older', (t) async {
    await mount(t, ChoiceFixture(metric: 'birth_year'), 'higher_lower');
    expect(find.text('Daha genç'), findsOneWidget);
    expect(find.text('Daha yaşlı'), findsOneWidget);
    expect(find.text('1987'), findsOneWidget); // a year has no thousands dot
    expect(find.text('VEYA'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('unreviewed metric cannot start', (t) async {
    await mount(t, ChoiceFixture(stage: 'intro', gated: true), 'higher_lower');
    final b = t.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Oyunu hazırla'),
    );
    expect(b.onPressed, isNull);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    await capture(t, 'metric_locked');
  });
  testWidgets('offline tournament choices remain actionable', (t) async {
    final fixture = ChoiceFixture(offline: true);
    await mount(t, fixture, 'this_or_that');
    await t.tap(find.text('Seç: Lionel Messi'));
    await t.pumpAndSettle();
    expect(fixture.sent?['action'], 'choose');
  });
  testWidgets(
    'objective result exposes reference order only after completion',
    (t) async {
      await mount(t, ChoiceFixture(stage: 'result'), 'blind_ranking');
      await t.ensureVisible(find.text('Doğru sıralama'));
      await t.tap(find.text('Doğru sıralama'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Eşit değerler aynı sırayı paylaşır'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await capture(t, 'objective_reference');
    },
  );
  testWidgets('PNG card includes valid bytes', (t) async {
    final r = ChoiceFixture(
      stage: 'result',
      type: 'personal',
      size: 10,
    ).session('blind_ranking');
    await t.runAsync(() async {
      final bytes = await choiceSharePng(r);
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      expect(bytes.length, greaterThan(1000));
    });
  });
  testWidgets(
    "tournament offers today's bracket and shows the community champion share",
    (t) async {
      final fixture = ChoiceFixture(stage: 'intro');
      await mount(t, fixture, 'this_or_that');
      await t.scrollUntilVisible(
        find.text('Günün turnuvası'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Günün turnuvası'));
      await t.pumpAndSettle();
      expect(fixture.sent?['daily'], true);
      expect(fixture.sent?.containsKey('bracketId'), isFalse);
      await mount(
        t,
        ChoiceFixture(stage: 'result', community: true),
        'this_or_that',
      );
      await t.scrollUntilVisible(
        find.text('TOPLULUK'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining("40 turnuvanın %25'inde"), findsOneWidget);
      final text = bracketShare(
        ChoiceFixture(stage: 'result').session('this_or_that'),
        {'total': 40, 'championShare': 25},
      );
      expect(text, contains('🏆 Lionel Messi'));
      expect(text, contains("%25'i de aynı şampiyonu"));
      await capture(t, 'tot_community');
    },
  );
  testWidgets(
    'higher/lower shows the joker and keeps the run going after one miss',
    (t) async {
      await mount(t, ChoiceFixture(stage: 'game'), 'higher_lower');
      expect(find.text('Joker hazır'), findsOneWidget);
      await mount(
        t,
        ChoiceFixture(stage: 'reveal', joker: true),
        'higher_lower',
      );
      expect(find.text('Joker kullanıldı'), findsOneWidget);
      expect(find.text('Yanlış · joker devrede'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Sonraki çift'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await capture(t, 'hl_joker');
    },
  );
  testWidgets(
    'Hint v2 assisted label, dismissible actionError, and safe ad watch',
    (t) async {
      await mount(
        t,
        ChoiceFixture(training: true, hintV2Assisted: true),
        'higher_lower',
      );
      expect(find.text('Yardımlı'), findsOneWidget);
      await mount(
        t,
        ChoiceFixture(training: true, failMutate: true),
        'higher_lower',
      );
      await t.ensureVisible(find.text('Daha düşük'));
      await t.tap(find.text('Daha düşük'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('choice-action-error')), findsOneWidget);
      expect(find.text('Deneme hatası oluştu.'), findsOneWidget);
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Daha düşük'),
            )
            .onPressed,
        isNotNull,
      );
      await t.tap(find.byTooltip('Uyarıyı kapat'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('choice-action-error')), findsNothing);
    },
  );
  testWidgets(
    'Turkish country names render in Higher or Lower and O mu Bu mu?',
    (t) async {
      await mount(t, ChoiceFixture(stage: 'game'), 'higher_lower');
      expect(find.text('Arjantin · Forvet'), findsOneWidget);
      expect(find.text('Türkiye · Forvet'), findsOneWidget);
      expect(find.textContaining('Argentina'), findsNothing);
      expect(find.textContaining('Turkey'), findsNothing);

      await mount(t, ChoiceFixture(stage: 'game'), 'this_or_that');
      expect(find.text('Arjantin · Forvet'), findsOneWidget);
      expect(find.text('Türkiye · Forvet'), findsOneWidget);
    },
  );
  testWidgets('Blind Ranking shows direction hints for birth_year and height_cm', (
    t,
  ) async {
    await mount(
      t,
      ChoiceFixture(stage: 'game', metric: 'birth_year'),
      'blind_ranking',
    );
    expect(
      find.text('1. sıra: Daha genç (en yüksek yıl) · 5. sıra: Daha yaşlı'),
      findsOneWidget,
    );
    await mount(
      t,
      ChoiceFixture(stage: 'game', metric: 'height_cm'),
      'blind_ranking',
    );
    expect(
      find.text('1. sıra: Daha uzun · 5. sıra: Daha kısa'),
      findsOneWidget,
    );
  });
  testWidgets('Finished Blind Ranking training hides hint buttons', (t) async {
    await mount(
      t,
      ChoiceFixture(stage: 'result', training: true),
      'blind_ranking',
    );
    expect(find.byType(PaidHintButton), findsNothing);
    expect(find.byKey(const ValueKey('hint-button')), findsNothing);
  });
  testWidgets(
    'Collection shows Antrenman pill, readable counts, and Blind Ranking metric+score',
    (t) async {
      await mount(
        t,
        ChoiceFixture(
          stage: 'intro',
          customRecords: {
            'r1': {
              'mode': 'higher_lower',
              'metricId': 'peak_market_value',
              'size': 0,
              'sessions': 4,
              'best': 12,
              'training': true,
              'dataVersion': 'test-v1',
            },
          },
        ),
        'higher_lower',
        records: true,
      );
      expect(find.text('Antrenman'), findsOneWidget);
      expect(find.text('4 oyun'), findsOneWidget);
      expect(find.textContaining('test-v1'), findsNothing);

      final archiveRun = ChoiceFixture(stage: 'result').session('blind_ranking');
      await mount(
        t,
        ChoiceFixture(
          stage: 'intro',
          customRecords: {
            'r2': {
              'mode': 'blind_ranking',
              'metricId': 'peak_market_value',
              'size': 5,
              'sessions': 2,
              'best': 80,
              'dataVersion': 'test-v1',
            },
          },
          customArchive: [archiveRun],
        ),
        'blind_ranking',
        records: true,
      );
      expect(find.text('5 oyuncu · 2 oyun'), findsOneWidget);
      expect(find.text('Zirve Piyasa Değeri · 80/100'), findsOneWidget);
    },
  );
  testWidgets(
    'O mu Bu mu? shows seasonKey everywhere, locks daily offline, and notes guest play',
    (t) async {
      await mount(
        t,
        ChoiceFixture(stage: 'result', community: true, withSeasonKeys: true),
        'this_or_that',
      );
      expect(find.text('Galatasaray (99/00)'), findsWidgets);
      await t.scrollUntilVisible(
        find.text('Turnuva ağacı'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.text('Turnuva ağacı'));
      await t.pumpAndSettle();
      expect(
        find.text('Galatasaray (99/00) × Cristiano Ronaldo (11/12)'),
        findsOneWidget,
      );

      await mount(
        t,
        ChoiceFixture(stage: 'intro', offline: true, linked: false),
        'this_or_that',
      );
      expect(
        find.text('Misafir denemesi: 0 enerji · Bağlı hesap olmadan ödül verilmez.'),
        findsOneWidget,
      );
      await t.scrollUntilVisible(
        find.text('Günün turnuvası'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final dailyBtn = t.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Günün turnuvası'),
      );
      expect(dailyBtn.onPressed, isNull);
    },
  );
  testWidgets(
    'PNG share falls back to shareResultPng and results show text share buttons',
    (t) async {
      Uint8List? sharedBytes;
      final orig = shareResultPng;
      shareResultPng = (bytes, {String filename = 'linkball-result.png'}) async {
        sharedBytes = bytes;
      };
      const channel = MethodChannel('linkball/share');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (_) async => throw MissingPluginException('unsupported'),
          );
      addTearDown(() {
        shareResultPng = orig;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await mount(t, ChoiceFixture(stage: 'result'), 'blind_ranking');
      expect(find.text('Paylaş'), findsOneWidget);
      await t.ensureVisible(find.text('Sonuç kartını paylaş'));
      await t.tap(find.text('Sonuç kartını paylaş'));
      for (var i = 0; i < 15; i++) {
        await t.pump();
        if (find.text('Paylaş / kaydet').evaluate().isNotEmpty) break;
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      await t.pumpAndSettle();
      await t.tap(find.text('Paylaş / kaydet'));
      await t.pumpAndSettle();
      expect(sharedBytes, isNotNull);
      expect(sharedBytes!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);

      await mount(t, ChoiceFixture(stage: 'result'), 'higher_lower');
      expect(find.text('Paylaş'), findsOneWidget);
    },
  );
}
