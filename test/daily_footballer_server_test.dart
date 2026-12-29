import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/controllers/daily_footballer_controller.dart';
import 'package:shared_xi/models/daily_footballer.dart';
import 'package:shared_xi/screens/daily_footballer_page.dart';
import 'package:shared_xi/services/energy_service.dart';
import 'package:shared_xi/services/story_support_service.dart';
import 'package:shared_xi/services/daily_footballer_store.dart';
import 'package:shared_xi/widgets/paid_hint_button.dart';
import 'daily_footballer_test.dart' show MemoryFootballerStore, sampleCatalog;

class FootballerWire extends EnergyService {
  final calls = <Map<String, dynamic>>[];
  bool hint = false;
  @override
  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> input = const {},
  ]) async {
    calls.add({'name': name, ...input});
    if (name == 'actDailyFootballer' && input['action'] == 'hint') hint = true;
    return {
      'legacy': false,
      'catalog': {
        'version': sampleCatalog.version,
        'asOf': sampleCatalog.asOf,
        'players': sampleCatalog.players.map((p) => p.toJson()).toList(),
      },
      'serverNow': DateTime.utc(2026, 10, 6).millisecondsSinceEpoch,
      'session': {
        'id': 'df',
        'dayKey': '2026-10-06',
        'catalogVersion': sampleCatalog.version,
        'asOf': sampleCatalog.asOf,
        'revision': hint ? 2 : 1,
        'finished': false,
        'won': false,
        'target': null,
        'guesses': [sampleCatalog.players[1].toJson()],
        'hintUsed': hint,
        'hint': hint ? 'Adı A harfiyle başlıyor.' : null,
        'assisted': hint,
        'clues': {
          '1': [
            for (final label in [
              'Ülke',
              'Kulüp',
              'Lig',
              'Mevki',
              'Yaş',
              'Forma',
            ])
              {'label': label, 'value': 'Kayıtlı değer', 'match': 'different'},
          ],
        },
        'support': {
          'version': 1,
          'adRemaining': 1,
          'products': [
            {'id': 'boost_basic', 'priceCoins': 25, 'ads': true},
          ],
        },
      },
    };
  }
}

class _HintV2Wire extends EnergyService {
  _HintV2Wire({
    required this.guessesCount,
    required this.adsRemaining,
    this.isimUsed = false,
  });
  final int guessesCount;
  final int adsRemaining;
  bool isimUsed;
  @override
  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> input = const {},
  ]) async {
    if (name == 'actDailyFootballer' && input['action'] == 'hint') {
      isimUsed = true;
    }
    final guesses = sampleCatalog.players
        .take(guessesCount)
        .map((p) => p.toJson())
        .toList();
    return {
      'legacy': false,
      'catalog': {
        'version': sampleCatalog.version,
        'asOf': sampleCatalog.asOf,
        'players': sampleCatalog.players.map((p) => p.toJson()).toList(),
      },
      'serverNow': DateTime.utc(2026, 10, 6).millisecondsSinceEpoch,
      'session': {
        'id': 'df-v2',
        'dayKey': '2026-10-06',
        'catalogVersion': sampleCatalog.version,
        'asOf': sampleCatalog.asOf,
        'revision': isimUsed ? 2 : 1,
        'finished': false,
        'won': false,
        'target': null,
        'guesses': guesses,
        'hintUsed': isimUsed,
        'hint': isimUsed ? 'Adı İ harfiyle başlıyor.' : null,
        'assisted': isimUsed,
        'clues': {
          for (final g in guesses)
            '${g['id']}': [
              for (final label in [
                'Ülke',
                'Kulüp',
                'Lig',
                'Mevki',
                'Yaş',
                'Forma',
              ])
                {'label': label, 'value': 'Değer', 'match': 'different'},
            ],
        },
        'hintMenu': {
          'version': 2,
          'board': 'df-v2',
          'items': [
            {
              'id': 'milliyet',
              'label': 'Milliyet',
              'type': 'milliyet',
              'strong': false,
              'price': 25,
              'used': false,
              'result': null,
              'why': 'Ülkesini gösterir.',
            },
            {
              'id': 'isim_ipucu',
              'label': 'İsim ipucu',
              'type': 'isim',
              'strong': true,
              'price': 50,
              'used': isimUsed,
              'result': isimUsed ? 'Adı İ harfiyle başlıyor.' : null,
              'why': 'İlk harfini verir.',
            },
          ],
          'suggested': ['milliyet', 'isim_ipucu'],
          'ads': {'allowed': true, 'remaining': adsRemaining, 'credits': {}},
          'assisted': isimUsed,
        },
      },
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'server target permutation agrees with existing Dart catalog across dates',
    () {
      final c = DailyFootballerCatalog.fromJson(
        jsonDecode(
          File('assets/data/daily_footballer_catalog.json').readAsStringSync(),
        ),
      );
      final vectors =
          jsonDecode(
                File(
                  'test/support/daily_footballer_targets.json',
                ).readAsStringSync(),
              )
              as List;
      for (final v in vectors) {
        expect(
          c.targetFor(DateTime.parse('${v['day']}T12:00:00Z')).id,
          v['id'],
        );
      }
    },
  );
  test(
    'legacy local save migrates to only one account and is guarded on account switch',
    () async {
      SharedPreferences.setMockInitialValues({
        LocalDailyFootballerStore.key: 'legacy',
      });
      var uid = 'alice';
      final alice = LocalDailyFootballerStore(
        userId: 'alice',
        currentUser: () => uid,
      );
      expect(await alice.read(), 'legacy');
      final bob = LocalDailyFootballerStore(
        userId: 'bob',
        currentUser: () => 'bob',
      );
      expect(await bob.read(), isNull);
      await bob.write('bob progress');
      expect(await alice.read(), 'legacy');
      uid = 'bob';
      await expectLater(alice.read(), throwsStateError);
      await expectLater(alice.write('bad'), throwsStateError);
      expect(await bob.read(), 'bob progress');
    },
  );
  testWidgets(
    'server footballer hides target and sends paid hint with authoritative revision',
    (t) async {
      t.view.physicalSize = const Size(320, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final wire = FootballerWire();
      final support = StorySupportService(
        transport: wire,
        currentUser: () => 'alice',
        useCallable: 'actDailyFootballer',
        loadCallable: 'getDailyFootballer',
        watchPlacement: 'daily_footballer_hint',
      );
      final game = DailyFootballerController(
        catalog: sampleCatalog,
        store: MemoryFootballerStore(),
        watchAd: () async => throw StateError('legacy ad must not run'),
        server: support,
        clock: () => DateTime.utc(2026, 10, 6),
      );
      addTearDown(game.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
            child: DailyFootballerPage(controller: game),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(game.round!.knownTarget, isNull);
      expect(game.round!.compare(game.round!.guesses.first).length, 6);
      expect(find.byKey(const ValueKey('daily-answer')), findsNothing);
      final target = find.byType(PaidHintButton).hitTestable();
      await t.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 40,
      );
      await t.pumpAndSettle();
      await t.widget<PaidHintButton>(target).onUse({
        'boostId': 'boost_basic',
        'paymentSource': 'coins',
        'expectedPriceCoins': 25,
      });
      await t.pumpAndSettle();
      expect(wire.calls.last['action'], 'hint');
      expect(wire.calls.last['revision'], 1);
      expect(wire.calls.last['sessionId'], 'df');
      expect(wire.calls.last['requestId'], matches(RegExp(r'^[a-f0-9]{32}$')));
      expect(game.round!.assisted, true);
      expect(game.round!.hint, 'Adı A harfiyle başlıyor.');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'hint v2 enables +1 tahmin from hintMenu.ads.remaining and disables when 0',
    (t) async {
      Future<FilledButton> mountExtra(int adsRemaining) async {
        final wire = _HintV2Wire(guessesCount: 6, adsRemaining: adsRemaining);
        final support = StorySupportService(
          transport: wire,
          currentUser: () => 'alice',
          useCallable: 'actDailyFootballer',
          loadCallable: 'getDailyFootballer',
          watchPlacement: 'daily_footballer_hint',
        );
        final game = DailyFootballerController(
          catalog: sampleCatalog,
          store: MemoryFootballerStore(),
          watchAd: () async => false,
          server: support,
          clock: () => DateTime.utc(2026, 10, 6),
        );
        addTearDown(game.dispose);
        await t.pumpWidget(
          MaterialApp(home: DailyFootballerPage(controller: game)),
        );
        await t.pumpAndSettle();
        final btn = find.byKey(const ValueKey('daily-extra'));
        await t.scrollUntilVisible(
          btn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        return t.widget<FilledButton>(btn);
      }

      expect((await mountExtra(1)).onPressed, isNotNull);
      await t.pumpWidget(const SizedBox.shrink());
      expect((await mountExtra(0)).onPressed, isNull);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'hint v2 keeps hintEntry visible after isim_ipucu is used and hides legacy İsim ipucun row',
    (t) async {
      final wire = _HintV2Wire(guessesCount: 0, adsRemaining: 1, isimUsed: false);
      final support = StorySupportService(
        transport: wire,
        currentUser: () => 'alice',
        useCallable: 'actDailyFootballer',
        loadCallable: 'getDailyFootballer',
        watchPlacement: 'daily_footballer_hint',
      );
      final game = DailyFootballerController(
        catalog: sampleCatalog,
        store: MemoryFootballerStore(),
        watchAd: () async => false,
        server: support,
        clock: () => DateTime.utc(2026, 10, 6),
      );
      addTearDown(game.dispose);
      await t.pumpWidget(
        MaterialApp(home: DailyFootballerPage(controller: game)),
      );
      await t.pumpAndSettle();
      expect(
        find.text(
          'Milliyet, lig, yaş veya isim ipucunu dilediğin zaman açabilirsin.',
        ),
        findsOneWidget,
      );
      await game.paidHint({
        'itemId': 'isim_ipucu',
        'paymentSource': 'coins',
        'expectedPriceCoins': 50,
      });
      await t.pumpAndSettle();
      expect(game.round!.hintUsed, isTrue);
      expect(find.text('İsim ipucun'), findsNothing);
      expect(find.byKey(const ValueKey('hint-entry')), findsOneWidget);
      final hintBtn = find.byKey(const ValueKey('hint-button'));
      await t.scrollUntilVisible(
        hintBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(t.widget<FilledButton>(hintBtn).onPressed, isNotNull);
      expect(
        find.textContaining('Adı İ harfiyle başlıyor.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'v2 help sheet shows dynamic club count and early hint copy, and message never locks HintButton',
    (t) async {
      final wire = _HintV2Wire(guessesCount: 0, adsRemaining: 1, isimUsed: false);
      final support = StorySupportService(
        transport: wire,
        currentUser: () => 'alice',
        useCallable: 'actDailyFootballer',
        loadCallable: 'getDailyFootballer',
        watchPlacement: 'daily_footballer_hint',
      );
      final game = DailyFootballerController(
        catalog: sampleCatalog,
        store: MemoryFootballerStore(),
        watchAd: () async => false,
        server: support,
        clock: () => DateTime.utc(2026, 10, 6),
      );
      addTearDown(game.dispose);
      await t.pumpWidget(
        MaterialApp(home: DailyFootballerPage(controller: game)),
      );
      await t.pumpAndSettle();
      game.message = 'Geçici hata';
      game.notifyListeners();
      await t.pumpAndSettle();
      final hintBtn = find.byKey(const ValueKey('hint-button'));
      expect(t.widget<FilledButton>(hintBtn).onPressed, isNotNull);
      await t.tap(find.byTooltip('Nasıl oynanır?'));
      await t.pumpAndSettle();
      final clubCount = sampleCatalog.players.map((p) => p.clubId).toSet().length;
      expect(find.textContaining('$clubCount kulüp'), findsOneWidget);
      expect(find.textContaining('17 kulüp'), findsNothing);
      expect(
        find.textContaining('ilk tahminden önce de açabilirsin'),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
