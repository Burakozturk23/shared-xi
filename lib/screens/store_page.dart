import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import '../app/route_appearance.dart';
import '../app/app_feedback.dart';
import '../models/store_models.dart';
import '../models/avatar_browser.dart';
import '../models/avatar_store_catalog.dart';
import '../models/cosmetics_models.dart';
import '../widgets/avatar_filter_bar.dart';
import '../models/user_avatar_catalog.dart';
import '../models/economy_models.dart';
import '../models/store_collection.dart';
import '../services/auth_service.dart';
import '../services/game_error.dart';
import '../services/meta_boost_service.dart';
import '../services/store_gateway.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/free_rewards_hub_dialog.dart';
import '../widgets/hub_ui.dart';
import '../widgets/matchday_rarity.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/social_ui.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/store_dolabim_view.dart';
import '../widgets/store_showcase_sheets.dart';
import '../widgets/user_avatar_badge.dart';
import '../widgets/profile_kit.dart';
import 'premium_page.dart';
import '../models/hint_menu.dart';
import 'coin_packs_page.dart';
import 'meta_boosts_page.dart';
import 'season_pass_page.dart';

class StorePage extends StatefulWidget {
  const StorePage({
    super.key,
    this.gateway = const StoreGateway(),
    this.initialTab = 'featured',
    this.initialMode,
    this.initialAvatarId,
    this.embedded = false,
    this.active = true,
    this.onWalletChanged,
    this.onOpenFreeRewards,
    this.onOpenSeasonPass,
  });
  final String initialTab;
  final String? initialMode;
  final String? initialAvatarId;
  final StoreGateway gateway;
  final bool embedded;
  final bool active;
  final VoidCallback? onWalletChanged;
  final VoidCallback? onOpenFreeRewards;
  final VoidCallback? onOpenSeasonPass;
  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  StoreCatalogSnapshot? _data;
  bool _loading = false, _busy = false, _error = false, _ownedOnly = false;
  bool _silentRefreshing = false;
  int _mutationVersion = 0;
  int _loadedAtMs = 0;
  Timer? _countdownTimer;
  late String _mode; // 'vitrin' | 'dolabim'
  late String _vitrinTab; // 'featured' | 'sets' | 'crates' | 'singles'
  late String _tab; // singles sub-tab: 'boost' | 'avatar' | 'kit'
  late final String _dolabimInitialCategory;
  String _setCategory = 'all';
  String _kitCategory = 'all';
  String _boostCategory = 'all';
  String? _guideGroup, _guideMode;
  AvatarBrowserFilter _avatarFilter = const AvatarBrowserFilter();
  final _scroll = ScrollController();
  bool _confirming = false;
  @override
  void dispose() {
    _countdownTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final wantsDolabim =
        widget.initialMode == 'dolabim' || widget.initialTab == 'dolabim';
    final wantsSingles =
        widget.initialAvatarId != null ||
        widget.initialTab == 'boost' ||
        widget.initialTab == 'avatar' ||
        widget.initialTab == 'kit';
    _mode = wantsDolabim ? 'dolabim' : 'vitrin';
    _vitrinTab = wantsDolabim
        ? 'featured'
        : wantsSingles
        ? 'singles'
        : (widget.initialTab == 'sets' || widget.initialTab == 'crates')
        ? widget.initialTab
        : 'featured';
    _tab = widget.initialAvatarId != null
        ? 'avatar'
        : (widget.initialTab == 'boost' ||
                  widget.initialTab == 'avatar' ||
                  widget.initialTab == 'kit'
              ? widget.initialTab
              : 'boost');
    _dolabimInitialCategory =
        widget.initialAvatarId != null || widget.initialTab == 'avatar'
        ? 'avatar'
        : widget.initialTab == 'kit'
        ? 'kit'
        : const {'vs_card', 'stage', 'victory', 'emote'}
              .contains(widget.initialTab)
        ? widget.initialTab
        : 'frame';
    final avatar = UserAvatarCatalog.byId(widget.initialAvatarId ?? '');
    if (avatar != null) _avatarFilter = AvatarBrowserFilter(query: avatar.title);
    unawaited(widget.gateway.view());
    _load();
  }

  @override
  void didUpdateWidget(covariant StorePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) {
      unawaited(_refreshSilently());
    }
    _syncCountdownTimer();
  }

  void _syncCountdownTimer() {
    final showcase = _data == null ? null : _showcase;
    final hasTimer =
        showcase != null &&
        widget.active &&
        _mode == 'vitrin' &&
        _vitrinTab == 'featured' &&
        (showcase.dailyResetsAtMs > 0 ||
            (showcase.featuredBundle?.resetsAtMs ?? 0) > 0);
    if (hasTimer && _countdownTimer == null) {
      _countdownTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!hasTimer && _countdownTimer != null) {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  int _effectiveServerNowMs(StoreShowcaseSnapshot showcase) {
    if (showcase.serverNowMs <= 0) return 0;
    final elapsed = _loadedAtMs > 0
        ? (DateTime.now().millisecondsSinceEpoch - _loadedAtMs)
              .clamp(0, 86400000 * 7)
        : 0;
    return showcase.serverNowMs + elapsed;
  }

  Future<void> _refreshSilently() async {
    if (!widget.gateway.connected || _loading || _busy || _silentRefreshing) {
      return;
    }
    final version = _mutationVersion;
    _silentRefreshing = true;
    try {
      final data = await widget.gateway.load();
      if (!mounted || version != _mutationVersion) return;
      setState(() {
        _data = data;
        _loadedAtMs = DateTime.now().millisecondsSinceEpoch;
        _error = false;
      });
      _syncCountdownTimer();
    } catch (_) {
      // Keep the existing store state on silent background refresh failures.
    } finally {
      _silentRefreshing = false;
    }
  }

  StoreShowcaseSnapshot get _showcase => _data!.showcase.isEmpty
      ? StoreShowcaseSnapshot.previewCatalog(_data!.inventory)
      : _data!.showcase;

  StoreShowcaseSnapshot _syncShowcaseWithInventory(
    StoreShowcaseSnapshot base,
    Map<String, EconomyInventoryItem> inventory, {
    Map<String, EconomyInventoryItem>? previousInventory,
    String? openedCrateId,
    String? openedRewardRarity,
  }) {
    if (!base.serverBacked) {
      return StoreShowcaseSnapshot.previewCatalog(inventory);
    }
    bool owns(String id) =>
        id == starterFrameId ||
        id == starterVsCardId ||
        id == starterStageId ||
        id == starterVictoryId ||
        isStarterEmoteId(id) ||
        (inventory[id]?.quantity ?? 0) > 0;
    final bundles = <StoreBundleOffer>[];
    for (final b in base.bundles) {
      var remRaw = 0;
      final ownedIds = <String>[];
      final items = <StoreBundleItemRef>[];
      for (final item in b.items) {
        final owned = item.owned || owns(item.itemId);
        if (owned) {
          ownedIds.add(item.itemId);
        } else {
          remRaw += item.priceCoins;
        }
        items.add(
          StoreBundleItemRef(
            itemType: item.itemType,
            itemId: item.itemId,
            title: item.title,
            rarity: item.rarity,
            priceCoins: item.priceCoins,
            owned: owned,
          ),
        );
      }
      final finalCoins = ((remRaw * (100 - b.discountPct)) / 100).round();
      bundles.add(
        StoreBundleOffer(
          bundleId: b.bundleId,
          title: b.title,
          subtitle: b.subtitle,
          category: b.category,
          categoryLabel: b.categoryLabel,
          rarity: b.rarity,
          discountPct: b.discountPct,
          items: items,
          ownedItemIds: ownedIds,
          totalPriceCoins: b.totalPriceCoins,
          remainingPriceCoins: remRaw,
          finalPriceCoins: finalCoins,
          allOwned: ownedIds.length == items.length,
        ),
      );
    }

    String? rarityForItem(String id) {
      for (final f in base.frames) {
        if (f.itemId == id && !f.starter && !f.isSeasonPass) return f.rarity;
      }
      for (final c in base.vsCards) {
        if (c.itemId == id && !c.starter && !c.isSeasonPass) return c.rarity;
      }
      for (final s in base.stages) {
        if (s.itemId == id && !s.starter && !s.isSeasonPass) return s.rarity;
      }
      for (final v in base.victories) {
        if (v.itemId == id && !v.starter && !v.isSeasonPass) return v.rarity;
      }
      for (final e in base.emotes) {
        if (e.itemId == id && !e.starter && !e.isSeasonPass) return e.rarity;
      }
      final fallbackFrame = cosmeticFrameById(id);
      if (fallbackFrame != null &&
          !fallbackFrame.starter &&
          !fallbackFrame.isSeasonPass) {
        return fallbackFrame.rarity;
      }
      final fallbackVs = cosmeticVsCardById(id);
      if (fallbackVs != null &&
          !fallbackVs.starter &&
          !fallbackVs.isSeasonPass) {
        return fallbackVs.rarity;
      }
      final fallbackStage = cosmeticStageById(id);
      if (fallbackStage != null &&
          !fallbackStage.starter &&
          !fallbackStage.isSeasonPass) {
        return fallbackStage.rarity;
      }
      final fallbackVictory = cosmeticVictoryById(id);
      if (fallbackVictory != null &&
          !fallbackVictory.starter &&
          !fallbackVictory.isSeasonPass) {
        return fallbackVictory.rarity;
      }
      final fallbackEmote = cosmeticEmoteById(id);
      if (fallbackEmote != null &&
          !fallbackEmote.starter &&
          !fallbackEmote.isSeasonPass) {
        return fallbackEmote.rarity;
      }
      return null;
    }

    final newlyOwnedRarities = <String>[];
    if (previousInventory != null) {
      for (final entry in inventory.entries) {
        if (entry.value.quantity <= 0) continue;
        if ((previousInventory[entry.key]?.quantity ?? 0) > 0) continue;
        if (entry.value.itemType == 'boost') continue;
        final rarity = rarityForItem(entry.key);
        if (rarity != null) newlyOwnedRarities.add(rarity);
      }
    }

    final crates = <StoreCrateOffer>[];
    for (final crate in base.crates) {
      if (crate.isTactics) {
        crates.add(crate);
        continue;
      }
      final decrements = <String, int>{};
      if (openedCrateId == crate.crateId &&
          openedRewardRarity != null &&
          openedRewardRarity.isNotEmpty) {
        decrements[openedRewardRarity] = 1;
      } else if (openedCrateId == null && newlyOwnedRarities.isNotEmpty) {
        for (final r in newlyOwnedRarities) {
          decrements[r] = (decrements[r] ?? 0) + 1;
        }
      }
      if (decrements.isEmpty) {
        crates.add(crate);
        continue;
      }
      var removedTotal = 0;
      final keptTiers = <StoreCrateTierOdds>[];
      for (final tier in crate.tiers) {
        final dec = decrements[tier.rarity] ?? 0;
        final nextCount = (tier.count - dec).clamp(0, tier.count);
        removedTotal += tier.count - nextCount;
        if (nextCount > 0) {
          keptTiers.add(
            StoreCrateTierOdds(
              rarity: tier.rarity,
              count: nextCount,
              chance: tier.chance,
            ),
          );
        }
      }
      if (removedTotal == 0) {
        crates.add(crate);
        continue;
      }
      final chanceSum = keptTiers.fold<double>(0, (s, t) => s + t.chance);
      final normalizedTiers = [
        for (final tier in keptTiers)
          StoreCrateTierOdds(
            rarity: tier.rarity,
            count: tier.count,
            chance: chanceSum > 0
                ? ((tier.chance / chanceSum) * 10000).round() / 10000
                : 0.0,
          ),
      ];
      final nextUnowned = keptTiers.isNotEmpty
          ? keptTiers.fold<int>(0, (s, t) => s + t.count)
          : (crate.unownedCount - removedTotal).clamp(0, crate.unownedCount);
      crates.add(
        StoreCrateOffer(
          crateId: crate.crateId,
          title: crate.title,
          subtitle: crate.subtitle,
          rarity: crate.rarity,
          priceCoins: crate.priceCoins,
          unownedCount: nextUnowned,
          kind: crate.kind,
          tiers: normalizedTiers,
        ),
      );
    }

    return StoreShowcaseSnapshot(
      version: base.version,
      serverBacked: base.serverBacked,
      serverNowMs: base.serverNowMs,
      frames: base.frames,
      vsCards: base.vsCards,
      stages: base.stages,
      victories: base.victories,
      emotes: base.emotes,
      featuredBundle: base.featuredBundle,
      dailyDeals: base.dailyDeals,
      dailyResetsAtMs: base.dailyResetsAtMs,
      bundles: bundles,
      crates: crates,
    );
  }

  Future<void> _load() async {
    if (!widget.gateway.connected || _loading || _busy) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final data = await widget.gateway.load();
      if (mounted) {
        setState(() {
          _data = data;
          _loadedAtMs = DateTime.now().millisecondsSinceEpoch;
        });
        _syncCountdownTimer();
      }
      // Leftover letter stock was turned into typed supports on this open.
      if (mounted && data.legacyConverted.isNotEmpty && data.hintsVersion == 2) {
        _notice('Desteklerin yeni ipuçlarına çevrildi: ${[
          for (final e in data.legacyConverted.entries) '${e.value} ${hintTypeTitles[e.key.replaceFirst('hint_', '')] ?? e.key}',
        ].join(', ')}.');
      } else if (mounted && data.legacyConverted.isNotEmpty) {
        final parts = [
          for (final e in data.legacyConverted.entries)
            '${e.value} ${e.key == 'boost_strong' ? 'Güçlü bilgi' : 'Temel bilgi'}',
        ];
        _notice('Eski harf desteklerin yeni desteklere çevrildi: ${parts.join(', ')}.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Widget page) async {
    await Navigator.of(context).push(LinkballRoute(builder: (_) => page));
    if (mounted) {
      await _load();
      widget.onWalletChanged?.call();
    }
  }

  Future<void> _buy(StoreOffer offer) async {
    if (offer.isPreview || _busy || _loading || _data == null || _data!.wallet.coins < offer.priceCoins) return;
    setState(() {
      _busy = true;
      _confirming = true;
    });
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(offer.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                offer.itemType == 'boost'
                    ? '${offer.units} kullanımlık destek çantana eklenecek.'
                    : 'Bu öğe kalıcı olarak koleksiyonuna eklenecek.',
              ),
              const SizedBox(height: 12),
              Text(
                '${offer.priceCoins} Link Coin',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                'İşlem sonrası bakiye: ${_data!.wallet.coins - offer.priceCoins}',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Satın al'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (confirmed != true) {
      setState(() => _busy = false);
      return;
    }
    unawaited(widget.gateway.started(offer));
    try {
      final r = await widget.gateway.purchase(offer);
      if (!mounted) return;
      final old = _data!;
      _mutationVersion++;
      final nextInv = {...old.inventory, offer.itemId: r.item};
      setState(
        () => _data = old.copyWith(
          wallet: EconomyWallet(
            coins: r.coins,
            lifetimeEarned: old.wallet.lifetimeEarned,
            lifetimeSpent:
                old.wallet.lifetimeSpent + (r.purchased ? r.priceCoins : 0),
          ),
          inventory: nextInv,
          showcase: _syncShowcaseWithInventory(
            old.showcase,
            nextInv,
            previousInventory: old.inventory,
          ),
        ),
      );
      if (r.purchased) {
        unawaited(widget.gateway.completed(offer));
        AppFeedback.answer(correct: true);
      }
      widget.onWalletChanged?.call();
      _notice(
        r.alreadyOwned
            ? 'Bu öğe zaten koleksiyonunda.'
            : 'İşlem onaylandı. ${offer.title} çantanda.',
      );
    } catch (e) {
      final text = e.toString().toLowerCase();
      // The server already explains these in Turkish ("…; Coin harcanmadı.").
      final told = e is FirebaseFunctionsException && (e.message ?? '').contains('Coin harcanmadı')
          ? e.message!
          : null;
      _notice(
        told ?? (text.contains('fiyat')
            ? 'Fiyat değişti. Mağazayı yenileyip yeni fiyatı onayla.'
            : text.contains('insufficient')
            ? 'Yeterli Link Coin yok. Bakiyeni yenile.'
            : text.contains('stock')
            ? 'Bu destekten en fazla 99 adet biriktirebilirsin.'
            : 'İşlem doğrulanamadı. Tekrar denediğinde aynı işlem kontrol edilir.'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buyCosmetic(String itemId, int priceCoins) async {
    if (_busy || _loading || _data == null) return;
    setState(() => _busy = true);
    try {
      final r = await widget.gateway.purchaseCosmetic(
        itemId: itemId,
        expectedPriceCoins: priceCoins,
      );
      if (!mounted) return;
      final old = _data!;
      _mutationVersion++;
      final nextInv = {...old.inventory, itemId: r.item};
      setState(() {
        _data = old.copyWith(
          wallet: EconomyWallet(
            coins: r.coins,
            lifetimeEarned: old.wallet.lifetimeEarned,
            lifetimeSpent:
                old.wallet.lifetimeSpent + (r.purchased ? r.priceCoins : 0),
          ),
          inventory: nextInv,
          showcase: _syncShowcaseWithInventory(
            old.showcase,
            nextInv,
            previousInventory: old.inventory,
          ),
        );
      });
      if (r.purchased) AppFeedback.answer(correct: true);
      widget.onWalletChanged?.call();
      _notice(
        r.alreadyOwned
            ? 'Bu kozmetik zaten dolabında.'
            : 'Dolabına eklendi! Hemen kuşanabilirsin.',
      );
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buyBundle(StoreBundleOffer bundle) async {
    if (_busy || _loading || _data == null || bundle.allOwned) return;
    setState(() => _busy = true);
    try {
      final r = await widget.gateway.purchaseBundle(
        bundleId: bundle.bundleId,
        expectedPriceCoins: bundle.finalPriceCoins,
      );
      if (!mounted) return;
      final old = _data!;
      _mutationVersion++;
      final nextInv = r.inventory.isNotEmpty
          ? r.inventory
          : {
              ...old.inventory,
              for (final item in bundle.items)
                item.itemId: EconomyInventoryItem(
                  itemId: item.itemId,
                  itemType: item.itemType,
                  sourceType: 'bundle',
                  sourceId: bundle.bundleId,
                  quantity: 1,
                ),
            };
      setState(() {
        _data = old.copyWith(
          wallet: EconomyWallet(
            coins: r.coins,
            lifetimeEarned: old.wallet.lifetimeEarned,
            lifetimeSpent:
                old.wallet.lifetimeSpent + (r.purchased ? r.priceCoins : 0),
          ),
          inventory: nextInv,
          showcase: _syncShowcaseWithInventory(
            old.showcase,
            nextInv,
            previousInventory: old.inventory,
          ),
        );
      });
      if (r.purchased) AppFeedback.answer(correct: true);
      widget.onWalletChanged?.call();
      _notice('${bundle.title} seti dolabına eklendi!');
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  StoreCatalogSnapshot _applyEquippedId(StoreCatalogSnapshot old, String id) =>
      old.copyWith(
        selectedAvatarId: (!id.startsWith('kit_') &&
                !id.startsWith('frame_') &&
                !id.startsWith('vs_') &&
                !id.startsWith('stage_') &&
                !id.startsWith('victory_') &&
                !id.startsWith('emote_'))
            ? id
            : old.selectedAvatarId,
        selectedKitId: id == 'kit_none'
            ? ''
            : id.startsWith('kit_')
            ? id
            : old.selectedKitId,
        selectedFrameId: id == 'frame_none'
            ? ''
            : id.startsWith('frame_')
            ? id
            : old.selectedFrameId,
        selectedVsCardId: id == 'vs_none'
            ? ''
            : id.startsWith('vs_')
            ? id
            : old.selectedVsCardId,
        selectedStageId: id == 'stage_none'
            ? ''
            : id.startsWith('stage_')
            ? id
            : old.selectedStageId,
        selectedVictoryId: id == 'victory_none'
            ? ''
            : id.startsWith('victory_')
            ? id
            : old.selectedVictoryId,
        selectedEmotes: id.startsWith('emote_')
            ? (() {
                final next = List<String>.from(old.selectedEmotes);
                if (!next.contains(id)) {
                  if (next.length < maxEmoteLoadout) {
                    next.add(id);
                  } else {
                    next[maxEmoteLoadout - 1] = id;
                  }
                }
                return next;
              })()
            : old.selectedEmotes,
      );

  Future<void> _equipSet(StoreBundleOffer bundle) async {
    if (_busy || _loading || _data == null || bundle.items.isEmpty) return;
    setState(() => _busy = true);
    try {
      final itemIds = [for (final item in bundle.items) item.itemId];
      await widget.gateway.equipMany(itemIds);
      if (!mounted) return;
      _mutationVersion++;
      var next = _data!;
      for (final id in itemIds) {
        next = _applyEquippedId(next, id);
      }
      setState(() => _data = next);
      _notice('${bundle.title} seti kuşanıldı.');
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openCrate(StoreCrateOffer crate) async {
    if (_busy || _loading || _data == null) return;
    setState(() => _busy = true);
    var completedOpen = false;
    late StoreCrateOpenResult openedResult;
    try {
      openedResult = await widget.gateway.openCrate(
        crateId: crate.crateId,
        expectedPriceCoins: crate.priceCoins,
      );
      if (!mounted) return;
      _mutationVersion++;
      final old = _data!;
      final nextInv = Map<String, EconomyInventoryItem>.from(old.inventory);
      if (openedResult.isTacticsCrate) {
        final supId = openedResult.supportRewardItemId;
        if (supId != null &&
            supId.isNotEmpty &&
            openedResult.supportOverflowCoins == 0) {
          final prev = nextInv[supId];
          nextInv[supId] = EconomyInventoryItem(
            itemId: supId,
            itemType: 'boost',
            sourceType: 'store_crate_tactics',
            sourceId: crate.crateId,
            quantity: (prev?.quantity ?? 0) + 1,
          );
        }
        unawaited(MetaBoostService.instance.refresh());
      } else {
        nextInv[openedResult.rewardItemId] = openedResult.item;
      }
      setState(() {
        _data = old.copyWith(
          wallet: EconomyWallet(
            coins: openedResult.coins,
            lifetimeEarned: old.wallet.lifetimeEarned,
            lifetimeSpent:
                old.wallet.lifetimeSpent +
                (openedResult.opened ? openedResult.priceCoins : 0),
          ),
          inventory: nextInv,
          showcase: _syncShowcaseWithInventory(
            old.showcase,
            nextInv,
            previousInventory: old.inventory,
            openedCrateId: crate.crateId,
            openedRewardRarity: openedResult.rewardRarity,
          ),
        );
      });
      widget.onWalletChanged?.call();
      completedOpen = true;
      AppFeedback.answer(correct: true);
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (completedOpen && mounted) {
      await showStoreCrateRevealDialog(
        context,
        result: openedResult,
        avatarForFrame: _data!.selectedAvatarId,
        onEquip: _equip,
      );
      if (mounted && _data!.showcase.serverBacked) {
        unawaited(_refreshSilently());
      }
    }
  }

  Future<void> _equip(String id) async {
    if (_busy || _loading) return;
    setState(() => _busy = true);
    try {
      await widget.gateway.equip(id);
      if (!mounted) return;
      _mutationVersion++;
      setState(() => _data = _applyEquippedId(_data!, id));
      _notice('Maç kimliğin güncellendi.');
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveEmoteLoadout(List<String> nextLoadout) async {
    if (_busy || _loading || _data == null || nextLoadout.isEmpty) return;
    setState(() => _busy = true);
    try {
      final saved = await widget.gateway.saveEmoteLoadout(nextLoadout);
      if (!mounted) return;
      setState(() => _data = _data!.copyWith(selectedEmotes: saved));
      _notice('Tepki desten güncellendi.');
    } catch (e) {
      _notice(gameErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _stock(String itemId) => _data?.inventory[itemId]?.quantity ?? 0;

  /// Leftover retired letter supports, converted one to one into the typed
  /// support of the same price: Son harf → Temel bilgi, Harf karışımı → Güçlü bilgi.
  int get _legacyValue => _stock('boost_last_letter') + _stock('boost_anagram');

  Future<void> _convertLegacy() async {
    if (_busy || _loading || _data == null || _legacyValue == 0) return;
    setState(() => _busy = true);
    try {
      final counts = await widget.gateway.convertLegacy();
      if (!mounted) return;
      final old = _data!;
      final basic = _stock('boost_basic'), strong = _stock('boost_strong');
      final inventory = {...old.inventory};
      for (final e in counts.entries) {
        final had = inventory[e.key];
        if (e.value <= 0) {
          inventory.remove(e.key);
        } else {
          inventory[e.key] = EconomyInventoryItem(
            itemId: e.key, itemType: 'boost', sourceType: had?.sourceType ?? 'purchase',
            sourceId: had?.sourceId ?? 'legacy_convert', quantity: e.value);
        }
      }
      setState(() => _data = old.copyWith(inventory: inventory));
      _mutationVersion++;
      widget.onWalletChanged?.call();
      final gained = [
        if ((counts['boost_basic'] ?? basic) - basic case final n when n > 0) '$n Temel bilgi',
        if ((counts['boost_strong'] ?? strong) - strong case final n when n > 0) '$n Güçlü bilgi',
      ];
      AppFeedback.answer(correct: true);
      _notice(gained.isNotEmpty
          ? '${gained.join(' ve ')} çantana eklendi.'
          : 'Stoğun dolu (en fazla 99). Eski destekler çantanda kaldı.');
    } catch (_) {
      _notice('Çevirme doğrulanamadı. Tekrar dene; aynı stok iki kez çevrilmez.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notice(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = SafeArea(
      top: !widget.embedded,
      bottom: !widget.embedded,
      child: !widget.gateway.connected
          ? SocialAccountGate(
              title: 'Koleksiyonun hep seninle.',
              message:
                  'Desteklerini, avatarlarını ve profil formalarını Google hesabına bağlı Linkball profilinde sakla.',
              onReturn: () {
                setState(() {});
                _load();
              },
            )
          : _data == null
          ? _error
                ? SocialNotice(
                    title: 'Mağaza yüklenemedi',
                    message: 'Bağlantını kontrol edip tekrar dene.',
                    onAction: _load,
                  )
                : const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _content()),
    );
    if (widget.embedded) return body;
    return PopScope(
      canPop: !_busy,
      child: StadiumBackdrop(
        imageOpacity: 0.35,
        showPitchLines: false,
        variant: StadiumBackdropVariant.hub,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(_mode == 'dolabim' ? 'Dolabım' : 'Mağaza'),
            actions: [
              if (_mode == 'vitrin' && _vitrinTab == 'singles' && _tab == 'avatar')
                IconButton(
                  tooltip: 'Filtrelere dön',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () {
                    if (_scroll.hasClients) {
                      _scroll.animateTo(
                        0,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                      );
                    }
                  },
                ),
              IconButton(
                tooltip: 'Yenile',
                onPressed: _loading || _busy ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: body,
        ),
      ),
    );
  }

  String _countdownText(int resetsAtMs, int serverNowMs, String fallback) {
    if (resetsAtMs <= 0 || serverNowMs <= 0 || resetsAtMs <= serverNowMs) {
      return fallback;
    }
    final diff = Duration(milliseconds: resetsAtMs - serverNowMs);
    if (diff.inDays >= 1) {
      return '${diff.inDays}g ${diff.inHours.remainder(24)}s kaldı';
    }
    final hours = diff.inHours;
    final mins = diff.inMinutes.remainder(60);
    return hours > 0 ? '${hours}sa ${mins}dk' : '${mins}dk kaldı';
  }

  Widget _content() {
    final d = _data!;
    final showcase = _showcase;
    final p = PitchColors.of(context);
    final rawDisplayName = AuthService.currentUser?.displayName?.trim() ?? '';
    final playerDisplayName =
        rawDisplayName.isNotEmpty ? rawDisplayName : 'Linkball Oyuncusu';

    return CustomScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          sliver: SliverList.list(
            children: [
              if (_loading || (_busy && !_confirming))
                const LinearProgressIndicator(),
              MatchdayVipPanel(
                accentColor: p.gold,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          kArenaJeHudCoinAsset,
                          width: 24,
                          height: 24,
                          cacheWidth: 64,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) =>
                              Icon(Icons.toll_rounded, size: 20, color: p.gold),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${d.wallet.coins} Link Coin',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('store-open-meta-boosts-btn'),
                          onPressed: _busy
                              ? null
                              : () => _open(
                                  MetaBoostsPage(
                                    onOpenCrates: () {
                                      if (!mounted) return;
                                      setState(() {
                                        _mode = 'vitrin';
                                        _vitrinTab = 'crates';
                                      });
                                    },
                                    onOpenFreeRewards:
                                        widget.onOpenFreeRewards ??
                                        () => unawaited(
                                          showFreeRewardsHubDialog(
                                            context,
                                            onChanged: () {
                                              unawaited(_load());
                                              widget.onWalletChanged?.call();
                                            },
                                          ),
                                        ),
                                  ),
                                ),
                          icon: const Icon(Icons.bolt_rounded, size: 18),
                          label: const Text('Takviyeler'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _open(const CoinPacksPage()),
                          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                          label: const Text('Coin al'),
                        ),
                        if (widget.embedded)
                          IconButton(
                            tooltip: 'Yenile',
                            onPressed: _loading || _busy ? null : _load,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_error)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SocialNotice(
                    title: 'Yenilenemedi',
                    message:
                        'Son alınan fiyatları görüyorsun. Satın alırken güncel fiyat kontrol edilir.',
                    onAction: _load,
                  ),
                ),
              const SizedBox(height: 12),
              _buildModeSwitcher(p),
              const SizedBox(height: 12),
              if (_mode == 'vitrin') ...[
                _buildVitrinTabs(),
                if (_vitrinTab == 'featured' ||
                    (_vitrinTab == 'singles' && _tab != 'boost')) ...[
                  const SizedBox(height: 12),
                  FreeRewardsEntryBanner(
                    key: const ValueKey('store-free-rewards-banner'),
                    subtitle: 'Hediye kutusu, Maç Kumbarası ve Günlük Çark',
                    onTap:
                        widget.onOpenFreeRewards ??
                        () => unawaited(
                          showFreeRewardsHubDialog(
                            context,
                            onChanged: () {
                              unawaited(_load());
                              widget.onWalletChanged?.call();
                            },
                          ),
                        ),
                  ),
                ],
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
        if (_mode == 'dolabim')
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverToBoxAdapter(
              child: StoreDolabimView(
                data: d,
                showcase: showcase,
                displayName: playerDisplayName,
                identitySubtitle: 'Linkball Profili · ${d.wallet.coins} Coin',
                busy: _busy,
                initialCategory: _dolabimInitialCategory,
                onEquip: _equip,
                onSaveEmoteLoadout: _saveEmoteLoadout,
                onBuyCosmetic: _buyCosmetic,
                onBuyOffer: _buy,
                onOpenSeasonPass: _openSeasonPass,
                onOpenBundle: (bundleId) {
                  final bundle = showcase.bundles
                      .where((b) => b.bundleId == bundleId)
                      .firstOrNull;
                  if (bundle != null) {
                    unawaited(_openBundleSheet(bundle, showcase, playerDisplayName));
                  }
                },
              ),
            ),
          )
        else if (_vitrinTab == 'featured')
          ..._buildFeaturedSlivers(d, showcase, playerDisplayName)
        else if (_vitrinTab == 'sets')
          ..._buildSetsSlivers(d, showcase, playerDisplayName)
        else if (_vitrinTab == 'crates')
          ..._buildCratesSlivers(d, showcase)
        else
          ..._buildSinglesSlivers(d),
      ],
    );
  }

  Widget _buildModeSwitcher(PitchColors p) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget btn(String id, String label, ValueKey<String> key) {
      final active = _mode == id;
      final face = Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(12),
          onTap: _busy
              ? null
              : () {
                  setState(() => _mode = id);
                  _syncCountdownTimer();
                },
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: active
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [PitchColors.lime, PitchColors.limeDeep],
                    )
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: active ? PitchColors.onAction : p.muted,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      );
      return Expanded(
        child: active
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF4C8E00),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: PitchColors.lime.withValues(
                        alpha: dark ? 0.28 : 0.16,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2.5),
                  child: face,
                ),
              )
            : face,
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0E1920).withValues(alpha: 0.88)
            : p.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          btn('vitrin', 'Vitrin', const ValueKey('store-mode-vitrin')),
          btn('dolabim', 'Dolabım', const ValueKey('store-mode-dolabim')),
        ],
      ),
    );
  }

  Widget _buildVitrinTabs() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    const tabs = [
      ('featured', 'Öne Çıkanlar'),
      ('sets', 'Setler'),
      ('crates', 'Kasalar'),
      ('singles', 'Tekli & Destek'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              key: ValueKey('store-vtab-${tabs[i].$1}'),
              label: Text(tabs[i].$2),
              selected: _vitrinTab == tabs[i].$1,
              shape: const StadiumBorder(),
              backgroundColor: dark
                  ? const Color(0xFF0F1D26).withValues(alpha: 0.86)
                  : p.surface.withValues(alpha: 0.94),
              side: BorderSide(
                color: _vitrinTab == tabs[i].$1
                    ? p.accent.withValues(alpha: dark ? 0.72 : 0.55)
                    : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
              ),
              onSelected: _busy
                  ? null
                  : (_) {
                      setState(() => _vitrinTab = tabs[i].$1);
                      _syncCountdownTimer();
                    },
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openBundleSheet(
    StoreBundleOffer bundle,
    StoreShowcaseSnapshot showcase,
    String displayName,
  ) => showStoreSetDetailSheet(
    context,
    bundle: bundle,
    displayName: displayName,
    subtitle: 'Linkball Profili · ${bundle.categoryLabel}',
    equippedAvatarId: _data!.selectedAvatarId,
    equippedFrameId: _data!.selectedFrameId,
    equippedVsCardId: _data!.selectedVsCardId,
    equippedKitId: _data!.selectedKitId,
    coins: _data!.wallet.coins,
    serverBacked: showcase.serverBacked,
    onBuyBundle: _buyBundle,
    onEquipSet: _equipSet,
  );

  List<Widget> _buildFeaturedSlivers(
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
    String playerDisplayName,
  ) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final weeklyId = showcase.featuredBundle?.bundleId;
    final weekly = showcase.bundles
            .where((b) => b.bundleId == weeklyId)
            .firstOrNull ??
        showcase.bundles.firstOrNull;
    final deals = showcase.dailyDeals;

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        sliver: SliverList.list(
          children: [
            if (weekly != null) ...[
              _BundleShowcaseCard(
                key: const ValueKey('store-weekly-bundle-card'),
                bundle: weekly,
                headerLabel: 'HAFTANIN MAÇ GÜNÜ SETİ',
                timerText: _countdownText(
                  showcase.featuredBundle?.resetsAtMs ?? 0,
                  _effectiveServerNowMs(showcase),
                  'Haftalık',
                ),
                avatarForFrame: d.selectedAvatarId,
                onTap: () => unawaited(
                  _openBundleSheet(weekly, showcase, playerDisplayName),
                ),
              ),
              const SizedBox(height: 18),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    'GÜNÜN FIRSATLARI',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.raised,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    _countdownText(
                      showcase.dailyResetsAtMs,
                      _effectiveServerNowMs(showcase),
                      '24s rotasyon',
                    ),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (ctx, c) {
                final scaled = MediaQuery.textScalerOf(ctx).scale(14) >= 19;
                final cols = c.maxWidth < 260 || scaled ? 1 : 2;
                final tileW = (c.maxWidth - (cols - 1) * 10) / cols;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final deal in deals)
                      SizedBox(
                        width: tileW,
                        child: _DailyDealCard(
                          deal: deal,
                          owned: (d.inventory[deal.itemId]?.quantity ?? 0) > 0,
                          avatarForFrame: d.selectedAvatarId,
                          style: MatchdayRarityStyle.fromKey(deal.rarity, p, dark: dark),
                          onTap: () => unawaited(
                            _openDailyDeal(deal, d, showcase, playerDisplayName),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            _buildSeasonPassBridge(context, d, showcase, playerDisplayName),
            LayoutBuilder(
              builder: (ctx, c) {
                final two = c.maxWidth >= 300 && MediaQuery.textScalerOf(ctx).scale(14) < 19;
                final setsBtn = _ShortcutCard(
                  title: 'Tribün Setleri (${showcase.bundles.length})',
                  subtitle: '4 Büyükler ve tema paketleri',
                  accent: p.accent,
                  onTap: () => setState(() => _vitrinTab = 'sets'),
                );
                final cratesBtn = _ShortcutCard(
                  title: 'Kasalar (${showcase.crates.length})',
                  subtitle: 'Şeffaf olasılıklı çekiliş',
                  accent: p.gold,
                  onTap: () => setState(() => _vitrinTab = 'crates'),
                );
                if (!two) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [setsBtn, const SizedBox(height: 10), cratesBtn],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: setsBtn),
                    const SizedBox(width: 10),
                    Expanded(child: cratesBtn),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ];
  }

  void _openSeasonPass() {
    final custom = widget.onOpenSeasonPass;
    if (custom != null) {
      custom();
      return;
    }
    _open(const SeasonPassPage());
  }

  List<_SeasonExclusiveRef> _seasonPassShowcaseItems(
    StoreShowcaseSnapshot showcase,
  ) {
    final frames = showcase.frames.isNotEmpty ? showcase.frames : allCosmeticFrames;
    final cards = showcase.vsCards.isNotEmpty ? showcase.vsCards : allCosmeticVsCards;
    final stages = showcase.stages.isNotEmpty ? showcase.stages : allCosmeticStages;
    final victories =
        showcase.victories.isNotEmpty ? showcase.victories : allCosmeticVictories;
    final emotes = showcase.emotes.isNotEmpty ? showcase.emotes : allCosmeticEmotes;

    final items = <_SeasonExclusiveRef>[
      for (final e in emotes)
        if (e.isSeasonPass)
          _SeasonExclusiveRef(
            itemType: 'emote',
            itemId: e.itemId,
            title: e.title,
            subtitle: e.subtitle,
            rarity: e.rarity,
            priceCoins: e.priceCoins,
            starter: e.starter,
            seasonStep: e.seasonStep,
            seasonLane: e.seasonLane,
          ),
      for (final f in frames)
        if (f.isSeasonPass)
          _SeasonExclusiveRef(
            itemType: 'frame',
            itemId: f.itemId,
            title: f.title,
            subtitle: f.subtitle,
            rarity: f.rarity,
            priceCoins: f.priceCoins,
            starter: f.starter,
            seasonStep: f.seasonStep,
            seasonLane: f.seasonLane,
          ),
      for (final c in cards)
        if (c.isSeasonPass)
          _SeasonExclusiveRef(
            itemType: 'vs_card',
            itemId: c.itemId,
            title: c.title,
            subtitle: c.subtitle,
            rarity: c.rarity,
            priceCoins: c.priceCoins,
            starter: c.starter,
            seasonStep: c.seasonStep,
            seasonLane: c.seasonLane,
          ),
      for (final s in stages)
        if (s.isSeasonPass)
          _SeasonExclusiveRef(
            itemType: 'stage',
            itemId: s.itemId,
            title: s.title,
            subtitle: s.subtitle,
            rarity: s.rarity,
            priceCoins: s.priceCoins,
            starter: s.starter,
            seasonStep: s.seasonStep,
            seasonLane: s.seasonLane,
          ),
      for (final v in victories)
        if (v.isSeasonPass)
          _SeasonExclusiveRef(
            itemType: 'victory',
            itemId: v.itemId,
            title: v.title,
            subtitle: v.subtitle,
            rarity: v.rarity,
            priceCoins: v.priceCoins,
            starter: v.starter,
            seasonStep: v.seasonStep,
            seasonLane: v.seasonLane,
          ),
    ];
    items.sort((a, b) => (a.seasonStep ?? 999).compareTo(b.seasonStep ?? 999));
    return items;
  }

  bool _isCosmeticEquipped(
    StoreCatalogSnapshot d,
    String itemType,
    String itemId,
  ) => switch (itemType) {
    'frame' => d.selectedFrameId == itemId,
    'vs_card' => d.selectedVsCardId == itemId,
    'stage' => d.selectedStageId == itemId,
    'victory' => d.selectedVictoryId == itemId,
    'emote' => d.selectedEmotes.contains(itemId),
    'kit' => d.selectedKitId == itemId,
    _ => d.selectedAvatarId == itemId,
  };

  Widget _buildSeasonPassBridge(
    BuildContext context,
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
    String playerDisplayName,
  ) {
    final items = _seasonPassShowcaseItems(showcase);
    if (items.isEmpty) return const SizedBox.shrink();
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cardWidth = MediaQuery.textScalerOf(context).scale(14) >= 19
        ? 184.0
        : 156.0;
    return Column(
      key: const ValueKey('store-season-exclusives-strip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'BU SEZONUN ÖZEL ÖDÜLLERİ',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('store-season-strip-cta'),
              onPressed: _busy ? null : _openSeasonPass,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: p.gold,
              ),
              icon: const Icon(Icons.confirmation_num_outlined, size: 16),
              label: const Text('Sezon Rotası'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  SizedBox(
                    width: cardWidth,
                    child: _SeasonExclusiveCard(
                      item: items[i],
                      owned:
                          items[i].starter ||
                          (d.inventory[items[i].itemId]?.quantity ?? 0) > 0,
                      equipped: _isCosmeticEquipped(
                        d,
                        items[i].itemType,
                        items[i].itemId,
                      ),
                      avatarForFrame: d.selectedAvatarId,
                      style: MatchdayRarityStyle.fromKey(
                        items[i].rarity,
                        p,
                        dark: dark,
                      ),
                      onTap: () => unawaited(
                        _openSeasonExclusiveItem(
                          items[i],
                          d,
                          showcase,
                          playerDisplayName,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Future<void> _openSeasonExclusiveItem(
    _SeasonExclusiveRef item,
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
    String displayName,
  ) async {
    final owned =
        item.starter || (d.inventory[item.itemId]?.quantity ?? 0) > 0;
    final equipped = _isCosmeticEquipped(d, item.itemType, item.itemId);
    await showStoreCosmeticItemSheet(
      context,
      itemType: item.itemType,
      itemId: item.itemId,
      title: item.title,
      subtitle: item.subtitle,
      rarity: item.rarity,
      priceCoins: item.priceCoins,
      owned: owned,
      equipped: equipped,
      serverBacked: showcase.serverBacked,
      unlockSource: 'season_pass',
      seasonStep: item.seasonStep,
      seasonLane: item.seasonLane,
      onOpenSeasonPass: _openSeasonPass,
      displayName: displayName,
      identitySubtitle: 'Linkball Profili · ${d.wallet.coins} Coin',
      equippedAvatarId: d.selectedAvatarId,
      equippedFrameId: d.selectedFrameId,
      equippedVsCardId: d.selectedVsCardId,
      equippedKitId: d.selectedKitId,
      coins: d.wallet.coins,
      onBuy: () async {},
      onEquip: () async {
        if (item.itemType == 'emote') {
          if (equipped) {
            if (d.selectedEmotes.length > 1) {
              await _saveEmoteLoadout([
                for (final id in d.selectedEmotes)
                  if (id != item.itemId) id,
              ]);
            } else {
              _notice('En az 1 tepki destede kalmalı.');
            }
          } else if (d.selectedEmotes.length < maxEmoteLoadout) {
            await _saveEmoteLoadout([...d.selectedEmotes, item.itemId]);
          } else {
            await _equip(item.itemId);
          }
        } else {
          await _equip(item.itemId);
        }
      },
    );
  }

  Future<void> _openDailyDeal(
    StoreDailyDeal deal,
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
    String displayName,
  ) async {
    final owned =
        (deal.itemType == 'emote' && isStarterEmoteId(deal.itemId)) ||
        (d.inventory[deal.itemId]?.quantity ?? 0) > 0;
    final equipped = switch (deal.itemType) {
      'frame' => d.selectedFrameId == deal.itemId,
      'vs_card' => d.selectedVsCardId == deal.itemId,
      'stage' => d.selectedStageId == deal.itemId,
      'victory' => d.selectedVictoryId == deal.itemId,
      'emote' => d.selectedEmotes.contains(deal.itemId),
      'kit' => d.selectedKitId == deal.itemId,
      _ => d.selectedAvatarId == deal.itemId,
    };
    final legacyOffer = (deal.discountPct == 0 &&
            (deal.itemType == 'avatar' || deal.itemType == 'kit'))
        ? d.offers.where((o) => o.itemId == deal.itemId).firstOrNull
        : null;
    await showStoreCosmeticItemSheet(
      context,
      itemType: deal.itemType,
      itemId: deal.itemId,
      title: deal.title,
      subtitle: deal.subtitle,
      rarity: deal.rarity,
      priceCoins: deal.priceCoins,
      originalPriceCoins: deal.originalPriceCoins,
      owned: owned,
      equipped: equipped,
      serverBacked: showcase.serverBacked || legacyOffer != null,
      displayName: displayName,
      identitySubtitle: 'Linkball Profili',
      equippedAvatarId: d.selectedAvatarId,
      equippedFrameId: d.selectedFrameId,
      equippedVsCardId: d.selectedVsCardId,
      equippedKitId: d.selectedKitId,
      coins: d.wallet.coins,
      onBuy: () async {
        if (legacyOffer != null) {
          await _buy(legacyOffer);
        } else {
          await _buyCosmetic(deal.itemId, deal.priceCoins);
        }
      },
      onEquip: () async {
        if (deal.itemType == 'emote') {
          if (equipped) {
            if (d.selectedEmotes.length > 1) {
              await _saveEmoteLoadout([
                for (final id in d.selectedEmotes)
                  if (id != deal.itemId) id,
              ]);
            } else {
              _notice('En az 1 tepki destede kalmalı.');
            }
          } else if (d.selectedEmotes.length < maxEmoteLoadout) {
            await _saveEmoteLoadout([...d.selectedEmotes, deal.itemId]);
          } else {
            await _equip(deal.itemId);
          }
        } else {
          await _equip(deal.itemId);
        }
      },
    );
  }

  List<Widget> _buildSetsSlivers(
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
    String playerDisplayName,
  ) {
    final sets = showcase.bundles
        .where((b) => _setCategory == 'all' || b.category == _setCategory)
        .toList();
    const filters = [
      ('all', 'Tümü'),
      ('tribun', 'Tribün'),
      ('milli', 'Millî'),
      ('tema', 'Tema'),
    ];
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        sliver: SliverList.list(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, lbl) in filters)
                  ChoiceChip(
                    key: ValueKey('store-set-filter-$k'),
                    label: Text(lbl),
                    selected: _setCategory == k,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() => _setCategory = k),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            for (final bundle in sets) ...[
              _BundleShowcaseCard(
                key: ValueKey('store-bundle-${bundle.bundleId}'),
                bundle: bundle,
                headerLabel: bundle.categoryLabel.toUpperCase(),
                avatarForFrame: d.selectedAvatarId,
                onTap: () => unawaited(
                  _openBundleSheet(bundle, showcase, playerDisplayName),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildCratesSlivers(
    StoreCatalogSnapshot d,
    StoreShowcaseSnapshot showcase,
  ) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        sliver: SliverList.list(
          children: [
            PitchPanel(
              child: Text(
                'Linkball kasaları yalnızca dolabında henüz bulunmayan kozmetiklerden açılır; tüm oranlar şeffaftır.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 12),
            for (final crate in showcase.crates) ...[
              Builder(
                builder: (_) {
                  final style = MatchdayRarityStyle.fromKey(crate.rarity, p, dark: dark);
                  final canOpen =
                      !_busy &&
                      !_loading &&
                      showcase.serverBacked &&
                      (crate.isTactics || crate.unownedCount > 0) &&
                      d.wallet.coins >= crate.priceCoins;
                  return MatchdayRarityCard(
                    key: ValueKey('store-crate-${crate.crateId}'),
                    style: style,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 58,
                              height: 58,
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: style.badgeBg,
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: style.borderColor.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                              ),
                              child: Center(
                                child: ArenaJeCrateImage(
                                  crateId: crate.crateId.startsWith('crate_')
                                      ? 'match_${crate.crateId.substring(6)}'
                                      : crate.crateId,
                                  size: 46,
                                  fallback: Icon(
                                    Icons.inventory_2_outlined,
                                    size: 28,
                                    color: style.badgeFg,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MatchdayRarityBadge(style: style),
                                  const SizedBox(height: 6),
                                  Text(crate.title, style: Theme.of(context).textTheme.titleMedium),
                                  const SizedBox(height: 2),
                                  Text(
                                    crate.subtitle,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: ValueKey('store-crate-odds-${crate.crateId}'),
                              onPressed: () => unawaited(
                                showStoreCrateOddsSheet(
                                  context,
                                  crate: crate,
                                  coins: d.wallet.coins,
                                  serverBacked: showcase.serverBacked,
                                  onOpenCrate: () => _openCrate(crate),
                                ),
                              ),
                              icon: const Icon(Icons.info_outline_rounded, size: 18),
                              label: const Text('Olasılıklar'),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: canOpen
                                    ? const Color(0xFF4A8500)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: canOpen
                                    ? [
                                        BoxShadow(
                                          color: PitchColors.lime.withValues(
                                            alpha: dark ? 0.28 : 0.16,
                                          ),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Padding(
                                padding: EdgeInsets.only(
                                  bottom: canOpen ? 2.5 : 0,
                                ),
                                child: FilledButton.icon(
                                  key: ValueKey(
                                    'store-crate-open-${crate.crateId}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: canOpen
                                      ? () => unawaited(_openCrate(crate))
                                      : null,
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    !crate.isTactics && crate.unownedCount == 0
                                        ? 'Tamamlandı'
                                        : 'Aç · ${crate.priceCoins} Coin',
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildSinglesSlivers(StoreCatalogSnapshot d) {
    final avatarOffers = avatarStoreOffers(d.offers);
    final avatarDefinitions = [for (final o in avatarOffers) UserAvatarCatalog.byId(o.itemId)!];
    final ownedIds = {for (final entry in d.inventory.entries) if (entry.value.quantity > 0) entry.key};
    final filteredAvatars = _avatarFilter.apply(avatarDefinitions, ownedIds);
    final offersByAvatar = {for (final o in avatarOffers) o.itemId: o};
    final guide = d.boostGuide;
    final groups = {for (final g in guide) g.group}.toList();
    final group = groups.contains(_guideGroup) ? _guideGroup! : (groups.isEmpty ? '' : groups.first);
    final selectedGuide = guide.where((g) => g.modeId == _guideMode).firstOrNull;
    final guideItems = {for (final x in selectedGuide?.supports ?? const <({String itemId, String title, String effect})>[]) x.itemId};
    final visible = _tab == 'avatar'
        ? [for (final a in filteredAvatars) offersByAvatar[a.id]!]
        : d.offers.where((o) => o.itemType == _tab &&
            (_tab != 'kit' || _kitCategory == 'all' || o.category == _kitCategory) &&
            (_tab != 'boost' || _boostCategory == 'all' ||
              (_boostCategory == 'packs' ? o.units > 1 : o.boostCategory == _boostCategory)) &&
            (_tab != 'boost' || selectedGuide == null || guideItems.contains(o.itemId)) &&
            (!_ownedOnly || ownedIds.contains(o.itemId))).toList();
    final previewCount = avatarOffers.where((o) => o.isPreview).length;

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
        sliver: SliverList.list(
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final row in const [
                  ('boost', 'Güçlendirmeler'),
                  ('avatar', 'Avatarlar'),
                  ('kit', 'Formalar'),
                ])
                  ChoiceChip(
                    label: Text(row.$2),
                    selected: _tab == row.$1,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() => _tab = row.$1),
                  ),
                if (_tab != 'avatar') FilterChip(
                  label: const Text('Çantam'),
                  selected: _ownedOnly,
                  onSelected: _busy
                      ? null
                      : (v) => setState(() => _ownedOnly = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_tab == 'boost') ...[
              const Text(
                'Destekler uyumlu tek kişilik oyunlarda kullanılır. Destek kullanılan sonuç Yardımlı olarak kaydedilir; online düellolarda ve sıralamada destek yoktur.',
              ),
              if (_legacyValue > 0 && guide.isNotEmpty) ...[
                const SizedBox(height: 12),
                _legacyCard(),
              ],
              if (guide.isNotEmpty) ...[
                const SizedBox(height: 12),
                _guidePanel(guide, groups, group, selectedGuide),
              ],
              const SizedBox(height: 12),
              if (d.hintsVersion == 2) ...[
                const SizedBox(height: 12),
                _jokerCard(d.inventory['hint_joker']?.quantity ?? 0),
              ],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final category in d.hintsVersion == 2 ? const [
                  ('all', 'Tümü'), ('Hafif', 'Hafif'), ('Güçlü', 'Güçlü'), ('packs', 'Paketler'),
                ] : const [
                  ('all', 'Tümü'), ('Temel', 'Temel'), ('Taktiksel', 'Taktiksel'),
                  ('Güçlü', 'Güçlü'), ('packs', 'Paketler'),
                ]) ChoiceChip(label: Text(category.$2), selected: _boostCategory == category.$1,
                  onSelected: _busy ? null : (_) => setState(() => _boostCategory = category.$1)),
              ]),
            ],
            if (_tab == 'avatar') ...[
              const Text(
                'Futbolcu, teknik direktör ve özel portrelerden avatarını seç. Satın aldıktan sonra profilinde kullanabilirsin.',
              ),
              const SizedBox(height: 12),
              AvatarFilterBar(
                filter: _avatarFilter, avatars: avatarDefinitions,
                resultCount: visible.length, enabled: !_busy,
                onChanged: (value) => setState(() => _avatarFilter = value),
              ),
              if (previewCount > 0) Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('$previewCount avatarın satışı henüz açılmadı. Görsellerini inceleyebilir, satış durumu için mağazayı yenileyebilirsin.',
                  style: Theme.of(context).textTheme.bodySmall),
              ),
            ],
            if (_tab == 'kit') ...[
              const Text(
                'Takım renklerini profiline taşı. Logosuz, sponsorsuz özgün tasarımlar; resmî takım ürünü değildir.',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in const [
                    ('all', 'Tüm formalar'),
                    ('tr', 'Türkiye'),
                    ('england', 'İngiltere'),
                    ('spain', 'İspanya'),
                    ('italy', 'İtalya'),
                    ('germany', 'Almanya'),
                    ('france', 'Fransa'),
                    ('kits', 'Linkball'),
                  ])
                    ChoiceChip(
                      label: Text(category.$2),
                      selected: _kitCategory == category.$1,
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _kitCategory = category.$1),
                    ),
                ],
              ),
              if (d.selectedKitId.isNotEmpty)
                TextButton.icon(
                  onPressed: _busy ? null : () => _equip('kit_none'),
                  icon: const Icon(Icons.checkroom_outlined),
                  label: const Text('Profil formasını çıkar'),
                ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
      if (visible.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SocialNotice(
              title: _tab == 'avatar' ? 'Avatar bulunamadı' : 'Burada henüz ürün yok',
              message: _tab == 'avatar' ? 'Başka bir isim ara veya filtrelerini temizle.' : 'Çanta filtresini kapatabilir veya diğer kategorilere bakabilirsin.',
              actionLabel: 'Filtreleri temizle',
              onAction: () => setState(() {
                _avatarFilter = const AvatarBrowserFilter();
                _ownedOnly = false;
                _kitCategory = 'all';
                _boostCategory = 'all';
                _guideMode = null;
              }),
            ),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        sliver: SliverList.builder(
          itemCount: (visible.length / 2).ceil(),
          itemBuilder: (context, row) => LayoutBuilder(
            builder: (context, constraints) {
              final two =
                  constraints.maxWidth >= 340 &&
                  MediaQuery.textScalerOf(context).scale(14) < 19;
              final start = row * 2;
              if (!two) {
                return Column(
                  children: [
                    _card(visible[start]),
                    if (start + 1 < visible.length) _card(visible[start + 1]),
                  ],
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _card(visible[start])),
                    const SizedBox(width: 12),
                    Expanded(
                      child: start + 1 < visible.length
                          ? _card(visible[start + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: PitchRow(
            title: 'Linkball Pro',
            subtitle: 'Üyeliğini ve ayrıcalıklarını incele',
            icon: Icons.workspace_premium_outlined,
            onTap: _busy ? null : () => _open(const PremiumPage()),
          ),
        ),
      ),
    ];
  }

  /// İpucu v2: the Pro Joker is not sold; Pro players see their stock, others a way to Pro.
  Widget _jokerCard(int joker) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rarity = MatchdayRarityStyle.legendary(p, dark: dark);
    return MatchdayRarityCard(
      key: ValueKey(joker > 0 ? 'store-joker' : 'store-joker-teaser'),
      style: rarity,
      child: Row(
        children: [
          Icon(Icons.auto_awesome, color: rarity.badgeFg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  joker > 0
                      ? "Joker · Pro'ya özel · ×$joker"
                      : "Joker İpucu · Pro'ya özel",
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  joker > 0
                      ? 'Herhangi bir ipucunun yerine kullanılır; panelde seçersin.'
                      : 'Her oyunda herhangi bir ipucunun yerine geçer. Pro sandığı ve sezon Pro şeridinden gelir.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (joker == 0)
            TextButton(
              onPressed: _busy ? null : () => _open(const PremiumPage()),
              child: const Text('Pro'),
            ),
        ],
      ),
    );
  }

  Widget _card(StoreOffer o) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rarity = MatchdayRarityStyle.forStoreOffer(o, p, dark: dark);
    final stock = _data!.inventory[o.itemId];
    final owned = stock != null && stock.quantity > 0;
    final equipped = o.itemType == 'avatar'
        ? _data!.selectedAvatarId == o.itemId
        : o.itemType == 'kit' && _data!.selectedKitId == o.itemId;
    final enough = _data!.wallet.coins >= o.priceCoins;
    final kit = profileKit(o.itemId);
    final medalAccent = rarity.rarity == MatchdayRarity.standard
        ? socialAccent(context)
        : rarity.borderColor;
    return Padding(
      // Boost packs share an inventory item, but each pack is a distinct offer.
      key: ValueKey('store-${o.isAvatar ? o.itemId : o.offerId}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: MatchdayRarityCard(
        style: rarity,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      rarity.glowColor.withValues(alpha: dark ? 0.24 : 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: o.isAvatar
                    ? UserAvatarBadge(avatarId: o.itemId, radius: 32)
                    : kit != null
                    ? ProfileKitView(kit: kit)
                    : _BoostMedal(
                        icon: o.boostIcon,
                        units: o.units,
                        accentColor: medalAccent,
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                MatchdayRarityBadge(style: rarity),
                if (o.itemType == 'boost')
                  _Tag(o.units > 1 ? '${o.boostCategory} · Paket' : o.boostCategory),
                if (o.isAvatar && o.priceCoins >= 450 && !o.isPreview)
                  _Tag('Özel', key: ValueKey('store-special-${o.itemId}')),
              ],
            ),
            const SizedBox(height: 8),
            Text(o.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              o.itemType == 'boost'
                  ? '${o.units} kullanım · Çantanda ${stock?.quantity ?? 0}'
                  : o.itemType == 'kit'
                  ? 'Profil forması'
                  : avatarCategories[avatarCategory(UserAvatarCatalog.byId(o.itemId)!)] ?? 'Profil avatarı',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            if (o.itemType == 'boost') ...[
              if (o.subtitle.isNotEmpty) Text(o.subtitle, style: Theme.of(context).textTheme.bodySmall),
              if (o.modes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(_modesLine(o.modes), style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: socialAccent(context))),
              ],
              const SizedBox(height: 10),
            ],
            if (!o.isPreview && (!o.oneTime || !owned))
              Text(
                '${o.priceCoins} Link Coin',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            const SizedBox(height: 12),
            if (o.oneTime && owned)
              OutlinedButton(
                onPressed: _busy || _loading || equipped
                    ? null
                    : () => _equip(o.itemId),
                child: Text(
                  equipped
                      ? 'Kullanılıyor'
                      : o.itemType == 'kit'
                      ? 'Giy'
                      : 'Kullan',
                ),
              )
            else if (o.isPreview)
              const OutlinedButton(onPressed: null, child: Text('Satışa hazırlanıyor'))
            else
              FilledButton(
                onPressed: _busy || _loading || !enough ? null : () => _buy(o),
                child: Text(
                  enough
                      ? 'Satın al'
                      : '${o.priceCoins - _data!.wallet.coins} coin eksik',
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// "3 oyunda: Günün Sorusu · Sahte Kulüp Sonsuz · …" without a wall of names.
  static String _modesLine(List<String> modes) {
    final names = [for (final m in modes) boostModeNames[m] ?? m];
    final shown = names.take(3).join(' · ');
    return names.length <= 3
        ? '${names.length} oyunda: $shown'
        : '${names.length} oyunda: $shown +${names.length - 3}';
  }

  Widget _legacyCard() {
    final theme = Theme.of(context);
    final lines = [
      if (_stock('boost_last_letter') > 0) '${_stock('boost_last_letter')} Son Harf',
      if (_stock('boost_anagram') > 0) '${_stock('boost_anagram')} Harf karışımı',
    ];
    return PitchPanel(
      key: const ValueKey('store-legacy'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.autorenew_rounded, color: socialAccent(context)),
            const SizedBox(width: 8),
            Expanded(child: Text('Eski destekler', style: theme.textTheme.titleMedium)),
          ]),
          const SizedBox(height: 6),
          Text(
            'Çantanda ${lines.join(' ve ')} var. Bu destekler artık satılmıyor; aynı fiyattaki yeni '
            'desteklere birebir çevirebilirsin: Son Harf → Temel bilgi, Harf karışımı → Güçlü bilgi.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: _busy || _loading ? null : _convertLegacy,
            icon: const Icon(Icons.lightbulb_outline_rounded),
            label: Text('$_legacyValue desteği çevir'),
          ),
        ],
      ),
    );
  }

  Widget _guidePanel(List<StoreBoostGuide> guide, List<String> groups, String group, StoreBoostGuide? selected) {
    final theme = Theme.of(context);
    final modes = guide.where((g) => g.group == group).toList();
    return PitchPanel(
      key: const ValueKey('store-guide'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.travel_explore_rounded, color: socialAccent(context)),
            const SizedBox(width: 8),
            Expanded(child: Text('Oyuna göre destekler', style: theme.textTheme.titleMedium)),
          ]),
          const SizedBox(height: 4),
          Text('Bir oyun seç; orada hangi desteğin ne yaptığını ve çantanda kaç tane olduğunu gör.',
            style: theme.textTheme.bodySmall),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final g in groups) Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(g), selected: g == group,
                  onSelected: _busy ? null : (_) => setState(() {
                    _guideGroup = g;
                    _guideMode = null;
                  }),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final m in modes) FilterChip(
              key: ValueKey('guide-${m.modeId}'),
              label: Text(m.name), selected: m.modeId == selected?.modeId,
              visualDensity: VisualDensity.compact,
              onSelected: _busy ? null : (v) => setState(() => _guideMode = v ? m.modeId : null),
            ),
          ]),
          if (selected != null) ...[
            const Divider(height: 24),
            for (final x in selected.supports) Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(storeBoostIcon(x.itemId), size: 22, color: socialAccent(context)),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.title, style: theme.textTheme.titleSmall),
                  if (x.effect.isNotEmpty) Text(x.effect, style: theme.textTheme.bodySmall),
                ])),
                const SizedBox(width: 8),
                _Tag('Çantanda ${_stock(x.itemId)}'),
              ]),
            ),
            Text('Aşağıda yalnızca ${selected.name} için işe yarayan ürünler listeleniyor.',
              style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final accent = socialAccent(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: accent)),
    );
  }
}

/// Round support emblem; packs show their count on a small badge.
class _BoostMedal extends StatelessWidget {
  const _BoostMedal({
    required this.icon,
    required this.units,
    this.accentColor,
  });
  final IconData icon;
  final int units;
  final Color? accentColor;
  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? socialAccent(context);
    return SizedBox(
      width: 72, height: 64,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Container(
          width: 60, height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [accent.withValues(alpha: .28), accent.withValues(alpha: .06)]),
            border: Border.all(color: accent.withValues(alpha: .45)),
          ),
          child: Icon(icon, size: 30, color: accent),
        ),
        if (units > 1) Positioned(
          right: 0, top: 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(999)),
            child: Text('×$units', style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.surface, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }
}

class _BundleShowcaseCard extends StatelessWidget {
  final StoreBundleOffer bundle;
  final String headerLabel;
  final String? timerText;
  final String avatarForFrame;
  final VoidCallback onTap;

  const _BundleShowcaseCard({
    super.key,
    required this.bundle,
    required this.headerLabel,
    this.timerText,
    required this.avatarForFrame,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = MatchdayRarityStyle.fromKey(bundle.rarity, p, dark: dark);

    return MatchdayRarityCard(
      style: style,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                headerLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: style.badgeFg,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  if (timerText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.raised,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        timerText!,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.muted),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: bundle.ownedItemIds.isNotEmpty && !bundle.allOwned
                          ? p.success.withValues(alpha: 0.16)
                          : p.goldSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      bundle.ownedItemIds.isNotEmpty && !bundle.allOwned
                          ? '${bundle.ownedItemIds.length}/${bundle.items.length} sende'
                          : '%${bundle.discountPct} AVANTAJ',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: bundle.ownedItemIds.isNotEmpty && !bundle.allOwned
                            ? p.success
                            : p.gold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            bundle.title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (bundle.subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              bundle.subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth < 260 || bundle.items.length <= 2 ? 2 : 3;
              final tileW = (c.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in bundle.items)
                    SizedBox(
                      width: tileW,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.raised.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: item.owned
                                ? p.success.withValues(alpha: 0.7)
                                : p.border,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: 52,
                              child: Center(
                                child: buildCosmeticItemVisual(
                                  itemType: item.itemType,
                                  itemId: item.itemId,
                                  avatarForFrame: avatarForFrame,
                                  size: 48,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              item.owned
                                  ? '✓ Sende'
                                  : cosmeticItemTypeLabel(item.itemType),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: item.owned ? p.success : p.text,
                                fontWeight: item.owned ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                bundle.allOwned
                    ? 'Tüm parçalar dolabında'
                    : 'Tekli toplam: ${bundle.remainingPriceCoins} Coin',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              bundle.allOwned
                  ? Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: p.success.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'İncele',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: p.success,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF4C8E00),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: PitchColors.lime.withValues(alpha: 0.24),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 2.5),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [PitchColors.lime, PitchColors.limeDeep],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${bundle.finalPriceCoins} Coin',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: PitchColors.onAction,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                      ),
                    ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DailyDealCard extends StatelessWidget {
  final StoreDailyDeal deal;
  final bool owned;
  final String avatarForFrame;
  final MatchdayRarityStyle style;
  final VoidCallback onTap;

  const _DailyDealCard({
    required this.deal,
    required this.owned,
    required this.avatarForFrame,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return MatchdayRarityCard(
      key: ValueKey('store-daily-deal-${deal.itemId}'),
      style: style,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              MatchdayRarityBadge(style: style),
              if (deal.discountPct > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: PitchColors.lime,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '-%${deal.discountPct}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: PitchColors.onAction,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 60,
            child: Center(
              child: buildCosmeticItemVisual(
                itemType: deal.itemType,
                itemId: deal.itemId,
                avatarForFrame: avatarForFrame,
                size: 56,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            deal.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            cosmeticItemTypeLabel(deal.itemType),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: owned ? p.success.withValues(alpha: 0.14) : p.goldSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              owned ? '✓ Dolabında' : '${deal.priceCoins} Coin',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: owned ? p.success : p.gold,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback onTap;

  const _ShortcutCard({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return MatchdayVipPanel(
      accentColor: accent,
      borderRadius: 16,
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: accent),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _SeasonExclusiveRef {
  final String itemType;
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final bool starter;
  final int? seasonStep;
  final String? seasonLane;

  const _SeasonExclusiveRef({
    required this.itemType,
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    required this.starter,
    required this.seasonStep,
    required this.seasonLane,
  });
}

class _SeasonExclusiveCard extends StatelessWidget {
  final _SeasonExclusiveRef item;
  final bool owned;
  final bool equipped;
  final String avatarForFrame;
  final MatchdayRarityStyle style;
  final VoidCallback onTap;

  const _SeasonExclusiveCard({
    required this.item,
    required this.owned,
    required this.equipped,
    required this.avatarForFrame,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final isPro = item.seasonLane == 'pro';
    final statusBg = equipped || owned
        ? p.success.withValues(alpha: 0.14)
        : isPro
        ? p.goldSoft
        : p.tint;
    final statusFg = equipped || owned
        ? p.success
        : isPro
        ? p.gold
        : p.accent;
    final statusLabel = equipped
        ? '✓ Kuşanıldı'
        : owned
        ? '✓ Dolabında'
        : 'Kademe ${item.seasonStep ?? '-'} · ${isPro ? 'Pro' : 'Ücretsiz'}';

    return MatchdayRarityCard(
      key: ValueKey('store-season-item-${item.itemId}'),
      style: style,
      padding: const EdgeInsets.all(10),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              MatchdayRarityBadge(style: style),
              if (item.seasonLane == 'pro' && !owned)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: p.goldSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'PRO',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 54,
            child: Center(
              child: buildCosmeticItemVisual(
                itemType: item.itemType,
                itemId: item.itemId,
                avatarForFrame: avatarForFrame,
                size: 48,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            cosmeticItemTypeLabel(item.itemType),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              statusLabel,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: statusFg,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
