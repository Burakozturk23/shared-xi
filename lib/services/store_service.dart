import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';

import '../models/cosmetics_models.dart';
import '../models/economy_models.dart';
import '../models/meta_boost_models.dart';
import '../models/store_models.dart';
import '../models/user_avatar_catalog.dart';
import 'auth_service.dart';
import 'cloud_bootstrap.dart';
import 'economy_service.dart';

class StoreService {
  StoreService._();

  static FirebaseFunctions get _functions => FirebaseFunctions.instanceFor(
    app: Firebase.app(),
    region: 'europe-west1',
  );

  static Future<Map<String, dynamic>> _callWithTokenRetry(
    String name, [
    Map<String, dynamic>? payload,
  ]) async {
    await CloudBootstrap.ensureInitialized();
    _requireGoogleAccount();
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
    return _map(response.data);
  }

  static Future<StoreCatalogSnapshot> fetchCatalog() async {
    final data = await _callWithTokenRetry('getStoreCatalog');

    if (data['ok'] != true) {
      throw StateError('Mağaza kataloğu yüklenemedi.');
    }

    final rawWallet = data['wallet'];
    final rawOffers = data['offers'];

    if (rawWallet is! Map || rawOffers is! List) {
      throw StateError('Mağaza kataloğu geçersiz veri döndürdü.');
    }

    final offers = <StoreOffer>[];

    for (final raw in rawOffers) {
      if (raw is! Map || raw['enabled'] == false) continue;

      final offer = StoreOffer.fromMap(Map<String, dynamic>.from(raw));

      if (offer.offerId.isEmpty ||
          offer.itemId.isEmpty ||
          offer.priceCoins <= 0) {
        continue;
      }

      if (offer.isAvatar && !UserAvatarCatalog.contains(offer.itemId)) continue;
      offers.add(offer);
    }

    offers.sort((a, b) {
      if (a.sortOrder != b.sortOrder) {
        return a.sortOrder.compareTo(b.sortOrder);
      }
      return a.offerId.compareTo(b.offerId);
    });

    final rawCosmetics = data['cosmetics'];
    final showcase = rawCosmetics is Map
        ? StoreShowcaseSnapshot.fromMap(Map<String, dynamic>.from(rawCosmetics))
        : const StoreShowcaseSnapshot.empty();

    return StoreCatalogSnapshot(
      inventory: {
        for (final entry in _map(data['inventory']).entries)
          if (entry.value is Map)
            entry.key: EconomyInventoryItem.fromMap(
              entry.key,
              _map(entry.value),
            ),
      },
      selectedAvatarId: data['selectedAvatarId']?.toString() ?? 'starter_ball',
      selectedKitId: data['selectedKitId']?.toString() ?? '',
      selectedFrameId: data['selectedFrameId']?.toString() ?? starterFrameId,
      selectedVsCardId: data['selectedVsCardId']?.toString() ?? starterVsCardId,
      selectedStageId: data['selectedStageId']?.toString() ?? starterStageId,
      selectedVictoryId:
          data['selectedVictoryId']?.toString() ?? starterVictoryId,
      selectedEmotes: (() {
        final rawList = data['selectedEmotes'];
        if (rawList is! List) return defaultEmoteLoadout;
        final cleaned = [
          for (final item in rawList)
            if (item != null && item.toString().trim().isNotEmpty)
              item.toString().trim(),
        ];
        return cleaned.isEmpty ? defaultEmoteLoadout : cleaned;
      })(),
      showcase: showcase,
      catalogVersion: _int(data['catalogVersion'], fallback: 1),
      wallet: EconomyWallet.fromMap(Map<String, dynamic>.from(rawWallet)),
      offers: List<StoreOffer>.unmodifiable(offers),
      boostGuide: StoreBoostGuide.listFrom(data['boostGuide']),
      legacyConverted: {
        for (final e in _map(data['legacyConverted']).entries)
          if (_int(e.value) > 0) e.key: _int(e.value),
      },
      hintsVersion: _int(data['hintsVersion']),
    );
  }

  /// Turns leftover last-letter and anagram stock into Temel bilgi. Returns
  /// the new inventory counts for the three items.
  static Future<Map<String, int>> convertLegacyBoosts() async {
    final data = await _callWithTokenRetry('convertLegacyBoosts');
    if (data['ok'] != true) throw StateError('Destekler çevrilemedi.');
    return {
      for (final e in _map(data['inventory']).entries) e.key: _int(e.value),
    };
  }

  static String newRequestId() {
    final random = Random.secure();
    return List.generate(
      24,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Future<EconomyPurchaseResult> purchase(StoreOffer offer) async {
    if (offer.isPreview) throw StateError('Bu avatar henüz satışta değil.');
    _requireGoogleAccount();
    final uid = AuthService.uid!;
    final store = await SharedPreferences.getInstance();
    final key = 'linkball.store.pending.$uid.${offer.offerId}';
    final requestId = store.getString(key) ?? newRequestId();
    // Persist before spending. An interrupted response/restart reuses the receipt ID.
    if (!await store.setString(key, requestId))
      throw StateError('İşlem kaydedilemedi.');
    if (AuthService.uid != uid) throw StateError('Hesabın değişti.');
    final result = await EconomyService.purchaseOffer(
      offer.offerId,
      expectedPriceCoins: offer.priceCoins,
      requestId: requestId,
    );
    await store.remove(key);
    return result;
  }

  static Future<EconomyPurchaseResult> purchaseCosmetic({
    required String itemId,
    required int expectedPriceCoins,
  }) async {
    _requireGoogleAccount();
    final uid = AuthService.uid!;
    final store = await SharedPreferences.getInstance();
    final key = 'linkball.cosmetic.pending.$uid.$itemId';
    final requestId = store.getString(key) ?? newRequestId();
    if (!await store.setString(key, requestId)) {
      throw StateError('İşlem kaydedilemedi.');
    }
    if (AuthService.uid != uid) throw StateError('Hesabın değişti.');
    final data = await _callWithTokenRetry('purchaseCosmeticItem', {
      'itemId': itemId,
      'expectedPriceCoins': expectedPriceCoins,
      'requestId': requestId,
    });
    if (data['ok'] != true) {
      throw StateError('Kozmetik satın alma doğrulanamadı.');
    }
    await store.remove(key);
    return EconomyPurchaseResult(
      purchased: data['purchased'] == true,
      alreadyOwned: data['alreadyOwned'] == true,
      priceCoins: _int(data['priceCoins']),
      coins: _int(data['coins']),
      item: EconomyInventoryItem.fromMap(itemId, _map(data['item'])),
    );
  }

  static Future<StoreBundlePurchaseResult> purchaseBundle({
    required String bundleId,
    required int expectedPriceCoins,
  }) async {
    _requireGoogleAccount();
    final uid = AuthService.uid!;
    final store = await SharedPreferences.getInstance();
    final key = 'linkball.bundle.pending.$uid.$bundleId';
    final requestId = store.getString(key) ?? newRequestId();
    if (!await store.setString(key, requestId)) {
      throw StateError('İşlem kaydedilemedi.');
    }
    if (AuthService.uid != uid) throw StateError('Hesabın değişti.');
    final data = await _callWithTokenRetry('purchaseStoreBundle', {
      'bundleId': bundleId,
      'expectedPriceCoins': expectedPriceCoins,
      'requestId': requestId,
    });
    if (data['ok'] != true) {
      throw StateError('Set satın alma doğrulanamadı.');
    }
    await store.remove(key);
    final rawGranted = data['grantedItemIds'] is List
        ? data['grantedItemIds'] as List
        : const [];
    return StoreBundlePurchaseResult(
      purchased: data['purchased'] == true,
      alreadyOwned: data['alreadyOwned'] == true,
      replayed: data['replayed'] == true,
      priceCoins: _int(data['priceCoins']),
      coins: _int(data['coins']),
      bundleId: data['bundleId']?.toString() ?? bundleId,
      grantedItemIds: [for (final id in rawGranted) id.toString()],
      inventory: {
        for (final entry in _map(data['inventory']).entries)
          if (entry.value is Map)
            entry.key: EconomyInventoryItem.fromMap(
              entry.key,
              _map(entry.value),
            ),
      },
    );
  }

  static Future<StoreCrateOpenResult> openCrate({
    required String crateId,
    required int expectedPriceCoins,
  }) async {
    _requireGoogleAccount();
    final uid = AuthService.uid!;
    final store = await SharedPreferences.getInstance();
    final key = 'linkball.crate.pending.$uid.$crateId';
    final requestId = store.getString(key) ?? newRequestId();
    if (!await store.setString(key, requestId)) {
      throw StateError('İşlem kaydedilemedi.');
    }
    if (AuthService.uid != uid) throw StateError('Hesabın değişti.');
    final data = await _callWithTokenRetry('openStoreCrate', {
      'crateId': crateId,
      'expectedPriceCoins': expectedPriceCoins,
      'requestId': requestId,
    });
    if (data['ok'] != true) {
      throw StateError('Kasa açılamadı.');
    }
    await store.remove(key);
    final reward = _map(data['reward']);
    final itemId = reward['itemId']?.toString() ?? '';
    final bonusMap = _map(data['bonusMetaBoost']);
    final supportMap = _map(data['supportReward']);
    return StoreCrateOpenResult(
      opened: data['opened'] == true,
      replayed: data['replayed'] == true,
      priceCoins: _int(data['priceCoins']),
      coins: _int(data['coins']),
      crateId: data['crateId']?.toString() ?? crateId,
      rewardItemId: itemId,
      rewardItemType: reward['itemType']?.toString() ?? '',
      rewardTitle: reward['title']?.toString() ?? '',
      rewardRarity: reward['rarity']?.toString() ?? 'standard',
      item: EconomyInventoryItem.fromMap(itemId, _map(data['item'])),
      bonusMetaBoost: bonusMap.isEmpty
          ? null
          : BonusMetaBoostDrop.fromMap(bonusMap),
      supportRewardItemId: supportMap['itemId']?.toString(),
      supportRewardTitle: supportMap['title']?.toString(),
      supportOverflowCoins: _int(supportMap['overflowCoins']),
      bonusCoins: _int(data['bonusCoins']),
    );
  }

  static Future<int> consume({
    required String itemId,
    required String modeId,
    required String roundId,
  }) async {
    final data = await _callWithTokenRetry('consumeStoreBoost', {
      'itemId': itemId,
      'modeId': modeId,
      'roundId': roundId,
    });
    if (data['ok'] != true || data['consumed'] != true)
      throw StateError('Destek kullanılamadı.');
    return _int(data['quantity']);
  }

  static Future<void> equip(String itemId) async {
    final data = await _callWithTokenRetry('equipStoreItem', {
      'itemId': itemId,
    });
    if (data['ok'] != true) throw StateError('Ürün seçilemedi.');
  }

  static Future<void> equipMany(List<String> itemIds) async {
    if (itemIds.isEmpty) return;
    final data = await _callWithTokenRetry('equipStoreItem', {
      'itemIds': itemIds,
    });
    if (data['ok'] != true) throw StateError('Set kuşanılamadı.');
  }

  static Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) async {
    final data = await _callWithTokenRetry('equipStoreItem', {
      'emoteLoadout': emoteLoadout,
    });
    if (data['ok'] != true) throw StateError('Tepki destesi kaydedilemedi.');
    final raw = data['selectedEmotes'];
    if (raw is List) {
      final parsed = [
        for (final e in raw)
          if (e != null && e.toString().trim().isNotEmpty)
            e.toString().trim(),
      ];
      if (parsed.isNotEmpty) return List<String>.unmodifiable(parsed);
    }
    return List<String>.unmodifiable(emoteLoadout);
  }

  static void _requireGoogleAccount() {
    if (!AuthService.isGoogleAccount || AuthService.uid == null) {
      throw StateError(
        'Mağazayı kullanmak için Google hesabına bağlı profil gerekli.',
      );
    }
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{};
  }

  static int _int(Object? value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }
}
