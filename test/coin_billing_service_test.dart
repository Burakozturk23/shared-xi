import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_xi/screens/coin_packs_page.dart';
import 'package:shared_xi/services/coin_billing_service.dart';

class FakeCoins implements CoinBillingGateway {
  @override
  String? uid = 'alice';
  final stream = StreamController<List<PurchaseDetails>>.broadcast();
  bool enabled = true;
  bool failVerification = false;
  int verified = 0, bought = 0, restored = 0;
  String? account;
  @override
  Stream<List<PurchaseDetails>> get purchases => stream.stream;
  @override
  Future<CoinCatalog> catalog() async =>
      CoinCatalog(enabled: enabled, accountId: 'bound-$uid');
  @override
  Future<List<ProductDetails>> products() async => coinProductAmounts.keys
      .map(
        (id) => ProductDetails(
          id: id,
          title: id,
          description: '',
          price: '₺49,99',
          rawPrice: 49.99,
          currencyCode: 'TRY',
        ),
      )
      .toList();
  @override
  Future<bool> buy(ProductDetails product, String accountId) async {
    bought++;
    account = accountId;
    return true;
  }

  @override
  Future<void> restore() async {
    restored++;
  }

  @override
  Future<void> verify(PurchaseDetails purchase) async {
    verified++;
    if (failVerification) throw StateError('offline');
  }
}

PurchaseDetails purchase(
  PurchaseStatus status, {
  String productId = 'linkball_coins_500',
}) => PurchaseDetails(
  productID: productId,
  verificationData: PurchaseVerificationData(
    localVerificationData: '',
    serverVerificationData: 'test-token',
    source: 'google_play',
  ),
  transactionDate: '1',
  status: status,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeCoins gateway;
  late CoinBillingService service;
  setUp(() {
    gateway = FakeCoins();
    service = CoinBillingService(gateway);
  });
  tearDown(() async {
    service.dispose();
    await gateway.stream.close();
  });
  test(
    'pending, canceled, error and Premium events cannot grant coins',
    () async {
      await service.handle([purchase(PurchaseStatus.pending)]);
      expect(service.purchasing, true);
      await service.handle([
        purchase(PurchaseStatus.canceled),
        purchase(PurchaseStatus.error),
        purchase(
          PurchaseStatus.purchased,
          productId: 'linkball_premium_monthly',
        ),
      ]);
      expect(gateway.verified, 0);
      expect(service.purchasing, false);
    },
  );
  test(
    'purchase and restore callbacks only verify once per session/account',
    () async {
      await service.handle([
        purchase(PurchaseStatus.purchased),
        purchase(PurchaseStatus.restored),
      ]);
      expect(gateway.verified, 1);
      expect(service.message, contains('doğrulandı'));
    },
  );
  test('verification outage can be retried without claiming success', () async {
    gateway.failVerification = true;
    await service.handle([purchase(PurchaseStatus.purchased)]);
    expect(service.message, contains('henüz doğrulanamadı'));
    gateway.failVerification = false;
    await service.handle([purchase(PurchaseStatus.restored)]);
    expect(gateway.verified, 2);
    expect(service.message, contains('doğrulandı'));
  });
  test('disabled sales still recover paid purchases', () async {
    gateway.enabled = false;
    await service.refresh();
    expect(service.enabled, false);
    expect(service.products, isEmpty);
    expect(gateway.restored, 1);
    await service.handle([purchase(PurchaseStatus.restored)]);
    expect(gateway.verified, 1);
  });
  test(
    'purchase uses the catalog account and rejects stale account changes',
    () async {
      await service.refresh();
      final product = service.products.first;
      gateway.uid = 'bob';
      await service.buy(product);
      expect(gateway.bought, 0);
      gateway.uid = 'alice';
      await service.buy(product);
      expect(gateway.bought, 1);
      expect(gateway.account, 'bound-alice');
      await service.buy(product);
      expect(gateway.bought, 1);
    },
  );
  test('anonymous sessions cannot verify or restore purchases', () async {
    gateway.uid = null;
    await service.refresh();
    await service.handle([purchase(PurchaseStatus.purchased)]);
    expect(gateway.verified, 0);
    expect(gateway.restored, 0);
  });
  testWidgets(
    'three packages display Play prices and recovery on narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(home: CoinPacksPage(service: service)),
      );
      await tester.pumpAndSettle();
      expect(find.text('500 Link Coin'), findsOneWidget);
      expect(find.text('1400 Link Coin'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('3200 Link Coin'), 180);
      expect(find.text('3200 Link Coin'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Satın almaları kontrol et'),
        180,
      );
      await tester.tap(find.text('Satın almaları kontrol et'));
      expect(gateway.restored, 2);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'handle keeps purchasing true across multiple verifications and resume while in-flight',
    () async {
      final completer = Completer<void>();
      final gate = _ControlledVerifyCoins(() => completer.future);
      final svc = CoinBillingService(gate);
      addTearDown(() async {
        svc.dispose();
        await gate.stream.close();
      });

      final p1 = PurchaseDetails(
        productID: 'linkball_coins_500',
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: 'tok-1',
          source: 'google_play',
        ),
        transactionDate: '1',
        status: PurchaseStatus.purchased,
      );
      final p2 = PurchaseDetails(
        productID: 'linkball_coins_1400',
        verificationData: PurchaseVerificationData(
          localVerificationData: '',
          serverVerificationData: 'tok-2',
          source: 'google_play',
        ),
        transactionDate: '2',
        status: PurchaseStatus.purchased,
      );

      final fut = svc.handle([p1, p2]);
      await Future<void>.delayed(Duration.zero);
      expect(svc.purchasing, isTrue);

      // Resuming while verification is in flight MUST NOT clear purchasing.
      svc.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(svc.purchasing, isTrue);

      completer.complete();
      await fut;
      expect(svc.purchasing, isFalse);
      expect(gate.verified, 2);
    },
  );

  test(
    'user-initiated restore sets restoring flag and shows empty feedback when nothing returns',
    () async {
      final gate = FakeCoins();
      final svc = CoinBillingService(gate);
      addTearDown(() async {
        svc.dispose();
        await gate.stream.close();
      });
      await svc.restore(userInitiated: true);
      expect(svc.restoring, isFalse);
      expect(svc.message, 'Bekleyen satın alma bulunamadı.');
    },
  );

  testWidgets(
    'CoinPacksPage shows SocialAccountGate for guests and disables restore while restoring',
    (tester) async {
      gateway.uid = null;
      await tester.pumpWidget(
        MaterialApp(home: CoinPacksPage(service: service)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Link Coin bakiyen hesabında güvende.'), findsOneWidget);

      gateway.uid = 'alice';
      final restoreWait = Completer<void>();
      final slowGate = _SlowRestoreCoins(() => restoreWait.future);
      final slowSvc = CoinBillingService(slowGate);
      addTearDown(() async {
        slowSvc.dispose();
        await slowGate.stream.close();
      });
      await tester.pumpWidget(
        MaterialApp(key: UniqueKey(), home: CoinPacksPage(service: slowSvc)),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Kontrol ediliyor…'),
        180,
      );
      final restoreBtn = find.widgetWithText(OutlinedButton, 'Kontrol ediliyor…');
      expect(restoreBtn, findsOneWidget);
      expect(tester.widget<OutlinedButton>(restoreBtn).onPressed, isNull);
      restoreWait.complete();
      await tester.pumpAndSettle();
    },
  );
}

class _SlowRestoreCoins extends FakeCoins {
  _SlowRestoreCoins(this._wait);
  final Future<void> Function() _wait;
  @override
  Future<void> restore() => _wait();
}

class _ControlledVerifyCoins extends FakeCoins {
  _ControlledVerifyCoins(this._wait);
  final Future<void> Function() _wait;
  @override
  Future<void> verify(PurchaseDetails purchase) async {
    verified++;
    await _wait();
  }
}
