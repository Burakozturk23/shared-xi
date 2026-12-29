import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'stadium_backdrop.dart';

/// Frosted-glass Matchday promotional modal shell with an optional top-overflowing
/// crest or ribbon badge, scrollable content body, and optional pinned footer.
class MatchdayPromoDialog extends StatelessWidget {
  const MatchdayPromoDialog({
    super.key,
    this.title,
    this.subtitle,
    this.ribbonLabel,
    this.heroIcon,
    this.heroAsset,
    this.accentColor,
    this.topTrailing,
    this.showCloseButton = true,
    this.onClose,
    this.footer,
    required this.child,
  });

  final String? title;
  final String? subtitle;
  final String? ribbonLabel;
  final IconData? heroIcon;
  final String? heroAsset;
  final Color? accentColor;
  final Widget? topTrailing;
  final bool showCloseButton;
  final VoidCallback? onClose;
  final Widget? footer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final accent = accentColor ?? p.gold;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final hasBadge = heroAsset != null || heroIcon != null || ribbonLabel != null;
    final badgeTopOffset = hasBadge ? 24.0 : 0.0;
    final modalBackground = dark
        ? PitchColors.vipGlassSurface.withValues(alpha: 0.94)
        : p.surface.withValues(alpha: 0.98);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 400,
          maxHeight: screenHeight * 0.88,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Padding(
              padding: EdgeInsets.only(top: badgeTopOffset),
              child: MatchdayGlassCard(
                borderRadius: 24,
                padding: EdgeInsets.zero,
                backgroundColor: modalBackground,
                borderColor: accent.withValues(alpha: dark ? 0.56 : 0.36),
                glowColor: accent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: 2.5,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            PitchColors.goldBright.withValues(
                              alpha: dark ? 0.92 : 0.72,
                            ),
                            PitchColors.lime.withValues(
                              alpha: dark ? 0.82 : 0.65,
                            ),
                            p.accent.withValues(alpha: dark ? 0.92 : 0.72),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            accent.withValues(alpha: dark ? 0.20 : 0.11),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        12,
                        hasBadge ? 14 : 10,
                        12,
                        0,
                      ),
                      child: Row(
                        children: [
                          if (topTrailing != null)
                            Flexible(child: topTrailing!)
                          else
                            const SizedBox(width: 40),
                          const Spacer(),
                          if (showCloseButton)
                            _CloseCircleButton(
                              onPressed:
                                  onClose ?? () => Navigator.of(context).maybePop(),
                            )
                          else
                            const SizedBox(width: 40, height: 36),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          hasBadge ? 6 : 2,
                          16,
                          16,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (title != null)
                              Text(
                                title!,
                                textAlign: TextAlign.center,
                                style: text.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: p.text,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            if (subtitle != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                subtitle!,
                                textAlign: TextAlign.center,
                                style: text.bodyMedium?.copyWith(
                                  color: p.muted,
                                ),
                              ),
                            ],
                            if (title != null || subtitle != null)
                              const SizedBox(height: 14),
                            child,
                          ],
                        ),
                      ),
                    ),
                    if (footer != null)
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: p.border.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                        child: footer!,
                      ),
                  ],
                ),
              ),
            ),
            if (hasBadge)
              Positioned(
                top: 0,
                child: IgnorePointer(
                  child: _TopCrestBadge(
                    icon: heroIcon,
                    assetPath: heroAsset,
                    ribbonLabel: ribbonLabel,
                    accent: accent,
                    dark: dark,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CloseCircleButton extends StatelessWidget {
  const _CloseCircleButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: p.error.withValues(alpha: dark ? 0.90 : 0.94),
      shape: CircleBorder(
        side: BorderSide(
          color: Colors.white.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      elevation: 2,
      child: InkWell(
        key: const ValueKey('promo-dialog-close'),
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: const SizedBox(
          width: 38,
          height: 38,
          child: Tooltip(
            message: 'Kapat',
            child: Icon(
              Icons.close_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _TopCrestBadge extends StatelessWidget {
  const _TopCrestBadge({
    required this.icon,
    required this.assetPath,
    required this.ribbonLabel,
    required this.accent,
    required this.dark,
  });

  final IconData? icon;
  final String? assetPath;
  final String? ribbonLabel;
  final Color accent;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    if ((assetPath != null || icon != null) && ribbonLabel == null) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [const Color(0xFF1E323C), const Color(0xFF0E1A21)]
                : [PitchColors.goldBright, const Color(0xFFD99A1E)],
          ),
          border: Border.all(
            color: dark ? PitchColors.goldBright.withValues(alpha: 0.85) : Colors.white,
            width: 2.2,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.40),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: assetPath != null
              ? Image.asset(
                  assetPath!,
                  width: 32,
                  height: 32,
                  cacheWidth: 128,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Icon(
                    icon ?? Icons.card_giftcard_rounded,
                    size: 24,
                    color: dark ? PitchColors.goldBright : PitchColors.onAction,
                  ),
                )
              : Icon(
                  icon,
                  size: 24,
                  color: dark ? PitchColors.goldBright : PitchColors.onAction,
                ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            PitchColors.goldBright,
            dark ? p.gold : const Color(0xFFD99A1E),
          ],
        ),
        border: Border.all(
          color: dark ? p.stadiumTop : Colors.white,
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.38),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: PitchColors.onAction),
            const SizedBox(width: 6),
          ],
          if (ribbonLabel != null)
            Text(
              ribbonLabel!,
              style: const TextStyle(
                fontFamily: 'Satoshi',
                fontWeight: FontWeight.w900,
                fontSize: 13,
                letterSpacing: 0.8,
                color: PitchColors.onAction,
              ),
            ),
        ],
      ),
    );
  }
}
