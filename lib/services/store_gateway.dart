import '../models/cosmetics_models.dart';
import '../models/store_models.dart';
import '../models/economy_models.dart';
import 'auth_service.dart';
import 'store_service.dart';
import 'monetization_analytics.dart';

class StoreGateway {
  const StoreGateway();
  bool get connected => AuthService.isGoogleAccount;
  Future<StoreCatalogSnapshot> load() => StoreService.fetchCatalog();
  Future<EconomyPurchaseResult> purchase(StoreOffer offer) =>
      StoreService.purchase(offer);
  Future<EconomyPurchaseResult> purchaseCosmetic({
    required String itemId,
    required int expectedPriceCoins,
  }) => StoreService.purchaseCosmetic(
    itemId: itemId,
    expectedPriceCoins: expectedPriceCoins,
  );
  Future<StoreBundlePurchaseResult> purchaseBundle({
    required String bundleId,
    required int expectedPriceCoins,
  }) => StoreService.purchaseBundle(
    bundleId: bundleId,
    expectedPriceCoins: expectedPriceCoins,
  );
  Future<StoreCrateOpenResult> openCrate({
    required String crateId,
    required int expectedPriceCoins,
  }) => StoreService.openCrate(
    crateId: crateId,
    expectedPriceCoins: expectedPriceCoins,
  );
  Future<void> equip(String itemId) => StoreService.equip(itemId);
  Future<void> equipMany(List<String> itemIds) async {
    if (runtimeType == StoreGateway) {
      return StoreService.equipMany(itemIds);
    }
    for (final id in itemIds) {
      await equip(id);
    }
  }
  Future<List<String>> saveEmoteLoadout(List<String> emoteLoadout) =>
      StoreService.saveEmoteLoadout(emoteLoadout);
  Future<Map<String, int>> convertLegacy() =>
      StoreService.convertLegacyBoosts();
  Future<int> consume(String itemId, String modeId, String roundId) =>
      StoreService.consume(itemId: itemId, modeId: modeId, roundId: roundId);
  Future<void> view() => MonetizationAnalytics.instance.surfaceViewed('store');
  Future<void> started(StoreOffer o) => MonetizationAnalytics.instance
      .storeOfferStarted(offerId: o.offerId, coinPrice: o.priceCoins);
  Future<void> completed(StoreOffer o) => MonetizationAnalytics.instance
      .storeOfferCompleted(offerId: o.offerId, coinPrice: o.priceCoins);
}
