import 'package:flutter/material.dart';

import '../models/avatar_store_catalog.dart';
import '../models/cosmetics_models.dart';
import '../models/store_collection.dart';
import '../models/store_models.dart';
import '../models/user_avatar_catalog.dart';
import '../theme/ortak_saha_theme.dart';
import 'matchday_emote.dart';
import 'matchday_rarity.dart';
import 'matchday_vs_card.dart';
import 'store_showcase_sheets.dart';

class _DolabimEntry {
  final String itemType;
  final String itemId;
  final String title;
  final String subtitle;
  final String rarity;
  final int priceCoins;
  final int? originalPriceCoins;
  final int discountPct;
  final bool starter;
  final bool isPreview;
  final String unlockSource;
  final int? seasonStep;
  final String? seasonLane;
  final String? setId;
  final StoreOffer? legacyOffer;

  bool get isSeasonPass => unlockSource == 'season_pass';
  bool get hasDailyDiscount =>
      discountPct > 0 &&
      originalPriceCoins != null &&
      originalPriceCoins! > priceCoins;

  const _DolabimEntry({
    required this.itemType,
    required this.itemId,
    required this.title,
    required this.subtitle,
    required this.rarity,
    required this.priceCoins,
    this.originalPriceCoins,
    this.discountPct = 0,
    this.starter = false,
    this.isPreview = false,
    this.unlockSource = 'shop',
    this.seasonStep,
    this.seasonLane,
    this.setId,
    this.legacyOffer,
  });

  _DolabimEntry withDailyDeal(StoreDailyDeal deal) => _DolabimEntry(
    itemType: itemType,
    itemId: itemId,
    title: title,
    subtitle: subtitle,
    rarity: rarity,
    priceCoins: deal.priceCoins,
    originalPriceCoins: deal.originalPriceCoins,
    discountPct: deal.discountPct,
    starter: starter,
    isPreview: isPreview,
    unlockSource: unlockSource,
    seasonStep: seasonStep,
    seasonLane: seasonLane,
    setId: setId,
    legacyOffer: legacyOffer,
  );
}

/// "Dolabım" (My Collection & Match Identity) view embedded inside [StorePage].
class StoreDolabimView extends StatefulWidget {
  final StoreCatalogSnapshot data;
  final StoreShowcaseSnapshot showcase;
  final String displayName;
  final String identitySubtitle;
  final bool busy;
  final Future<void> Function(String itemId) onEquip;
  final Future<void> Function(List<String> nextLoadout)? onSaveEmoteLoadout;
  final Future<void> Function(String itemId, int priceCoins) onBuyCosmetic;
  final Future<void> Function(StoreOffer offer) onBuyOffer;
  final void Function(String bundleId) onOpenBundle;
  final VoidCallback? onOpenSeasonPass;
  final String initialCategory;

  const StoreDolabimView({
    super.key,
    required this.data,
    required this.showcase,
    required this.displayName,
    required this.identitySubtitle,
    required this.busy,
    required this.onEquip,
    this.onSaveEmoteLoadout,
    required this.onBuyCosmetic,
    required this.onBuyOffer,
    required this.onOpenBundle,
    this.onOpenSeasonPass,
    this.initialCategory = 'frame',
  });

  @override
  State<StoreDolabimView> createState() => _StoreDolabimViewState();
}

class _StoreDolabimViewState extends State<StoreDolabimView> {
  late String _category;
  bool _ownedOnly = false;
  String? _rarityFilter;
  String _sortOrder = 'default';

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
  }

  static int _rarityRank(String rarity) => switch (rarity) {
    'standard' => 0,
    'rare' => 1,
    'epic' => 2,
    'legendary' => 3,
    _ => 0,
  };

  void _cycleSortOrder() {
    setState(() {
      _sortOrder = switch (_sortOrder) {
        'default' => 'rarity_asc',
        'rarity_asc' => 'rarity_desc',
        _ => 'default',
      };
    });
  }

  bool _isOwned(String type, String id) {
    if (type == 'frame' && id == starterFrameId) return true;
    if (type == 'vs_card' && id == starterVsCardId) return true;
    if (type == 'stage' && id == starterStageId) return true;
    if (type == 'victory' && id == starterVictoryId) return true;
    if (type == 'emote' && isStarterEmoteId(id)) return true;
    if (type == 'avatar' && UserAvatarCatalog.byId(id)?.isStarter == true) {
      return true;
    }
    return (widget.data.inventory[id]?.quantity ?? 0) > 0;
  }

  bool _isEquipped(String type, String id) => switch (type) {
    'frame' => widget.data.selectedFrameId == id,
    'vs_card' => widget.data.selectedVsCardId == id,
    'stage' => widget.data.selectedStageId == id,
    'victory' => widget.data.selectedVictoryId == id,
    'emote' => widget.data.selectedEmotes.contains(id),
    'avatar' => widget.data.selectedAvatarId == id,
    'kit' => widget.data.selectedKitId == id,
    _ => false,
  };

  List<_DolabimEntry> _entriesFor(String cat) {
    final frames = widget.showcase.frames.isNotEmpty
        ? widget.showcase.frames
        : allCosmeticFrames;
    final cards = widget.showcase.vsCards.isNotEmpty
        ? widget.showcase.vsCards
        : allCosmeticVsCards;
    final stages = widget.showcase.stages.isNotEmpty
        ? widget.showcase.stages
        : allCosmeticStages;
    final victories = widget.showcase.victories.isNotEmpty
        ? widget.showcase.victories
        : allCosmeticVictories;
    final emotes = widget.showcase.emotes.isNotEmpty
        ? widget.showcase.emotes
        : allCosmeticEmotes;

    final dealsById = <String, StoreDailyDeal>{
      for (final d in widget.showcase.dailyDeals)
        if (d.discountPct > 0 && d.originalPriceCoins > d.priceCoins)
          d.itemId: d,
    };
    List<_DolabimEntry> applyDeals(List<_DolabimEntry> entries) => [
      for (final entry in entries)
        if (!entry.starter &&
            !entry.isSeasonPass &&
            !entry.isPreview &&
            dealsById.containsKey(entry.itemId))
          entry.withDailyDeal(dealsById[entry.itemId]!)
        else
          entry,
    ];

    if (cat == 'frame') {
      return applyDeals([
        for (final f in frames)
          _DolabimEntry(
            itemType: 'frame',
            itemId: f.itemId,
            title: f.title,
            subtitle: f.subtitle,
            rarity: f.rarity,
            priceCoins: f.priceCoins,
            starter: f.starter,
            unlockSource: f.unlockSource,
            seasonStep: f.seasonStep,
            seasonLane: f.seasonLane,
            setId: f.setId,
          ),
      ]);
    }
    if (cat == 'vs_card') {
      return applyDeals([
        for (final c in cards)
          _DolabimEntry(
            itemType: 'vs_card',
            itemId: c.itemId,
            title: c.title,
            subtitle: c.subtitle,
            rarity: c.rarity,
            priceCoins: c.priceCoins,
            starter: c.starter,
            unlockSource: c.unlockSource,
            seasonStep: c.seasonStep,
            seasonLane: c.seasonLane,
            setId: c.setId,
          ),
      ]);
    }
    if (cat == 'stage') {
      return applyDeals([
        for (final s in stages)
          _DolabimEntry(
            itemType: 'stage',
            itemId: s.itemId,
            title: s.title,
            subtitle: s.subtitle,
            rarity: s.rarity,
            priceCoins: s.priceCoins,
            starter: s.starter,
            unlockSource: s.unlockSource,
            seasonStep: s.seasonStep,
            seasonLane: s.seasonLane,
            setId: s.setId,
          ),
      ]);
    }
    if (cat == 'victory') {
      return applyDeals([
        for (final v in victories)
          _DolabimEntry(
            itemType: 'victory',
            itemId: v.itemId,
            title: v.title,
            subtitle: v.subtitle,
            rarity: v.rarity,
            priceCoins: v.priceCoins,
            starter: v.starter,
            unlockSource: v.unlockSource,
            seasonStep: v.seasonStep,
            seasonLane: v.seasonLane,
            setId: v.setId,
          ),
      ]);
    }
    if (cat == 'emote') {
      return applyDeals([
        for (final e in emotes)
          _DolabimEntry(
            itemType: 'emote',
            itemId: e.itemId,
            title: e.title,
            subtitle: e.subtitle,
            rarity: e.rarity,
            priceCoins: e.priceCoins,
            starter: e.starter,
            unlockSource: e.unlockSource,
            seasonStep: e.seasonStep,
            seasonLane: e.seasonLane,
          ),
      ]);
    }
    if (cat == 'avatar') {
      final avatarOffers = avatarStoreOffers(widget.data.offers);
      return applyDeals([
        for (final o in avatarOffers)
          _DolabimEntry(
            itemType: 'avatar',
            itemId: o.itemId,
            title: o.title,
            subtitle: o.subtitle,
            rarity: o.priceCoins >= 450
                ? 'legendary'
                : o.priceCoins >= 250
                ? 'epic'
                : o.priceCoins >= 150
                ? 'rare'
                : 'standard',
            priceCoins: o.priceCoins,
            isPreview: o.isPreview,
            legacyOffer: o.isPreview ? null : o,
          ),
      ]);
    }

    final kitBundleMap = <String, String>{};
    for (final b in widget.showcase.bundles) {
      for (final item in b.items) {
        if (item.itemType == 'kit') kitBundleMap[item.itemId] = b.bundleId;
      }
    }
    final kitOffers = widget.data.offers
        .where((o) => o.itemType == 'kit')
        .toList();
    if (kitOffers.isNotEmpty) {
      return applyDeals([
        for (final o in kitOffers)
          _DolabimEntry(
            itemType: 'kit',
            itemId: o.itemId,
            title: o.title,
            subtitle: o.subtitle,
            rarity: o.priceCoins >= 350
                ? 'legendary'
                : o.priceCoins >= 200
                ? 'epic'
                : 'rare',
            priceCoins: o.priceCoins,
            setId: kitBundleMap[o.itemId],
            legacyOffer: o,
          ),
      ]);
    }
    return applyDeals([
      for (final k in profileKits)
        _DolabimEntry(
          itemType: 'kit',
          itemId: k.id,
          title: k.title,
          subtitle: 'Profil forması',
          rarity: k.id == 'kit_retro' ? 'legendary' : 'epic',
          priceCoins: k.id == 'kit_retro' ? 350 : 300,
          setId: kitBundleMap[k.id],
        ),
    ]);
  }

  Future<void> _saveEmoteLoadout(List<String> next) async {
    if (next.isEmpty) return;
    if (widget.onSaveEmoteLoadout != null) {
      await widget.onSaveEmoteLoadout!(next);
    } else {
      await widget.onEquip(next.last);
    }
  }

  Future<void> _handleTap(_DolabimEntry entry) async {
    if (widget.busy) return;
    final owned = _isOwned(entry.itemType, entry.itemId);
    final equipped = _isEquipped(entry.itemType, entry.itemId);
    if (entry.itemType == 'emote') {
      if (owned && !equipped && widget.data.selectedEmotes.length < maxEmoteLoadout) {
        final next = [...widget.data.selectedEmotes, entry.itemId];
        await _saveEmoteLoadout(next);
        return;
      }
    } else if (owned && !equipped) {
      await widget.onEquip(entry.itemId);
      return;
    }

    final parentSet = entry.setId == null
        ? null
        : widget.showcase.bundles
              .where((b) => b.bundleId == entry.setId)
              .firstOrNull;

    await showStoreCosmeticItemSheet(
      context,
      itemType: entry.itemType,
      itemId: entry.itemId,
      title: entry.title,
      subtitle: entry.subtitle,
      rarity: entry.rarity,
      priceCoins: entry.priceCoins,
      originalPriceCoins: entry.originalPriceCoins,
      owned: owned,
      equipped: equipped,
      isPreview: entry.isPreview,
      serverBacked: entry.legacyOffer != null || widget.showcase.serverBacked,
      unlockSource: entry.unlockSource,
      seasonStep: entry.seasonStep,
      seasonLane: entry.seasonLane,
      onOpenSeasonPass: widget.onOpenSeasonPass,
      parentSetTitle: parentSet?.title,
      parentSetDiscountPct: parentSet?.discountPct,
      onOpenParentSet: parentSet == null
          ? null
          : () => widget.onOpenBundle(parentSet.bundleId),
      displayName: widget.displayName,
      identitySubtitle: widget.identitySubtitle,
      equippedAvatarId: widget.data.selectedAvatarId,
      equippedFrameId: widget.data.selectedFrameId,
      equippedVsCardId: widget.data.selectedVsCardId,
      equippedKitId: widget.data.selectedKitId,
      coins: widget.data.wallet.coins,
      onBuy: () async {
        if (entry.isPreview) return;
        if (entry.hasDailyDiscount || entry.legacyOffer == null) {
          await widget.onBuyCosmetic(entry.itemId, entry.priceCoins);
        } else {
          await widget.onBuyOffer(entry.legacyOffer!);
        }
      },
      onEquip: () async {
        if (entry.itemType == 'emote') {
          final current = List<String>.from(widget.data.selectedEmotes);
          if (current.contains(entry.itemId)) {
            if (current.length <= 1) return;
            current.remove(entry.itemId);
          } else if (current.length < maxEmoteLoadout) {
            current.add(entry.itemId);
          } else {
            current[maxEmoteLoadout - 1] = entry.itemId;
          }
          await _saveEmoteLoadout(current);
          return;
        }
        await widget.onEquip(entry.itemId);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final allEntries = _entriesFor(_category);
    final ownedCount = allEntries
        .where((e) => _isOwned(e.itemType, e.itemId))
        .length;
    final ratio = allEntries.isEmpty ? 0.0 : ownedCount / allEntries.length;

    final visible = allEntries.where((e) {
      if (_ownedOnly && !_isOwned(e.itemType, e.itemId)) return false;
      if (_rarityFilter != null && e.rarity != _rarityFilter) return false;
      return true;
    }).toList();
    if (_sortOrder != 'default') {
      final originalPos = <String, int>{
        for (var i = 0; i < visible.length; i++) visible[i].itemId: i,
      };
      visible.sort((a, b) {
        final cmp = _rarityRank(a.rarity).compareTo(_rarityRank(b.rarity));
        if (cmp != 0) return _sortOrder == 'rarity_asc' ? cmp : -cmp;
        return (originalPos[a.itemId] ?? 0).compareTo(originalPos[b.itemId] ?? 0);
      });
    }

    const cats = [
      ('frame', 'Çerçeve', Icons.motion_photos_on_outlined),
      ('vs_card', 'Maç Kartı', Icons.style_outlined),
      ('stage', 'Sahne', Icons.stadium_outlined),
      ('victory', 'Kutlama', Icons.auto_awesome_outlined),
      ('avatar', 'Avatar', Icons.face_retouching_natural_outlined),
      ('kit', 'Forma', Icons.checkroom_outlined),
      ('emote', 'Tepkiler', Icons.mood_rounded),
    ];

    final rarityDots = [
      ('legendary', 'Efsanevi', dark ? PitchColors.goldBright : p.gold),
      ('epic', 'Epik', dark ? const Color(0xFFB388FF) : const Color(0xFF6B3FA0)),
      ('rare', 'Nadir', p.accent),
      ('standard', 'Standart', p.muted),
    ];

    final emotes = widget.showcase.emotes.isNotEmpty
        ? widget.showcase.emotes
        : allCosmeticEmotes;

    final (sortIcon, sortLabel) = switch (_sortOrder) {
      'rarity_asc' => (Icons.arrow_upward_rounded, 'Sıradan önce'),
      'rarity_desc' => (Icons.arrow_downward_rounded, 'Efsanevi önce'),
      _ => (Icons.swap_vert_rounded, 'Sırala'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MatchIdentityCard(
          displayName: widget.displayName,
          subtitle: widget.identitySubtitle,
          avatarId: widget.data.selectedAvatarId,
          frameId: widget.data.selectedFrameId,
          vsCardId: widget.data.selectedVsCardId,
          kitId: widget.data.selectedKitId,
          onPreviewTap: () => showMatchIdentityPreviewDialog(
            context,
            displayName: widget.displayName,
            subtitle: widget.identitySubtitle,
            avatarId: widget.data.selectedAvatarId,
            frameId: widget.data.selectedFrameId,
            vsCardId: widget.data.selectedVsCardId,
            kitId: widget.data.selectedKitId,
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < cats.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 74),
                  child: _CategoryButton(
                    key: ValueKey('dolabim-cat-${cats[i].$1}'),
                    icon: cats[i].$3,
                    label: cats[i].$2,
                    selected: _category == cats[i].$1,
                    onTap: widget.busy
                        ? null
                        : () => setState(() => _category = cats[i].$1),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (_category == 'emote') ...[
          MatchdayEmoteDeckPanel(
            loadout: widget.data.selectedEmotes,
            emotes: emotes,
            busy: widget.busy,
            onSaveLoadout: _saveEmoteLoadout,
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: dark
                ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
                : p.surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
            ),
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
                  Text(
                    '$ownedCount / ${allEntries.length}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 64,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 6,
                        backgroundColor: p.raised,
                        valueColor: AlwaysStoppedAnimation(p.limeInk),
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    key: const ValueKey('dolabim-owned-filter'),
                    label: const Text('Sende'),
                    selected: _ownedOnly,
                    onSelected: widget.busy
                        ? null
                        : (v) => setState(() => _ownedOnly = v),
                  ),
                  ActionChip(
                    key: const ValueKey('dolabim-sort-btn'),
                    avatar: Icon(
                      sortIcon,
                      size: 16,
                      color: _sortOrder == 'default' ? p.muted : p.accent,
                    ),
                    label: Text(
                      sortLabel,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: _sortOrder == 'default' ? p.text : p.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: widget.busy ? null : _cycleSortOrder,
                  ),
                  for (final (key, label, dotColor) in rarityDots)
                    Tooltip(
                      message: label,
                      child: InkWell(
                        key: ValueKey('dolabim-rarity-$key'),
                        customBorder: const CircleBorder(),
                        onTap: widget.busy
                            ? null
                            : () => setState(() {
                                _rarityFilter = _rarityFilter == key ? null : key;
                              }),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: dotColor,
                            border: Border.all(
                              color: _rarityFilter == key ? p.text : p.background,
                              width: _rarityFilter == key ? 2.4 : 1.4,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: dark
                  ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
                  : p.surface.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
              ),
            ),
            child: Column(
              children: [
                Text(
                  'Bu filtrede öğe bulunamadı',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() {
                    _ownedOnly = false;
                    _rarityFilter = null;
                  }),
                  child: const Text('Filtreyi temizle'),
                ),
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (ctx, c) {
              final scaled = MediaQuery.textScalerOf(ctx).scale(14) >= 19;
              final cols = c.maxWidth < 330 || scaled ? 2 : 3;
              final tileWidth = (c.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final entry in visible)
                    SizedBox(
                      width: tileWidth,
                      child: _DolabimTile(
                        key: ValueKey('dolabim-item-${entry.itemId}'),
                        entry: entry,
                        owned: _isOwned(entry.itemType, entry.itemId),
                        equipped: _isEquipped(entry.itemType, entry.itemId),
                        avatarForFrame: widget.data.selectedAvatarId,
                        onTap: () => _handleTap(entry),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _CategoryButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _CategoryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? p.goldSoft
          : (dark
                ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
                : p.surface.withValues(alpha: 0.94)),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? p.gold
              : (dark ? Colors.white.withValues(alpha: 0.12) : p.border),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: selected ? p.gold : p.muted),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? p.gold : p.text,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DolabimTile extends StatelessWidget {
  final _DolabimEntry entry;
  final bool owned;
  final bool equipped;
  final String avatarForFrame;
  final VoidCallback onTap;

  const _DolabimTile({
    super.key,
    required this.entry,
    required this.owned,
    required this.equipped,
    required this.avatarForFrame,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = MatchdayRarityStyle.fromKey(entry.rarity, p, dark: dark);
    final showPassBadge = !owned && entry.isSeasonPass;
    final showPreviewBadge = !owned && entry.isPreview;
    final showDiscountBadge =
        !owned && !entry.isSeasonPass && !entry.isPreview && entry.hasDailyDiscount;

    return MatchdayRarityCard(
      style: style,
      borderRadius: 16,
      padding: const EdgeInsets.all(10),
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: style.badgeFg,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (showDiscountBadge)
                Container(
                  key: ValueKey('dolabim-discount-badge-${entry.itemId}'),
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: p.error.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '-%${entry.discountPct}',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.error,
                      fontWeight: FontWeight.w900,
                      fontSize: 9.5,
                    ),
                  ),
                ),
              if (!owned) Icon(Icons.lock_outline_rounded, size: 14, color: p.muted),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 62,
            child: Center(
              child: buildCosmeticItemVisual(
                itemType: entry.itemType,
                itemId: entry.itemId,
                avatarForFrame: avatarForFrame,
                size: 56,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            key: showPassBadge
                ? ValueKey('dolabim-pass-badge-${entry.itemId}')
                : showPreviewBadge
                ? ValueKey('dolabim-preview-badge-${entry.itemId}')
                : null,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
            decoration: BoxDecoration(
              color: equipped
                  ? PitchColors.lime
                  : owned
                  ? p.success.withValues(alpha: 0.14)
                  : showPreviewBadge
                  ? p.raised
                  : p.goldSoft,
              borderRadius: BorderRadius.circular(10),
              border: showPassBadge
                  ? Border.all(color: p.gold.withValues(alpha: 0.55))
                  : showPreviewBadge
                  ? Border.all(color: p.border)
                  : null,
            ),
            child: showPassBadge
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.confirmation_num_outlined, size: 12, color: p.gold),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Bilet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: p.gold,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  )
                : showPreviewBadge
                ? Text(
                    'Yakında',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: p.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : showDiscountBadge
                ? Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        '${entry.originalPriceCoins}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: p.muted,
                          decoration: TextDecoration.lineThrough,
                          fontSize: 10,
                        ),
                      ),
                      Text(
                        '${entry.priceCoins} Coin',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: p.gold,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  )
                : Text(
                    entry.itemType == 'emote'
                        ? (equipped
                              ? 'Destede ✓'
                              : owned
                              ? 'Desteye Ekle'
                              : '${entry.priceCoins} Coin')
                        : (equipped
                              ? 'Kuşanıldı'
                              : owned
                              ? 'Seç'
                              : '${entry.priceCoins} Coin'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: equipped
                          ? PitchColors.onAction
                          : owned
                          ? p.success
                          : p.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
