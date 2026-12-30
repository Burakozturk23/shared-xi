import 'package:flutter/material.dart';

import '../models/ranked_tier.dart';
import '../services/profile_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'brand_mark.dart';
import 'hub_ui.dart';

/// ELO-based Matchday league crest tier shown in the Top Game HUD.
@immutable
class MatchdayLeagueTier {
  const MatchdayLeagueTier({
    required this.label,
    required this.color,
    required this.progress,
    required this.icon,
  });

  final String label;
  final Color color;
  final double progress;
  final IconData icon;

  factory MatchdayLeagueTier.fromElo(int elo, PitchColors p) {
    final tier = RankedTier.fromElo(elo);
    final progress = tier.maxElo == null
        ? 1.0
        : ((elo - tier.minElo) / (tier.maxElo! - tier.minElo + 1)).clamp(
            0.08,
            1.0,
          );
    return switch (tier) {
      RankedTier.bronze => MatchdayLeagueTier(
        label: 'BRONZ',
        color: const Color(0xFFCD8B4F),
        progress: progress,
        icon: Icons.shield_rounded,
      ),
      RankedTier.silver => MatchdayLeagueTier(
        label: 'GÜMÜŞ',
        color: const Color(0xFFC0D0D8),
        progress: progress,
        icon: Icons.shield_rounded,
      ),
      RankedTier.gold => MatchdayLeagueTier(
        label: 'ALTIN',
        color: p.gold,
        progress: progress,
        icon: Icons.emoji_events_rounded,
      ),
      RankedTier.platinum => MatchdayLeagueTier(
        label: 'PLATİN',
        color: p.accent,
        progress: progress,
        icon: Icons.workspace_premium_rounded,
      ),
      RankedTier.diamond => MatchdayLeagueTier(
        label: 'ELMAS',
        color: const Color(0xFF63D2FF),
        progress: progress,
        icon: Icons.diamond_outlined,
      ),
      RankedTier.master => MatchdayLeagueTier(
        label: 'USTA',
        color: const Color(0xFFA78BFA),
        progress: progress,
        icon: Icons.military_tech_rounded,
      ),
      RankedTier.legend => const MatchdayLeagueTier(
        label: 'EFSANE',
        color: PitchColors.lime,
        progress: 1.0,
        icon: Icons.auto_awesome_rounded,
      ),
    };
  }
}

/// Persistent top Game HUD combining ELO league crest (when linked) or brand
/// header (when guest/offline) with stacked Coin/Energy capsules.
class MatchdayTopHud extends StatelessWidget {
  const MatchdayTopHud({
    super.key,
    required this.tabSubtitle,
    required this.economy,
    this.profile,
    this.onProfileTap,
  });

  final String tabSubtitle;
  final Widget economy;
  final UserProfile? profile;
  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeProfile = profile;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final wideEconomyRow = screenWidth >= 360 && textScale <= 1.25;

    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: onProfileTap != null,
            label: activeProfile == null
                ? 'LINKBALL · $tabSubtitle'
                : '${activeProfile.displayName}, ${groupedNumber(activeProfile.elo)} ELO',
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onProfileTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: dark
                      ? PitchColors.vipGlassSurface.withValues(alpha: 0.84)
                      : p.glass,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.35, 1.0],
                    colors: [
                      Colors.white.withValues(alpha: dark ? 0.09 : 0.38),
                      Colors.transparent,
                      Colors.black.withValues(alpha: dark ? 0.16 : 0.03),
                    ],
                  ),
                  border: Border.all(
                    color: activeProfile != null
                        ? p.gold.withValues(alpha: dark ? 0.42 : 0.30)
                        : Colors.white.withValues(alpha: dark ? 0.14 : 0.0) ==
                                Colors.transparent
                            ? p.border
                            : p.border.withValues(alpha: 0.90),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.34 : 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: activeProfile != null
                    ? _LinkedHudIdentity(
                        profile: activeProfile,
                        p: p,
                        dark: dark,
                      )
                    : _GuestHudIdentity(
                        tabSubtitle: tabSubtitle,
                        p: p,
                        dark: dark,
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wideEconomyRow ? 168 : 124),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: economy,
          ),
        ),
      ],
    );
  }
}

class _LinkedHudIdentity extends StatelessWidget {
  const _LinkedHudIdentity({
    required this.profile,
    required this.p,
    required this.dark,
  });

  final UserProfile profile;
  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final tier = MatchdayLeagueTier.fromElo(profile.elo, p);
    return Row(
      children: [
        _LeagueMedallion(tier: tier, p: p, dark: dark),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Satoshi',
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  height: 1.15,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${groupedNumber(profile.elo)} ELO',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: p.gold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      tier.label,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: tier.color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 4,
                  width: double.infinity,
                  color: p.raised,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: tier.progress,
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [PitchColors.lime, PitchColors.goldBright],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GuestHudIdentity extends StatelessWidget {
  const _GuestHudIdentity({
    required this.tabSubtitle,
    required this.p,
    required this.dark,
  });

  final String tabSubtitle;
  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: PitchColors.onAction,
            border: Border.all(
              color: p.gold.withValues(alpha: dark ? 0.55 : 0.45),
              width: 1.2,
            ),
          ),
          alignment: Alignment.center,
          child: const ClipOval(child: BrandMark(size: 34)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'LINKBALL',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Satoshi',
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  height: 1.15,
                  letterSpacing: 0.6,
                  color: p.text,
                ),
              ),
              Text(
                tabSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hubCaps(context, color: p.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LeagueMedallion extends StatelessWidget {
  const _LeagueMedallion({
    required this.tier,
    required this.p,
    required this.dark,
  });

  final MatchdayLeagueTier tier;
  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  tier.color.withValues(alpha: dark ? 0.36 : 0.22),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Image.asset(
              kArenaJeHudCrestAsset,
              width: 34,
              height: 34,
              cacheWidth: 128,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      tier.color.withValues(alpha: dark ? 0.30 : 0.18),
                      p.raised,
                    ],
                  ),
                  border: Border.all(
                    color: tier.color.withValues(alpha: 0.75),
                    width: 1.3,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(tier.icon, size: 19, color: tier.color),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 44),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF0D171E).withValues(alpha: 0.92)
                      : p.surface.withValues(alpha: 0.96),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: tier.color.withValues(alpha: dark ? 0.75 : 0.65),
                    width: 0.8,
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tier.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Satoshi',
                      fontSize: 7.5,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                      color: dark ? tier.color : p.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Golden frosted daily reward / progression quick button for the top right HUD.
class MatchdayGiftAction extends StatelessWidget {
  const MatchdayGiftAction({
    super.key,
    required this.onPressed,
    this.hasBadge = false,
    this.tooltip = 'Günlük Ödüller',
  });

  final VoidCallback onPressed;
  final bool hasBadge;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPressed,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: p.gold.withValues(alpha: dark ? 0.28 : 0.16),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Image.asset(
                    kArenaJeHudGiftAsset,
                    width: 38,
                    height: 38,
                    cacheWidth: 128,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: dark ? p.goldSoft : p.glass,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: p.gold.withValues(alpha: 0.55),
                          width: 1.2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.card_giftcard_rounded,
                        size: 21,
                        color: p.gold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (hasBadge)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.error,
                    border: Border.all(color: p.background, width: 1.4),
                    boxShadow: [
                      BoxShadow(
                        color: p.error.withValues(alpha: 0.6),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
