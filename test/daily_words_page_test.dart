import 'dart:io';
import 'dart:ui' as ui;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/models/daily_words.dart';
import 'package:shared_xi/models/passaparola_question.dart';
import 'package:shared_xi/screens/daily_words_page.dart';
import 'package:shared_xi/screens/anagram_page.dart';
import 'package:shared_xi/services/daily_words_service.dart';
import 'package:shared_xi/theme/app_theme.dart';
import 'package:shared_xi/widgets/hub_ui.dart';
import 'package:shared_xi/widgets/paid_hint_button.dart';

class WordFixture extends DailyWordsService {
  WordFixture({
    this.stage = 'game',
    this.offline = false,
    this.longWord = false,
    this.paid = false,
    this.useHintV2 = false,
    this.revisionOverride = 3,
    this.roundOverrides,
    this.recordsOverride,
    this.assistedRecordsOverride,
    this.onLoad,
  });
  String stage;
  bool offline, longWord, paid, useHintV2;
  int revisionOverride;
  int mutateCalls = 0;
  Object? mutateError;
  Map<String, dynamic>? sent;
  final Map<String, dynamic>? roundOverrides;
  final Map<String, dynamic>? recordsOverride, assistedRecordsOverride;
  final Future<Map<String, dynamic>> Function(String mode)? onLoad;
  bool hint = false;
  String mixed = 'REGUL';
  final now = DateTime.now().millisecondsSinceEpoch;
  Map<String, dynamic> session(String mode) {
    final result = stage == 'result';
    final lingo = mode == 'daily_lingo';
    final anagram = ['daily_anagram', 'anagram_practice'].contains(mode);
    final weekly = mode == 'passa_weekly';
    return {
      'mode': mode,
      'period': '2026-10-19',
      'packId': 'pack-test',
      'contentVersion': 'dw-test',
      if (paid) ...{
        'id': 'dw-test-run',
        'support': {
          'version': 1,
          'products': [
            {'id': 'boost_basic', 'priceCoins': 25, 'ads': true},
            if (anagram)
              {'id': 'boost_first_letter', 'priceCoins': 25, 'ads': true},
          ],
        },
      },
      'revision': revisionOverride,
      'serverNow': now,
      'closesAt': now + 86400000,
      'deadline': weekly ? now + 240000 : null,
      'finished': result,
      'index': result && anagram
          ? 2
          : weekly && !result
          ? 8
          : 0,
      'score': anagram && result ? 270 : 0,
      'attempts': result
          ? (lingo
                ? 2
                : anagram
                ? 5
                : weekly
                ? 29
                : 7)
          : 0,
      'questionId': 'q-one',
      'hintUsed': hint || stage == 'hint',
      'hintAvailable': paid || stage == 'hint',
      if (lingo) ...{
        'category': 'player',
        'length': longWord ? 9 : 5,
        'guesses': stage == 'hint'
            ? [
                {
                  'word': 'DZEKO',
                  'marks': ['absent', 'absent', 'absent', 'present', 'absent'],
                },
                {
                  'word': 'NEUER',
                  'marks': ['absent', 'present', 'exact', 'present', 'exact'],
                },
                {
                  'word': 'PIRLO',
                  'marks': ['absent', 'absent', 'present', 'present', 'absent'],
                },
              ]
            : result
            ? [
                {
                  'word': 'DZEKO',
                  'marks': ['absent', 'absent', 'absent', 'present', 'absent'],
                },
                {
                  'word': 'GULER',
                  'marks': ['exact', 'exact', 'exact', 'exact', 'exact'],
                },
              ]
            : [],
        'hint': 'Ülke: Türkiye',
        if (result) ...{'answer': 'GULER', 'display': 'Arda Güler'},
      },
      if (anagram)
        'rounds': List.generate(
          mode == 'anagram_practice' ? 8 : 3,
          (i) => {
            'status': result ? 'correct' : 'pending',
            'guesses': result ? ['GULER'] : [],
            'bio': stage == 'hint',
            'first': stage == 'hint',
            'score': result ? 90 : 0,
            if (i == 0 || result) ...{
              'questionId': 'q-$i',
              'scrambledLetters': mixed,
            },
            if (stage == 'hint' && i == 0) ...{
              'hint': 'Türkiye · Orta saha',
              'firstLetter': 'G',
            },
            if (result) ...{
              'answer': ['GULER', 'DEBRUYNE', 'GRIEZMANN'][i],
              'name': ['Arda Güler', 'Kevin De Bruyne', 'Antoine Griezmann'][i],
            },
            if (i == 0 && roundOverrides != null) ...roundOverrides!,
          },
        ),
      if (!lingo && !anagram) ...{
        'question': {
          'id': 'q-one',
          'letter': 'Ğ',
          'rule': 'contains',
          'prompt':
              'Ülke: Almanya. “İlkay …” adlı futbolcunun eksik isim parçası?',
          'category': 'player',
          'difficulty': 2,
          'passAvailable': stage != 'hint',
        },
        'rounds':
            (weekly
                    ? PassaparolaAlphabet.letters
                    : ['Ğ', 'H', 'L', 'A', 'B', 'Ç', 'Ü'])
                .map(
                  (letter) => {
                    'letter': letter,
                    'status': result || stage == 'hint' && letter == 'H'
                        ? 'correct'
                        : stage == 'hint' && letter == 'L'
                        ? 'wrong'
                        : 'pending',
                    'passed': stage == 'hint' && letter == 'Ğ',
                    if (result) ...{
                      'answer': 'Gündoğan',
                      'prompt': 'İlkay …?',
                      'explanation': 'İlkay Gündoğan · Almanya.',
                    },
                  },
                )
                .toList(),
      },
      if (result)
        'result': {
          'solved': lingo
              ? 1
              : anagram
              ? 3
              : weekly
              ? 29
              : 7,
          'coins': weekly ? 2 : 3,
          'xp': 6,
          'score': anagram ? 270 : 0,
          'medal': 'Ustalık',
          'reason': 'completed',
          'eligibleForDailyBonus': !weekly,
          'rewardEnabled': true,
        },
    };
  }

  @override
  Future<Map<String, dynamic>> load(String mode) async {
    if (onLoad != null) return onLoad!(mode);
    return {
      'mode': mode,
      'period': '2026-10-19',
      'packId': 'pack-test',
      'contentVersion': 'dw-test',
      'serverNow': now,
      'availability': true,
      'energyCost': mode == 'anagram_practice' ? 1 : 0,
      'rewardsEnabled': true,
      'linked': true,
      'offline': offline,
      if (recordsOverride != null) 'records': recordsOverride,
      if (assistedRecordsOverride != null)
        'assistedRecords': assistedRecordsOverride,
      if (offline) 'notice': 'Çevrimdışısın. Son kayıt gösteriliyor.',
      'session': stage == 'intro' ? null : session(mode),
      'dailyCompletion': {
        'daily_lingo': stage == 'result',
        'passa_daily': false,
        'daily_anagram': false,
      },
      'archive': {
        'streak': 4,
        'days': List.generate(
          30,
          (i) => {
            'day': DateTime(
              2026,
              10,
              19,
            ).subtract(Duration(days: i)).toIso8601String().substring(0, 10),
            'status': i < 4 ? 'completed' : 'missed',
            'results': i < 4
                ? {
                    mode: {'medal': 'Altın', 'solved': 3},
                  }
                : {},
          },
        ),
        'weeks': [
          {
            'period': '2026-10-12',
            'result': {'medal': 'Gümüş'},
          },
        ],
      },
    };
  }
  @override
  Future<Map<String, dynamic>> mutate(Map<String, dynamic> input) async {
    mutateCalls++;
    sent = input;
    if (mutateError != null) {
      final err = mutateError!;
      mutateError = null;
      throw err;
    }
    if (input['action'] == 'start' && input['mode'] == 'anagram_practice') {
      stage = 'game';
    }
    if (input['action'] == 'hint') hint = true;
    if (input['action'] == 'shuffle') mixed = 'LERUG';
    if (useHintV2) revisionOverride++;
    return {'session': session('${input['mode']}')};
  }

  @override
  Future<Map<String, dynamic>> history(String mode, String period) async {
    stage = 'result';
    return {
      'session': {...session(mode), 'period': period},
      'readOnly': true,
    };
  }
}

final boundary = GlobalKey();
Future<void> mount(
  WidgetTester t,
  Widget child, {
  bool light = false,
  bool large = false,
}) async {
  t.view.physicalSize = Size(large ? 320 : 390, 1100);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: light ? AppTheme.lightTheme : AppTheme.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(large ? 1.8 : 1)),
        child: child!,
      ),
      home: RepaintBoundary(key: boundary, child: child),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('UPDATE_FIVE_SCREENSHOTS')) return;
  await t.runAsync(() async {
    final picture =
        await (boundary.currentContext!.findRenderObject()
                as RenderRepaintBoundary)
            .toImage(pixelRatio: 1);
    final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
    final f = File('.dart_tool/daily_words_qa/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes!.buffer.asUint8List());
    picture.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final e in [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(e.$1)..addFont(rootBundle.load(e.$2))).load();
    }
  });
  testWidgets(
    'eight-round practice quotes one series admission and sends paid hint without daily bonus UI',
    (t) async {
      final fixture = WordFixture(stage: 'intro', paid: true);
      await mount(
        t,
        DailyWordsPage(mode: 'anagram_practice', service: fixture),
        large: true,
      );
      final start = find.text('Sekizli seriyi başlat · 1 enerji');
      await t.scrollUntilVisible(start, 200, maxScrolls: 40);
      await t.pumpAndSettle();
      await t.tap(start);
      await t.pumpAndSettle();
      expect(fixture.sent?['expectedEnergyCost'], 1);
      expect(fixture.sent?['action'], 'start');
      expect(find.text('Günlük üçleme'), findsNothing);
      expect(find.byTooltip('30 günlük arşiv'), findsNothing);
      expect(find.text('Futbolcu 1/8 · 0/800 puan'), findsOneWidget);
      final target = find
          .byWidgetPredicate(
            (w) => w is PaidHintButton && w.sku == 'boost_first_letter',
          )
          .hitTestable();
      await t.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 40,
      );
      await t.pumpAndSettle();
      await t.widget<PaidHintButton>(target).onUse({
        'boostId': 'boost_first_letter',
        'paymentSource': 'coins',
        'expectedPriceCoins': 25,
      });
      await t.pumpAndSettle();
      expect(fixture.sent?['mode'], 'anagram_practice');
      expect(fixture.sent?['action'], 'first');
      expect(fixture.sent?['expectedPriceCoins'], 25);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    },
  );

  test('29 letters, explicit aliases, Ğ contains and shared normalization', () {
    expect(PassaparolaAlphabet.letters.length, 29);
    const h = PassaparolaQuestion(
      id: 'h',
      letter: 'H',
      category: PassaparolaCategory.player,
      question: 'Tam adı?',
      answers: ['Harry Kane'],
    );
    expect(h.matchesAnswer('Kane'), isFalse);
    expect(h.matchesAnswer('Harry Kane'), isTrue);
    const g = PassaparolaQuestion(
      id: 'g',
      letter: 'Ğ',
      category: PassaparolaCategory.player,
      question: 'İlkay …?',
      answers: ['Gündoğan'],
    );
    expect(g.matchesAnswer('GUNDOGAN'), isTrue);
    expect(dailyWordKey('ı İ ğ Ç ö ü é ø ł'), 'IIGCOUEOL');
    expect(dailyWordKey('Jesper GRØNKJÆR'), dailyWordKey('Jesper Grønkjær'));
    expect(dailyWordKey('ÐðÆæŒœẞß'), 'DDAEAEOEOESSSS');
  });
  test(
    'all share cards contain outcomes only; no solution or hidden letters',
    () {
      for (final mode in [
        'daily_lingo',
        'passa_daily',
        'passa_weekly',
        'daily_anagram',
      ]) {
        final share = dailyWordsShare(
          WordFixture(stage: 'result').session(mode),
        );
        expect(share, contains('2026-10-19'));
        for (final name in [
          'GULER',
          'Güler',
          'Gündoğan',
          'DEBRUYNE',
          'GRIEZMANN',
          'DZEKO',
        ]) {
          expect(share, isNot(contains(name)));
        }
      }
    },
  );
  for (final mode in [
    'daily_lingo',
    'passa_daily',
    'passa_weekly',
    'daily_anagram',
  ]) {
    testWidgets(
      '$mode paid help carries quote and period and disables offline spending',
      (t) async {
        final fixture = WordFixture(paid: true);
        await mount(
          t,
          DailyWordsPage(mode: mode, service: fixture),
          large: true,
        );
        await t.scrollUntilVisible(
          find
              .byWidgetPredicate(
                (w) => w is PaidHintButton && w.sku == 'boost_basic',
              )
              .hitTestable(),
          250,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 40,
        );
        final support = t
            .widgetList<PaidHintButton>(find.byType(PaidHintButton))
            .first;
        expect(support.disabled, isFalse);
        expect(support.sku, 'boost_basic');
        await support.onUse({
          'boostId': 'boost_basic',
          'paymentSource': 'coins',
          'expectedPriceCoins': 25,
        });
        await t.pumpAndSettle();
        expect(fixture.sent?['period'], '2026-10-19');
        expect(fixture.sent?['revision'], 3);
        expect(fixture.sent?['expectedPriceCoins'], 25);
        expect(t.takeException(), isNull);
        await capture(t, '${mode}_paid_large');
        await mount(
          t,
          DailyWordsPage(
            key: UniqueKey(),
            mode: mode,
            service: WordFixture(paid: true, offline: true),
          ),
        );
        await t.scrollUntilVisible(
          find
              .byWidgetPredicate(
                (w) => w is PaidHintButton && w.sku == 'boost_basic',
              )
              .hitTestable(),
          250,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 40,
        );
        expect(
          t
              .widgetList<PaidHintButton>(find.byType(PaidHintButton))
              .every((b) => b.disabled),
          isTrue,
        );
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      },
    );
    for (final light in [false, true]) {
      testWidgets(
        '$mode ${light ? 'light' : 'dark'} game/hint/result/archives',
        (t) async {
          for (final stage in ['game', 'hint', 'result']) {
            await mount(
              t,
              DailyWordsPage(
                key: ValueKey('$mode-$stage'),
                mode: mode,
                service: WordFixture(stage: stage),
              ),
              light: light,
            );
            expect(t.takeException(), isNull);
            expect(find.text('0 enerji'), findsOneWidget);
            await capture(t, '${mode}_${light ? 'light' : 'dark'}_$stage');
            if (stage == 'result') {
              expect(find.text('Ustalık'), findsOneWidget);
              expect(find.text('Yanıtla'), findsNothing);
              final card = find.byType(HubResultCard);
              expect(t.widget<HubResultCard>(card).tone, HubResultTone.gold);
              for (final text in [
                'RESMÎ SONUÇ',
                '+${mode == 'passa_weekly' ? 2 : 3} Link Coin',
                '+6 XP',
              ]) {
                expect(
                  find.descendant(of: card, matching: find.text(text)),
                  findsOneWidget,
                  reason: text,
                );
              }
            }
          }
          await t.tap(find.byTooltip('30 günlük arşiv'));
          await t.pumpAndSettle();
          expect(find.text('Günlük seri · 4 gün'), findsOneWidget);
          expect(t.takeException(), isNull);
          await capture(t, '${mode}_${light ? 'light' : 'dark'}_archive');
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump();
        },
      );
    }
    testWidgets('$mode fits 320px / 1.8 text without overflow', (t) async {
      await mount(
        t,
        DailyWordsPage(
          mode: mode,
          service: WordFixture(longWord: mode == 'daily_lingo'),
        ),
        large: true,
      );
      expect(t.takeException(), isNull);
      await capture(t, '${mode}_large');
      await t.drag(find.byType(ListView).first, const Offset(0, -800));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump();
    });
  }
  testWidgets(
    'Lingo submits pinned identity and preserves typed text on offline read-only page',
    (t) async {
      final service = WordFixture();
      await mount(t, DailyWordsPage(mode: 'daily_lingo', service: service));
      await t.enterText(find.byType(TextField), 'DZEKO');
      await t.ensureVisible(find.text('Yanıtla'));
      await t.tap(find.text('Yanıtla'));
      await t.pumpAndSettle();
      expect(service.sent?['answer'], 'DZEKO');
      expect(service.sent?['revision'], 3);
      expect(service.sent?['packId'], 'pack-test');
      expect(service.sent?['questionId'], 'q-one');
      await mount(
        t,
        DailyWordsPage(
          key: const ValueKey('offline'),
          mode: 'daily_lingo',
          service: WordFixture(offline: true),
        ),
      );
      expect(t.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Anagram tile input preserves typed text and local shuffle makes zero network calls',
    (t) async {
      final service = WordFixture();
      await mount(t, DailyWordsPage(mode: 'daily_anagram', service: service));
      await t.enterText(find.byType(TextField), 'G');
      await t.pump();
      await t.tap(find.widgetWithText(OutlinedButton, 'U').first);
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'GU');
      // Backspace restores the U tile.
      await t.enterText(find.byType(TextField), 'G');
      await t.pump();
      expect(
        t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'U').first).onPressed,
        isNotNull,
      );
      String currentLetters() => ['R', 'E', 'G', 'U', 'L']
          .where((l) => find.widgetWithText(OutlinedButton, l).evaluate().isNotEmpty)
          .length == 5
          ? t
                .widgetList<Text>(
                  find.descendant(
                    of: find.byType(OutlinedButton),
                    matching: find.byType(Text),
                  ),
                )
                .map((w) => w.data ?? '')
                .join()
          : '';
      final before = currentLetters();
      await t.tap(find.text('Yeniden karıştır'));
      await t.pump();
      final after = currentLetters();
      expect(service.mutateCalls, 0);
      expect(after, isNot(before));
      expect((after.split('')..sort()).join(), (before.split('')..sort()).join());
    },
  );
  testWidgets(
    'Passaparola cannot pass twice; weekly has explicit start and practice has separate entry',
    (t) async {
      await mount(
        t,
        DailyWordsPage(
          mode: 'passa_daily',
          service: WordFixture(stage: 'hint'),
        ),
      );
      expect(
        t
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Pas'))
            .onPressed,
        isNull,
      );
      await mount(
        t,
        DailyWordsPage(
          key: const ValueKey('weekly'),
          mode: 'passa_weekly',
          service: WordFixture(stage: 'intro'),
        ),
      );
      expect(find.text('240 saniyeyi başlat'), findsOneWidget);
      await capture(t, 'weekly_intro');
      await mount(t, const AnagramPage());
      expect(find.text('Sekizli Pratik'), findsOneWidget);
      expect(find.text('Günün Anagramı'), findsOneWidget);
      await capture(t, 'anagram_modes');
    },
  );
  testWidgets(
    'validation error does not lock input and clears when user types',
    (t) async {
      final service = WordFixture()
        ..mutateError = FirebaseFunctionsException(
          code: 'invalid-argument',
          message: 'Aynı uzunlukta, kategori sözlüğüne ait bir kelime yaz.',
        );
      await mount(t, DailyWordsPage(mode: 'daily_lingo', service: service));
      await t.enterText(find.byType(TextField), 'ZZZZZ');
      await t.ensureVisible(find.text('Yanıtla'));
      await t.tap(find.text('Yanıtla'));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('daily-words-action-error')),
        findsOneWidget,
      );
      expect(t.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      expect(
        t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Yanıtla')).onPressed,
        isNotNull,
      );
      await t.enterText(find.byType(TextField), 'D');
      await t.pump();
      expect(
        find.byKey(const ValueKey('daily-words-action-error')),
        findsNothing,
      );
    },
  );
  testWidgets(
    'background _refreshStatus ignores stale revision responses',
    (t) async {
      var loads = 0;
      late final WordFixture service;
      service = WordFixture(
        useHintV2: true,
        revisionOverride: 3,
        onLoad: (mode) async {
          loads++;
          final rev = loads == 1 ? 3 : 3;
          return {
            'mode': mode,
            'period': '2026-10-19',
            'packId': 'pack-test',
            'contentVersion': 'dw-test',
            'serverNow': service.now,
            'availability': true,
            'energyCost': 0,
            'rewardsEnabled': true,
            'linked': true,
            'offline': false,
            'session': {...service.session(mode), 'revision': rev},
            'dailyCompletion': {},
            'archive': {'streak': 0, 'days': [], 'weeks': []},
          };
        },
      );
      await mount(t, DailyWordsPage(mode: 'daily_lingo', service: service));
      await t.enterText(find.byType(TextField), 'DZEKO');
      await t.ensureVisible(find.text('Yanıtla'));
      await t.tap(find.text('Yanıtla'));
      await t.pumpAndSettle();
      expect(loads, 2);
      // Next move must send revision 4, NOT the stale revision 3 from background load.
      await t.enterText(find.byType(TextField), 'NEUER');
      await t.ensureVisible(find.text('Yanıtla'));
      await t.tap(find.text('Yanıtla'));
      await t.pumpAndSettle();
      expect(service.sent?['revision'], 4);
    },
  );
  testWidgets(
    'Lingo input normalizes Turkish characters, limits to word length, and Sil deletes one letter',
    (t) async {
      final service = WordFixture();
      await mount(t, DailyWordsPage(mode: 'daily_lingo', service: service));
      await t.enterText(find.byType(TextField), 'güler 123!');
      await t.pump();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'GULER',
      );
      final del = find.text('Sil');
      await t.scrollUntilVisible(
        del,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(del);
      await t.pump();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'GULE',
      );
    },
  );
  testWidgets(
    'Anagram reveal and daily Passaparola skip ask for confirmation before acting',
    (t) async {
      final anag = WordFixture();
      await mount(t, DailyWordsPage(mode: 'daily_anagram', service: anag));
      final revBtn = find.text('Bu cevabı aç · 0 puan');
      await t.scrollUntilVisible(
        revBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(revBtn);
      await t.pumpAndSettle();
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(anag.mutateCalls, 0);
      await t.tap(revBtn);
      await t.pumpAndSettle();
      await t.tap(find.text('Cevabı aç'));
      await t.pumpAndSettle();
      expect(anag.sent?['action'], 'reveal');
      await t.pumpWidget(const SizedBox.shrink());

      final passa = WordFixture();
      await mount(t, DailyWordsPage(mode: 'passa_daily', service: passa));
      final skipBtn = find.text('Boş bırak · yanlış');
      await t.scrollUntilVisible(
        skipBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(skipBtn);
      await t.pumpAndSettle();
      await t.tap(find.text('Vazgeç'));
      await t.pumpAndSettle();
      expect(passa.mutateCalls, 0);
      await t.tap(skipBtn);
      await t.pumpAndSettle();
      await t.tap(find.text('Boş bırak'));
      await t.pumpAndSettle();
      expect(passa.sent?['action'], 'skip');
    },
  );
  testWidgets(
    'Anagram result shows İpucu v2 count and penalty, practice shows records, weekly archive hides daily rows',
    (t) async {
      final res = WordFixture(
        stage: 'result',
        roundOverrides: {
          'hintCount': 4,
          'hintPenalty': 40,
          'hintsUsed': ['milliyet', 'mevki', 'son_harf', 'bir_kulup'],
        },
      );
      await mount(t, DailyWordsPage(mode: 'daily_anagram', service: res));
      final tile = find.text('Arda Güler · 90 puan');
      await t.scrollUntilVisible(
        tile,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(tile);
      await t.pumpAndSettle();
      expect(find.textContaining('4 ipucu · −40 puan'), findsOneWidget);
      expect(find.textContaining('Ülke/mevki ipucu: yok'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());

      final practice = WordFixture(
        stage: 'intro',
        recordsOverride: {'best': 720, 'completed': 3},
        assistedRecordsOverride: {'best': 650, 'completed': 1},
      );
      await mount(
        t,
        DailyWordsPage(mode: 'anagram_practice', service: practice),
      );
      expect(find.text('Temiz rekor: 720 / 800 · 3 seri'), findsOneWidget);
      expect(find.text('Yardımlı rekor: 650 / 800 · 1 seri'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());

      await mount(
        t,
        DailyWordsPage(mode: 'passa_weekly', service: WordFixture()),
      );
      await t.tap(find.byTooltip('30 günlük arşiv'));
      await t.pumpAndSettle();
      expect(find.text('2026-10-12 haftası'), findsOneWidget);
      expect(find.widgetWithText(ListTile, '2026-10-19'), findsNothing);
      expect(find.widgetWithText(ListTile, '2026-10-18'), findsNothing);
    },
  );
}
