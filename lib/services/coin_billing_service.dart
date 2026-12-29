import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'auth_service.dart';
import 'cloud_bootstrap.dart';
import 'monetization_analytics.dart';

const coinProductAmounts = <String, int>{
  'linkball_coins_500': 500,
  'linkball_coins_1400': 1400,
  'linkball_coins_3200': 3200,
};

class CoinCatalog {
  const CoinCatalog({required this.enabled, required this.accountId});
  final bool enabled;
  final String accountId;
}

abstract class CoinBillingGateway {
  String? get uid;
  Stream<List<PurchaseDetails>> get purchases;
  Future<CoinCatalog> catalog();
  Future<List<ProductDetails>> products();
  Future<bool> buy(ProductDetails product, String accountId);
  Future<void> restore();
  Future<void> verify(PurchaseDetails purchase);
}

class PlayCoinBillingGateway implements CoinBillingGateway {
  FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
    app: Firebase.app(),
    region: 'europe-west1',
  );
  @override
  String? get uid => AuthService.isGoogleAccount ? AuthService.uid : null;
  @override
  Stream<List<PurchaseDetails>> get purchases =>
      InAppPurchase.instance.purchaseStream;
  Future<Map<String, dynamic>> _callWithTokenRetry(
    String name, [
    Map<String, dynamic>? payload,
  ]) async {
    final user = AuthService.currentUser;
    Future<HttpsCallableResult<dynamic>> invoke() =>
        _functions.httpsCallable(name).call(payload);
    HttpsCallableResult<dynamic> response;
    try {
      response = await invoke();
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'unauthenticated' ||
          user == null ||
          AuthService.uid != user.uid) {
        rethrow;
      }
      try {
        await user.getIdToken(true);
      } catch (_) {
        throw e;
      }
      response = await invoke();
    }
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<CoinCatalog> catalog() async {
    final data = await _callWithTokenRetry('getCoinPurchaseCatalog');
    final id = data['accountId'] as String? ?? '';
    if (data['ok'] != true || !RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) {
      throw StateError('Mağaza doğrulanamadı.');
    }
    return CoinCatalog(enabled: data['enabled'] == true, accountId: id);
  }

  @override
  Future<List<ProductDetails>> products() async {
    if (!await InAppPurchase.instance.isAvailable()) {
      throw StateError('Google Play kullanılamıyor.');
    }
    final result = await InAppPurchase.instance.queryProductDetails(
      coinProductAmounts.keys.toSet(),
    );
    if (result.error != null) throw StateError('Ürünler yüklenemedi.');
    return result.productDetails
        .where((p) => coinProductAmounts.containsKey(p.id))
        .toList()
      ..sort(
        (a, b) =>
            coinProductAmounts[a.id]!.compareTo(coinProductAmounts[b.id]!),
      );
  }

  @override
  Future<bool> buy(ProductDetails product, String accountId) =>
      InAppPurchase.instance.buyConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          applicationUserName: accountId,
        ),
        autoConsume: false,
      );
  @override
  Future<void> restore() => InAppPurchase.instance.restorePurchases();
  @override
  Future<void> verify(PurchaseDetails purchase) async {
    if (purchase.verificationData.source != 'google_play') {
      throw StateError('Google Play satın alması gerekli.');
    }
    final data = await _callWithTokenRetry('verifyCoinPurchase', {
      'productId': purchase.productID,
      'purchaseToken': purchase.verificationData.serverVerificationData,
    });
    if (data['ok'] != true || data['consumed'] != true) {
      throw StateError('Satın alma doğrulaması bekliyor.');
    }
    // Google Play consumption/acknowledgement is completed by the backend.
    // Do not auto-consume or acknowledge before the durable wallet grant.
  }
}

class CoinBillingService extends ChangeNotifier with WidgetsBindingObserver {
  CoinBillingService(this.gateway);
  final CoinBillingGateway gateway;
  static final instance = CoinBillingService(PlayCoinBillingGateway());
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  StreamSubscription<dynamic>? _authSubscription;
  final Set<String> _inFlight = {};
  final Set<String> _done = {};
  List<ProductDetails> products = [];
  String message = '';
  bool loading = false;
  bool enabled = false;
  bool purchasing = false;
  bool restoring = false;
  String? _catalogUid;
  String _accountId = '';
  int _generation = 0;
  int _handledSeq = 0;
  bool _disposed = false;

  static Future<void> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await CloudBootstrap.ensureInitialized();
      final service = instance;
      service.listen();
      WidgetsBinding.instance.addObserver(service);
      service._authSubscription ??= AuthService.userChanges.listen((_) {
        unawaited(service.refresh());
      });
    } catch (_) {
      instance.message =
          'Google Play bağlantısı kurulamadı. Mağazadan tekrar deneyebilirsin.';
    }
  }

  void listen() {
    _subscription ??= gateway.purchases.listen(
      (events) {
        unawaited(handle(events));
      },
      onError: (Object _) {
        message = 'Satın alma bağlantısı kesildi. Satın almaları kontrol et.';
        purchasing = false;
        _emit();
      },
    );
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    final uid = gateway.uid;
    enabled = false;
    products = [];
    _accountId = '';
    _catalogUid = uid;
    purchasing = false;
    message = '';
    if (uid == null) {
      loading = false;
      _emit();
      return;
    }
    loading = true;
    _emit();
    try {
      listen();
      final catalog = await gateway.catalog();
      final details = catalog.enabled
          ? await gateway.products()
          : <ProductDetails>[];
      if (generation != _generation || gateway.uid != uid) return;
      enabled = catalog.enabled;
      _accountId = catalog.accountId;
      products = details;
      message = !enabled
          ? 'Coin paketleri yakında satışta.'
          : products.length < coinProductAmounts.length
          ? 'Bazı paketler şu anda Google Play’de kullanılamıyor.'
          : '';
    } catch (_) {
      if (generation == _generation) {
        message = 'Paketler yüklenemedi. Tekrar deneyebilirsin.';
      }
    } finally {
      if (generation == _generation) {
        loading = false;
        _emit();
      }
    }
    // Recovery remains available when new sales are disabled or catalog fails.
    if (gateway.uid == uid) await restore();
  }

  Future<void> buy(ProductDetails product) async {
    if (!enabled ||
        purchasing ||
        gateway.uid == null ||
        gateway.uid != _catalogUid ||
        !products.contains(product) ||
        _accountId.isEmpty) {
      return;
    }
    purchasing = true;
    unawaited(
      MonetizationAnalytics.instance.purchaseStarted(
        flow: 'coin_pack',
        productId: product.id,
      ),
    );
    message = 'Google Play açılıyor…';
    _emit();
    try {
      if (!await gateway.buy(product, _accountId)) {
        purchasing = false;
        message = 'Satın alma başlatılamadı.';
      }
    } catch (_) {
      purchasing = false;
      message = 'Satın alma başlatılamadı. Tekrar deneyebilirsin.';
    }
    _emit();
  }

  Future<void> restore({bool userInitiated = false}) async {
    if (gateway.uid == null || restoring) return;
    restoring = true;
    final seqBefore = _handledSeq;
    if (userInitiated) {
      message = 'Satın almalar kontrol ediliyor…';
    }
    _emit();
    try {
      await gateway.restore();
      if (userInitiated &&
          _handledSeq == seqBefore &&
          _inFlight.isEmpty &&
          !purchasing &&
          gateway.uid != null) {
        message = 'Bekleyen satın alma bulunamadı.';
      }
    } catch (_) {
      message =
          'Satın almalar kontrol edilemedi. Bağlantını kontrol edip tekrar dene.';
    } finally {
      restoring = false;
      _emit();
    }
  }

  Future<void> handle(List<PurchaseDetails> events) async {
    var keepPending = false;
    try {
      for (final purchase in events) {
        if (!coinProductAmounts.containsKey(purchase.productID)) continue;
        final uid = gateway.uid;
        if (uid == null) continue;
        switch (purchase.status) {
          case PurchaseStatus.pending:
            keepPending = true;
            purchasing = true;
            message = 'Ödeme onayı bekleniyor. Onaylanınca coinlerin eklenecek.';
            _emit();
            continue;
          case PurchaseStatus.canceled:
            keepPending = false;
            message = 'Satın alma iptal edildi; coin eklenmedi.';
            _emit();
            continue;
          case PurchaseStatus.error:
            keepPending = false;
            message = 'Ödeme tamamlanamadı. Satın almaları kontrol edebilirsin.';
            _emit();
            continue;
          case PurchaseStatus.purchased:
          case PurchaseStatus.restored:
            keepPending = false;
            _handledSeq++;
            break;
        }
        final key = '$uid:${purchase.verificationData.serverVerificationData}';
        if (_done.contains(key) || !_inFlight.add(key)) continue;
        purchasing = true;
        message = 'Satın alma doğrulanıyor…';
        _emit();
        try {
          await gateway.verify(purchase);
          _done.add(key);
          unawaited(
            MonetizationAnalytics.instance.purchaseCompleted(
              flow: 'coin_pack',
              productId: purchase.productID,
              restored: purchase.status == PurchaseStatus.restored,
            ),
          );
          if (gateway.uid == uid) {
            message = 'Satın alma doğrulandı. Link Coin bakiyen güncellendi.';
          }
        } catch (_) {
          if (gateway.uid == uid) {
            message =
                'Satın alma henüz doğrulanamadı. Aynı paketi tekrar almadan önce “Satın almaları kontrol et”e dokun.';
          }
        } finally {
          _inFlight.remove(key);
        }
      }
    } finally {
      purchasing = _inFlight.isNotEmpty || keepPending;
      _emit();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Pending store dialogs may have been canceled without a delivery event.
      if (_inFlight.isEmpty) {
        purchasing = false;
        _emit();
      }
      unawaited(restore());
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _subscription?.cancel();
    _authSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
