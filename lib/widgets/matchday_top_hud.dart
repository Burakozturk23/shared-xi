import 'package:flutter/material.dart';

import '../services/profile_service.dart';
import '../theme/ortak_saha_theme.dart';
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
    if (elo < 1050) {
      return MatchdayLeagueTier(
        label: 'BRONZ',
        color: const Color(0xFFCD8B4F),
        progress: ((elo - 800) / 250).clamp(0.08, 1.0),
        icon: Icons.shield_rounded,
      );
    }
    if (elo < 1200) {
      return MatchdayLeagueTier(
        label: 'GÜMÜŞ',
        color: const Color(0xFFC0D0D8),
        progress: ((elo - 1050) / 150).clamp(0.08, 1.0),
        icon: Icons.shield_rounded,
      );
    }
    if (elo < 1400) {
      return MatchdayLeagueTier(
        label: 'ALTIN',
        color: p.gold,
        progress: ((elo - 1200) / 200).clamp(0.08, 1.0),
        icon: Icons.emoji_events_rounded,
      );
    }
    if (elo < 1600) {
      return MatchdayLeagueTier(
        label: 'PLATİN',
        color: p.accent,
        progress: ((elo - 1400) / 200).clamp(0.08, 1.0),
        icon: Icons.workspace_premium_rounded,
      );
    }
    return const MatchdayLeagueTier(
      label: 'ŞAMPİYON',
      color: PitchColors.lime,
      progress: 1.0,
      icon: Icons.military_tech_rounded,
    );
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
                  color: p.glass,
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: const [0.0, 0.5, 1.0],
                    colors: [
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.08 : 0.05,
                      ),
                      Colors.transparent,
                      p.accent.withValues(alpha: dark ? 0.07 : 0.04),
                    ],
                  ),
                  border: Border.all(
                    color: activeProfile != null
                        ? p.gold.withValues(alpha: dark ? 0.36 : 0.28)
                        : p.border,
                  ),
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
          constraints: const BoxConstraints(maxWidth: 132),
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
                          colors: [PitchColors.lime, PitchColors.limeDeep],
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
    return Container(
      width: 40,
      height: 42,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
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
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: tier.color.withValues(alpha: dark ? 0.22 : 0.10),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(tier.icon, size: 20, color: tier.color),
          Container(
            margin: const EdgeInsets.only(top: 1),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: tier.color.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              tier.label.length > 5 ? tier.label.substring(0, 4) : tier.label,
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 7.5,
                fontWeight: FontWeight.w900,
                height: 1.0,
                color: p.text,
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
              color: dark ? p.goldSoft : p.glass,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: p.gold.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onPressed,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    Icons.card_giftcard_rounded,
                    size: 21,
                    color: p.gold,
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
