import 'package:flutter/material.dart';

import '../models/store_models.dart';
import '../theme/ortak_saha_theme.dart';

/// Four-tier Matchday item & crate rarity classification.
enum MatchdayRarity { standard, rare, epic, legendary }

/// Resolved palette tokens for a [MatchdayRarity] tier in dark or light mode.
@immutable
class MatchdayRarityStyle {
  const MatchdayRarityStyle({
    required this.rarity,
    required this.label,
    required this.borderColor,
    required this.glowColor,
    required this.badgeBg,
    required this.badgeFg,
    required this.crownGradient,
  });

  final MatchdayRarity rarity;
  final String label;
  final Color borderColor;
  final Color glowColor;
  final Color badgeBg;
  final Color badgeFg;
  final List<Color> crownGradient;

  factory MatchdayRarityStyle.standard(
    PitchColors p, {
    required bool dark,
  }) => MatchdayRarityStyle(
    rarity: MatchdayRarity.standard,
    label: 'STANDART',
    borderColor: p.border,
    glowColor: p.muted,
    badgeBg: p.raised,
    badgeFg: p.muted,
    crownGradient: [
      p.border.withValues(alpha: dark ? 0.65 : 0.75),
      p.muted.withValues(alpha: dark ? 0.35 : 0.45),
    ],
  );

  factory MatchdayRarityStyle.rare(PitchColors p, {required bool dark}) =>
      MatchdayRarityStyle(
        rarity: MatchdayRarity.rare,
        label: 'NADİR',
        borderColor: p.accent,
        glowColor: p.accent,
        badgeBg: p.tint,
        badgeFg: p.accent,
        crownGradient: [
          p.accent,
          Color.lerp(p.accent, p.success, 0.35) ?? p.accent,
        ],
      );

  factory MatchdayRarityStyle.epic(PitchColors p, {required bool dark}) {
    final violet = dark ? const Color(0xFFB388FF) : const Color(0xFF6B3FA0);
    return MatchdayRarityStyle(
      rarity: MatchdayRarity.epic,
      label: 'EPİK',
      borderColor: violet,
      glowColor: violet,
      badgeBg: violet.withValues(alpha: dark ? 0.18 : 0.12),
      badgeFg: dark ? const Color(0xFFD6BCFF) : violet,
      crownGradient: [violet, p.accent],
    );
  }

  factory MatchdayRarityStyle.legendary(PitchColors p, {required bool dark}) {
    final crownTop = dark ? PitchColors.goldBright : p.gold;
    return MatchdayRarityStyle(
      rarity: MatchdayRarity.legendary,
      label: 'EFSANEVİ',
      borderColor: crownTop,
      glowColor: p.gold,
      badgeBg: p.goldSoft,
      badgeFg: dark ? PitchColors.goldBright : p.gold,
      crownGradient: [PitchColors.goldBright, p.gold],
    );
  }

  /// Derives rarity deterministically from real server/catalog offer metadata.
  factory MatchdayRarityStyle.forStoreOffer(
    StoreOffer offer,
    PitchColors p, {
    required bool dark,
  }) {
    if (offer.isPreview) {
      return MatchdayRarityStyle.standard(p, dark: dark);
    }
    if (offer.itemType == 'avatar') {
      if (offer.priceCoins >= 450) {
        return MatchdayRarityStyle.legendary(p, dark: dark);
      }
      if (offer.priceCoins >= 250) {
        return MatchdayRarityStyle.epic(p, dark: dark);
      }
      if (offer.priceCoins >= 150) {
        return MatchdayRarityStyle.rare(p, dark: dark);
      }
      return MatchdayRarityStyle.standard(p, dark: dark);
    }
    if (offer.itemType == 'kit') {
      if (offer.priceCoins >= 350) {
        return MatchdayRarityStyle.legendary(p, dark: dark);
      }
      if (offer.priceCoins >= 200) {
        return MatchdayRarityStyle.epic(p, dark: dark);
      }
      if (offer.priceCoins >= 100) {
        return MatchdayRarityStyle.rare(p, dark: dark);
      }
      return MatchdayRarityStyle.standard(p, dark: dark);
    }
    if (offer.itemType == 'boost') {
      if (offer.units > 1 && offer.boostCategory == 'Güçlü') {
        return MatchdayRarityStyle.legendary(p, dark: dark);
      }
      if (offer.units > 1 || offer.boostCategory == 'Güçlü') {
        return MatchdayRarityStyle.epic(p, dark: dark);
      }
      if (offer.boostCategory == 'Taktiksel') {
        return MatchdayRarityStyle.rare(p, dark: dark);
      }
      return MatchdayRarityStyle.standard(p, dark: dark);
    }
    return MatchdayRarityStyle.standard(p, dark: dark);
  }

  /// Resolves rarity badge/card styling directly from a canonical tier string.
  factory MatchdayRarityStyle.fromKey(
    String key,
    PitchColors p, {
    required bool dark,
  }) => switch (key.toLowerCase()) {
    'legendary' || 'efsane' || 'efsanevi' => MatchdayRarityStyle.legendary(p, dark: dark),
    'epic' || 'epik' => MatchdayRarityStyle.epic(p, dark: dark),
    'rare' || 'nadir' => MatchdayRarityStyle.rare(p, dark: dark),
    _ => MatchdayRarityStyle.standard(p, dark: dark),
  };
}

/// Beveled frosted-glass card with metallic crown rim and tier spotlight.
class MatchdayRarityCard extends StatelessWidget {
  const MatchdayRarityCard({
    super.key,
    required this.child,
    required this.style,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 20,
    this.onTap,
  });

  final Widget child;
  final MatchdayRarityStyle style;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final highlighted =
        style.rarity == MatchdayRarity.epic ||
        style.rarity == MatchdayRarity.legendary;

    final borderAlpha = switch (style.rarity) {
      MatchdayRarity.standard => dark ? 0.55 : 0.45,
      MatchdayRarity.rare => dark ? 0.62 : 0.42,
      MatchdayRarity.epic || MatchdayRarity.legendary => dark ? 0.72 : 0.48,
    };

    final glowAlpha = switch (style.rarity) {
      MatchdayRarity.standard => dark ? 0.05 : 0.03,
      MatchdayRarity.rare => dark ? 0.14 : 0.07,
      MatchdayRarity.epic => dark ? 0.20 : 0.10,
      MatchdayRarity.legendary => dark ? 0.24 : 0.12,
    };

    final shadows = <BoxShadow>[
      if (highlighted)
        BoxShadow(
          color: style.glowColor.withValues(alpha: dark ? 0.22 : 0.12),
          blurRadius: style.rarity == MatchdayRarity.legendary ? 22 : 16,
          offset: const Offset(0, 7),
        )
      else
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.28 : 0.05),
          blurRadius: dark ? 14 : 10,
          offset: const Offset(0, 5),
        ),
    ];

    final content = Stack(
      children: [
        // Subtle top spotlight wash matching rarity color.
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -1.05),
                  radius: 1.15,
                  colors: [
                    style.glowColor.withValues(alpha: glowAlpha),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Metallic 3px top crown bar.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 3,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: style.crownGradient),
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: dark
            ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
            : p.surface.withValues(alpha: 0.95),
        border: Border.all(
          color: style.borderColor.withValues(alpha: borderAlpha),
          width: 1.35,
        ),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: onTap == null
            ? content
            : Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: radius,
                  onTap: onTap,
                  child: content,
                ),
              ),
      ),
    );
  }
}

/// Compact uppercase stadium pill displaying the item's rarity tier.
class MatchdayRarityBadge extends StatelessWidget {
  const MatchdayRarityBadge({super.key, required this.style});

  final MatchdayRarityStyle style;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final showGem =
        style.rarity == MatchdayRarity.epic ||
        style.rarity == MatchdayRarity.legendary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: style.badgeBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: style.borderColor.withValues(alpha: dark ? 0.50 : 0.35),
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showGem) ...[
            Icon(
              style.rarity == MatchdayRarity.legendary
                  ? Icons.auto_awesome_rounded
                  : Icons.diamond_rounded,
              size: 11,
              color: style.badgeFg,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            style.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: style.badgeFg,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.55,
            ),
          ),
        ],
      ),
    );
  }
}
