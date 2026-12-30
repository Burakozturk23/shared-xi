import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import '../models/meta_boost_models.dart';
import '../models/store_collection.dart';
import '../theme/ortak_saha_theme.dart';
import 'cosmetic_frame.dart';
import 'matchday_emote.dart';
import 'matchday_rarity.dart';
import 'matchday_victory_overlay.dart';
import 'matchday_victory_stage.dart';
import 'matchday_vs_card.dart';
import 'profile_kit.dart';
import 'user_avatar_badge.dart';

String cosmeticItemTypeLabel(String type) => switch (type) {
  'frame' => 'Profil Çerçevesi',
  'vs_card' => 'Maç Kartı',
  'stage' => 'Maç Sonu Sahnesi',
  'victory' => 'Galibiyet Kutlaması',
  'emote' => 'Tepki',
  'avatar' => 'Avatar',
  'kit' => 'Forma',
  _ => 'Kozmetik',
};

Widget buildCosmeticItemVisual({
  required String itemType,
  required String itemId,
  String avatarForFrame = 'starter_ball',
  double size = 56,
  bool animateEntrance = false,
}) {
  if (itemType == 'frame') {
    return CosmeticAvatarFrame(
      avatarId: avatarForFrame,
      frameId: itemId,
      radius: size * 0.36,
      animateEntrance: animateEntrance,
    );
  }
  if (itemType == 'vs_card') {
    final card = cosmeticVsCardById(itemId) ?? allCosmeticVsCards.first;
    return MatchdayVsCardArtwork(
      card: card,
      width: size * 0.84,
      height: size,
    );
  }
  if (itemType == 'stage') {
    final stage = cosmeticStageById(itemId) ?? allCosmeticStages.first;
    return MatchdayVictoryStageArtwork(
      stage: stage,
      width: size * 1.12,
      height: size * 0.72,
    );
  }
  if (itemType == 'victory') {
    final victory = cosmeticVictoryById(itemId) ?? allCosmeticVictories.first;
    return MatchdayVictoryEmblemArtwork(victory: victory, size: size);
  }
  if (itemType == 'emote') {
    final emote = cosmeticEmoteById(itemId) ?? allCosmeticEmotes.first;
    return MatchdayEmoteArtwork(emote: emote, size: size);
  }
  if (itemType == 'kit') {
    final kit = profileKit(itemId);
    if (kit != null) {
      return ProfileKitView(kit: kit, size: size);
    }
  }
  return UserAvatarBadge(avatarId: itemId, radius: size * 0.44);
}

Future<void> showStoreSetDetailSheet(
  BuildContext context, {
  required StoreBundleOffer bundle,
  required String displayName,
  required String subtitle,
  required String equippedAvatarId,
  required String equippedFrameId,
  required String equippedVsCardId,
  required String equippedKitId,
  required int coins,
  required bool serverBacked,
  required Future<void> Function(StoreBundleOffer bundle) onBuyBundle,
  required Future<void> Function(StoreBundleOffer bundle) onEquipSet,
}) async {
  String previewFrame = equippedFrameId;
  String previewVs = equippedVsCardId;
  String previewKit = equippedKitId;
  String? previewStage;
  String? previewVictory;
  for (final item in bundle.items) {
    if (item.itemType == 'frame') previewFrame = item.itemId;
    if (item.itemType == 'vs_card') previewVs = item.itemId;
    if (item.itemType == 'kit') previewKit = item.itemId;
    if (item.itemType == 'stage') previewStage = item.itemId;
    if (item.itemType == 'victory') previewVictory = item.itemId;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final p = PitchColors.of(sheetCtx);
      final dark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final canBuy = serverBacked && !bundle.allOwned && coins >= bundle.finalPriceCoins;

      return SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.88,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.border),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${bundle.categoryLabel.toUpperCase()} · ${bundle.items.length} PARÇA',
                            style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(
                              color: p.gold,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bundle.title,
                            style: Theme.of(sheetCtx).textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                MatchIdentityCard(
                  compact: true,
                  eyebrow: 'SET CANLI ÖNİZLEME',
                  displayName: displayName,
                  subtitle: subtitle,
                  avatarId: equippedAvatarId,
                  frameId: previewFrame,
                  vsCardId: previewVs,
                  kitId: previewKit,
                ),
                if (previewStage != null) ...[
                  const SizedBox(height: 10),
                  MatchdayVictoryStageCard(
                    stageId: previewStage,
                    winnerName: displayName,
                    avatarId: equippedAvatarId,
                    frameId: previewFrame,
                    kitId: previewKit,
                    scoreText: '3 – 1',
                    eyebrow: 'SET ZAFER SAHNESİ',
                    compact: true,
                  ),
                ],
                if (previewVictory != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => showMatchdayVictoryFullscreenPreview(
                      sheetCtx,
                      victoryId: previewVictory!,
                      winnerName: displayName,
                      avatarId: equippedAvatarId,
                      frameId: previewFrame,
                      viewerWon: true,
                      scoreLine: '3 – 1',
                    ),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: const Text('Galibiyet Kutlamasını İzle'),
                  ),
                ],
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (ctx, c) {
                    final cols = c.maxWidth < 300 || bundle.items.length <= 2 ? 2 : 3;
                    final tileWidth = (c.maxWidth - (cols - 1) * 8) / cols;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in bundle.items)
                          SizedBox(
                            width: tileWidth,
                            child: MatchdayRarityCard(
                              style: MatchdayRarityStyle.fromKey(item.rarity, p, dark: dark),
                              borderRadius: 14,
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    height: 56,
                                    child: Center(
                                      child: buildCosmeticItemVisual(
                                        itemType: item.itemType,
                                        itemId: item.itemId,
                                        avatarForFrame: equippedAvatarId,
                                        size: 52,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    cosmeticItemTypeLabel(item.itemType),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(
                                      color: p.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.owned ? 'SENDE ✓' : '${item.priceCoins} Coin',
                                    style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(
                                      color: item.owned ? p.success : p.gold,
                                      fontWeight: FontWeight.w800,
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
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.raised,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          bundle.allOwned
                              ? 'Tüm parçalar dolabında! Tek dokunuşla bu seti kuşanabilirsin.'
                              : bundle.ownedItemIds.isNotEmpty
                              ? '${bundle.ownedItemIds.length} parça zaten dolabında — kalan ${bundle.items.length - bundle.ownedItemIds.length} parça %${bundle.discountPct} indirimli.'
                              : 'Tek tek alımdan %${bundle.discountPct} daha avantajlı set fiyatı.',
                          style: Theme.of(sheetCtx).textTheme.bodySmall,
                        ),
                      ),
                      if (!bundle.allOwned) ...[
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${bundle.remainingPriceCoins} Coin',
                              style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(
                                color: p.muted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            Text(
                              '${bundle.finalPriceCoins} Coin',
                              style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                                color: p.gold,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (!bundle.allOwned && coins < bundle.finalPriceCoins)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Yeterli Link Coin yok (${bundle.finalPriceCoins - coins} Coin daha gerekli).',
                      style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(color: p.error),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: const Text('Kapat'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: bundle.allOwned
                          ? FilledButton(
                              key: const ValueKey('sheet-equip-set-btn'),
                              onPressed: () async {
                                Navigator.pop(sheetCtx);
                                await onEquipSet(bundle);
                              },
                              child: const Text('Seti Kuşan'),
                            )
                          : FilledButton(
                              key: const ValueKey('sheet-buy-set-btn'),
                              onPressed: canBuy
                                  ? () async {
                                      Navigator.pop(sheetCtx);
                                      await onBuyBundle(bundle);
                                    }
                                  : null,
                              child: Text('Seti Tamamla · ${bundle.finalPriceCoins}'),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showStoreCosmeticItemSheet(
  BuildContext context, {
  required String itemType,
  required String itemId,
  required String title,
  required String subtitle,
  required String rarity,
  required int priceCoins,
  int? originalPriceCoins,
  required bool owned,
  required bool equipped,
  bool isPreview = false,
  required bool serverBacked,
  String unlockSource = 'shop',
  int? seasonStep,
  String? seasonLane,
  VoidCallback? onOpenSeasonPass,
  String? parentSetTitle,
  int? parentSetDiscountPct,
  VoidCallback? onOpenParentSet,
  required String displayName,
  required String identitySubtitle,
  required String equippedAvatarId,
  required String equippedFrameId,
  required String equippedVsCardId,
  required String equippedKitId,
  required int coins,
  required Future<void> Function() onBuy,
  required Future<void> Function() onEquip,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final p = PitchColors.of(sheetCtx);
      final dark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final rStyle = MatchdayRarityStyle.fromKey(rarity, p, dark: dark);
      final isSeasonPass = unlockSource == 'season_pass';
      final canBuy =
          serverBacked &&
          !owned &&
          !isPreview &&
          !isSeasonPass &&
          priceCoins > 0 &&
          coins >= priceCoins;

      return SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.85,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.border),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              MatchdayRarityBadge(style: rStyle),
                              Text(
                                cosmeticItemTypeLabel(itemType),
                                style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(color: p.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(title, style: Theme.of(sheetCtx).textTheme.titleLarge),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(subtitle, style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(color: p.muted)),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kapat',
                      onPressed: () => Navigator.pop(sheetCtx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (itemType == 'frame') ...[
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A1410),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: rStyle.borderColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Center(
                      child: CosmeticAvatarFrame(
                        avatarId: equippedAvatarId,
                        frameId: itemId,
                        radius: 46,
                        animateEntrance: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  MatchIdentityCard(
                    compact: true,
                    eyebrow: 'MAÇ KİMLİĞİNDE ÖNİZLEME',
                    displayName: displayName,
                    subtitle: identitySubtitle,
                    avatarId: equippedAvatarId,
                    frameId: itemId,
                    vsCardId: equippedVsCardId,
                    kitId: equippedKitId,
                  ),
                ] else if (itemType == 'stage')
                  MatchdayVictoryStageCard(
                    stageId: itemId,
                    winnerName: displayName,
                    avatarId: equippedAvatarId,
                    frameId: equippedFrameId,
                    kitId: equippedKitId,
                    scoreText: '3 – 1',
                    eyebrow: 'MAÇ SONU SAHNESİ ÖNİZLEME',
                    compact: true,
                  )
                else if (itemType == 'victory')
                  _VictorySheetPreview(
                    victoryId: itemId,
                    displayName: displayName,
                    avatarId: equippedAvatarId,
                    frameId: equippedFrameId,
                  )
                else if (itemType == 'emote')
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A1410),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: rStyle.borderColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MatchdayEmoteArtwork(
                          emote: cosmeticEmoteById(itemId) ?? allCosmeticEmotes.first,
                          size: 72,
                        ),
                        const SizedBox(height: 12),
                        MatchdayEmoteToast(
                          emoteId: itemId,
                          senderName: displayName,
                          isMine: true,
                          seq: 1,
                        ),
                      ],
                    ),
                  )
                else
                  MatchIdentityCard(
                    compact: true,
                    eyebrow: 'MAÇ KİMLİĞİNDE ÖNİZLEME',
                    displayName: displayName,
                    subtitle: identitySubtitle,
                    avatarId: itemType == 'avatar' ? itemId : equippedAvatarId,
                    frameId: equippedFrameId,
                    vsCardId: itemType == 'vs_card' ? itemId : equippedVsCardId,
                    kitId: itemType == 'kit' ? itemId : equippedKitId,
                  ),
                if (parentSetTitle != null && onOpenParentSet != null) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      onOpenParentSet();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: p.accent.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              parentSetDiscountPct != null && parentSetDiscountPct > 0
                                  ? 'Bu parça $parentSetTitle setinde (%$parentSetDiscountPct avantajlı)'
                                  : 'Bu parça $parentSetTitle setinde',
                              style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                                color: p.accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: p.accent),
                        ],
                      ),
                    ),
                  ),
                ],
                if (!owned && isSeasonPass) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: p.goldSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.gold.withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.confirmation_num_outlined, size: 18, color: p.gold),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Sezon Rotası Özel Ödülü',
                                style: Theme.of(sheetCtx).textTheme.labelMedium?.copyWith(
                                  color: p.gold,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Kademe ${seasonStep ?? ''} · ${seasonLane == 'pro' ? 'Pro Yol' : 'Ücretsiz Yol'} ile açılır',
                                style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                                  color: p.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (!owned && !isPreview && !isSeasonPass && priceCoins > 0 && coins < priceCoins)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Yeterli Link Coin yok (${priceCoins - coins} Coin daha gerekli).',
                      style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(color: p.error),
                    ),
                  ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sheetCtx),
                        child: const Text('Vazgeç'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: owned
                          ? FilledButton(
                              key: const ValueKey('sheet-equip-item-btn'),
                              onPressed: (equipped && itemType != 'emote')
                                  ? null
                                  : () async {
                                      Navigator.pop(sheetCtx);
                                      await onEquip();
                                    },
                              child: Text(
                                itemType == 'emote'
                                    ? (equipped ? 'Desteden Çıkar' : 'Desteye Ekle')
                                    : (equipped ? 'Kuşanıldı' : 'Kuşan'),
                              ),
                            )
                          : isPreview
                          ? const FilledButton(
                              key: ValueKey('sheet-preview-item-btn'),
                              onPressed: null,
                              child: Text('Satışa hazırlanıyor'),
                            )
                          : isSeasonPass
                          ? FilledButton.icon(
                              key: const ValueKey('sheet-season-pass-btn'),
                              onPressed: onOpenSeasonPass == null
                                  ? null
                                  : () {
                                      Navigator.pop(sheetCtx);
                                      onOpenSeasonPass();
                                    },
                              icon: const Icon(Icons.confirmation_num_outlined, size: 18),
                              label: const Text("Sezon Rotası'na Git"),
                            )
                          : FilledButton(
                              key: const ValueKey('sheet-buy-item-btn'),
                              onPressed: canBuy
                                  ? () async {
                                      Navigator.pop(sheetCtx);
                                      await onBuy();
                                    }
                                  : null,
                              child: Text(
                                originalPriceCoins != null && originalPriceCoins > priceCoins
                                    ? 'Al · $priceCoins Coin (İndirimli)'
                                    : 'Satın al · $priceCoins Coin',
                              ),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showStoreCrateOddsSheet(
  BuildContext context, {
  required StoreCrateOffer crate,
  required int coins,
  required bool serverBacked,
  required Future<void> Function() onOpenCrate,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      final p = PitchColors.of(sheetCtx);
      final dark = Theme.of(sheetCtx).brightness == Brightness.dark;
      final crateRarity = MatchdayRarityStyle.fromKey(crate.rarity, p, dark: dark);
      final canOpen = serverBacked &&
          (crate.isTactics || crate.unownedCount > 0) &&
          coins >= crate.priceCoins;

      return SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: p.border),
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ŞEFFAF KASA OLASILIKLARI',
                          style: Theme.of(sheetCtx).textTheme.labelSmall?.copyWith(
                            color: crateRarity.badgeFg,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(crate.title, style: Theme.of(sheetCtx).textTheme.titleLarge),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Kapat',
                    onPressed: () => Navigator.pop(sheetCtx),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!crate.isTactics && crate.unownedCount == 0)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.raised,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.success.withValues(alpha: 0.5)),
                  ),
                  child: const Text('Bu kasadaki tüm öğeler zaten dolabında!'),
                )
              else
                for (final tier in crate.tiers) ...[
                  Builder(
                    builder: (_) {
                      final r = MatchdayRarityStyle.fromKey(tier.rarity, p, dark: dark);
                      final pct = (tier.chance * 100).toStringAsFixed(0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: p.raised,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: r.borderColor.withValues(alpha: 0.55)),
                          ),
                          child: Row(
                            children: [
                              MatchdayRarityBadge(style: r),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  crate.isTactics
                                      ? '${tier.count} meta takviye havuzu'
                                      : '${tier.count} öğe kaldı',
                                  style: Theme.of(sheetCtx).textTheme.bodySmall,
                                ),
                              ),
                              Text(
                                '%$pct',
                                style: Theme.of(sheetCtx).textTheme.titleSmall?.copyWith(
                                  color: r.badgeFg,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              const SizedBox(height: 4),
              Text(
                crate.isTactics
                    ? 'Anında açılır: 1 garantili Meta Takviye, 1 maç içi destek ve +25–50 Link Coin verir. Tüm kozmetiklere sahip olsan bile her zaman açılabilir.'
                    : 'Tekrar koruması aktiftir: yalnızca dolabında bulunmayan öğeler çıkar.',
                style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: const Text('Kapat'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const ValueKey('sheet-open-crate-btn'),
                      onPressed: canOpen
                          ? () async {
                              Navigator.pop(sheetCtx);
                              await onOpenCrate();
                            }
                          : null,
                      child: Text(
                        !crate.isTactics && crate.unownedCount == 0
                            ? 'Tamamlandı'
                            : 'Kasayı Aç · ${crate.priceCoins} Coin',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showStoreCrateRevealDialog(
  BuildContext context, {
  required StoreCrateOpenResult result,
  required String avatarForFrame,
  required Future<void> Function(String itemId) onEquip,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      final p = PitchColors.of(dialogCtx);
      final dark = Theme.of(dialogCtx).brightness == Brightness.dark;
      final rStyle = MatchdayRarityStyle.fromKey(result.rewardRarity, p, dark: dark);
      return AlertDialog(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MatchdayRarityBadge(style: rStyle),
            const SizedBox(height: 8),
            Text(result.rewardTitle, textAlign: TextAlign.center),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Builder(
              builder: (ctx) {
                final visual = result.isTacticsCrate
                    ? Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: rStyle.badgeBg,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: rStyle.borderColor.withValues(alpha: 0.7),
                            width: 1.6,
                          ),
                        ),
                        child: Icon(
                          Icons.bolt_rounded,
                          size: 40,
                          color: rStyle.badgeFg,
                        ),
                      )
                    : buildCosmeticItemVisual(
                        itemType: result.rewardItemType,
                        itemId: result.rewardItemId,
                        avatarForFrame: avatarForFrame,
                        size: 76,
                        animateEntrance: true,
                      );
                if (MediaQuery.disableAnimationsOf(ctx)) return visual;
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.78, end: 1.0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (_, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: visual,
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              result.isTacticsCrate
                  ? 'Taktik Kasası anında açıldı! Ödüllerin hesabına eklendi.'
                  : 'Yeni ${cosmeticItemTypeLabel(result.rewardItemType).toLowerCase()} dolabına eklendi.',
              textAlign: TextAlign.center,
              style: Theme.of(dialogCtx).textTheme.bodySmall,
            ),
            if (result.isTacticsCrate &&
                (result.bonusCoins > 0 || result.supportRewardTitle != null)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (result.bonusCoins > 0)
                    Chip(
                      avatar: Icon(Icons.toll_rounded, size: 16, color: p.gold),
                      label: Text('+${result.bonusCoins} Link Coin'),
                    ),
                  if (result.supportRewardTitle != null &&
                      result.supportRewardTitle!.isNotEmpty)
                    Chip(
                      avatar: Icon(Icons.auto_awesome_rounded, size: 16, color: p.accent),
                      label: Text(
                        result.supportOverflowCoins > 0
                            ? '+${result.supportOverflowCoins} Coin (Destek dolu)'
                            : '+1 ${result.supportRewardTitle}',
                      ),
                    ),
                ],
              ),
            ],
            if (result.bonusMetaBoost != null) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (_) {
                  final bonus = result.bonusMetaBoost!;
                  final bStyle = metaBoostRarityStyle(
                    bonus.rarity,
                    p,
                    dark: dark,
                  );
                  return Container(
                    key: const ValueKey('crate-reveal-bonus-boost-badge'),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: bonus.overflow ? p.goldSoft : bStyle.badgeBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: (bonus.overflow ? p.gold : bStyle.borderColor)
                            .withValues(alpha: 0.48),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          bonus.overflow
                              ? Icons.toll_rounded
                              : Icons.bolt_rounded,
                          size: 18,
                          color: bonus.overflow
                              ? (dark ? PitchColors.goldBright : p.gold)
                              : bStyle.badgeFg,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                bonus.overflow
                                    ? "+${bonus.convertedCoins} Link Coin'e dönüştü"
                                    : '+1 Takviye · ${bonus.title}',
                                style: Theme.of(dialogCtx).textTheme.labelMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: bonus.overflow
                                          ? (dark
                                              ? PitchColors.goldBright
                                              : p.gold)
                                          : bStyle.badgeFg,
                                    ),
                              ),
                              if (bonus.overflow && bonus.title.isNotEmpty)
                                Text(
                                  '${bonus.title} stoğu dolu',
                                  style: Theme.of(dialogCtx).textTheme.bodySmall
                                      ?.copyWith(color: p.muted),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
        actions: [
          if (result.isTacticsCrate)
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Tamam'),
            )
          else ...[
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Tamam'),
            ),
            FilledButton(
              key: const ValueKey('crate-reveal-equip-btn'),
              onPressed: () async {
                Navigator.pop(dialogCtx);
                await onEquip(result.rewardItemId);
              },
              child: const Text('Hemen Kuşan'),
            ),
          ],
        ],
      );
    },
  );
}

Future<void> showMatchIdentityPreviewDialog(
  BuildContext context, {
  required String displayName,
  required String subtitle,
  required String avatarId,
  required String frameId,
  required String vsCardId,
  required String kitId,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) {
      final p = PitchColors.of(dialogCtx);
      return AlertDialog(
        title: const Text('Rakiplerin seni böyle görür'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MatchIdentityCard(
                  compact: true,
                  eyebrow: 'SENİN MAÇ KİMLİĞİN',
                  displayName: displayName,
                  subtitle: subtitle,
                  avatarId: avatarId,
                  frameId: frameId,
                  vsCardId: vsCardId,
                  kitId: kitId,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '— VS —',
                    style: Theme.of(dialogCtx).textTheme.labelLarge?.copyWith(
                      color: p.gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const MatchIdentityCard(
                  compact: true,
                  eyebrow: 'ÖRNEK RAKİP',
                  displayName: 'Kaan',
                  subtitle: 'Altın I · 1.295 ELO',
                  avatarId: 'speedster_bolt',
                  frameId: 'frame_gs_tribun',
                  vsCardId: 'vs_gs_tribun',
                  kitId: 'kit_galatasaray',
                ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Kapat'),
          ),
        ],
      );
    },
  );
}

class _VictorySheetPreview extends StatefulWidget {
  final String victoryId;
  final String displayName;
  final String avatarId;
  final String frameId;

  const _VictorySheetPreview({
    required this.victoryId,
    required this.displayName,
    required this.avatarId,
    required this.frameId,
  });

  @override
  State<_VictorySheetPreview> createState() => _VictorySheetPreviewState();
}

class _VictorySheetPreviewState extends State<_VictorySheetPreview> {
  bool _previewAsWin = true;

  @override
  Widget build(BuildContext context) {
    final winnerName = _previewAsWin ? widget.displayName : 'Kaan';
    final avatarId = _previewAsWin ? widget.avatarId : 'speedster_bolt';
    final frameId = _previewAsWin ? widget.frameId : 'frame_gs_tribun';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              key: const ValueKey('victory-preview-win'),
              label: const Text('Sen kazanınca'),
              selected: _previewAsWin,
              onSelected: (_) => setState(() => _previewAsWin = true),
            ),
            ChoiceChip(
              key: const ValueKey('victory-preview-rival'),
              label: const Text('Rakibin ekranında'),
              selected: !_previewAsWin,
              onSelected: (_) => setState(() => _previewAsWin = false),
            ),
            OutlinedButton.icon(
              key: const ValueKey('victory-preview-fullscreen'),
              onPressed: () => showMatchdayVictoryFullscreenPreview(
                context,
                victoryId: widget.victoryId,
                winnerName: winnerName,
                avatarId: avatarId,
                frameId: frameId,
                viewerWon: _previewAsWin,
                scoreLine: '3 – 1',
              ),
              icon: const Icon(Icons.fullscreen_rounded, size: 18),
              label: const Text('Tam ekran'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 292,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: MatchdayVictoryScene(
              victoryId: widget.victoryId,
              winnerName: winnerName,
              avatarId: avatarId,
              frameId: frameId,
              viewerWon: _previewAsWin,
              scoreLine: '3 – 1',
            ),
          ),
        ),
      ],
    );
  }
}
