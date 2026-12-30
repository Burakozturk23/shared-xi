import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'hub_ui.dart';

/// Bot game entry. The compact variant is a list or grid tile; [featured]
/// renders the full-width hero with an explicit play action.
class BotModeCard extends StatelessWidget {
  const BotModeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tags,
    required this.onTap,
    this.badge,
    this.assetPath,
    this.featured = false,
    this.fillHeight = false,
    this.accentFooter = true,
  });

  final String title, subtitle;
  final IconData icon;
  final List<String> tags;
  final VoidCallback onTap;

  /// Small caps label in the top-right corner ("DÜELLO").
  final String? badge;

  /// Optional 3D WebP emblem from `assets/arena_je/`.
  final String? assetPath;
  final bool featured;

  /// Pushes the footer to the bottom when the tile sits in an equal-height row.
  final bool fillHeight;

  /// Cyan footer when true, lime otherwise.
  final bool accentFooter;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final type = Theme.of(context).textTheme;
    final dividerColor = dark
        ? Colors.white.withValues(alpha: 0.10)
        : p.border;

    Widget buildEmblem({required double size, required Color accent}) {
      final fallback = HubIconBox(icon, size: size, color: accent);
      if (assetPath == null) return fallback;
      return ArenaJeEmblemBadge(
        assetPath: assetPath!,
        size: size,
        accent: accent,
        fallback: Icon(icon, size: size * 0.5, color: accent),
      );
    }

    if (featured) {
      return Semantics(
        button: true,
        child: MatchdayVipPanel(
          onTap: onTap,
          accentColor: p.accent,
          borderRadius: 22,
          padding: const EdgeInsets.all(16),
          topHighlightColors: [
            Colors.transparent,
            PitchColors.goldBright.withValues(alpha: dark ? 0.72 : 0.42),
            p.accent.withValues(alpha: dark ? 0.78 : 0.48),
            Colors.transparent,
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(
                    child: HubPill(
                      'ÖNE ÇIKAN',
                      color: dark ? PitchColors.lime : p.limeInk,
                      background: p.limeTint,
                      dot: true,
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: HubPill(
                          badge!,
                          color: p.accent,
                          background: p.tint,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  buildEmblem(size: 58, accent: p.accent),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: type.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: type.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: dividerColor),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tags.join(' · '),
                      style: type.labelMedium?.copyWith(color: p.text),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: HubCompactAction(
                      label: 'Hemen Oyna',
                      icon: Icons.play_arrow_rounded,
                      onPressed: onTap,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final footer = accentFooter
        ? p.accent
        : (dark ? PitchColors.lime : p.limeInk);
    return Semantics(
      button: true,
      child: MatchdayVipPanel(
        onTap: onTap,
        accentColor: footer,
        borderRadius: 20,
        padding: const EdgeInsets.all(15),
        topHighlightColors: [
          Colors.transparent,
          PitchColors.goldBright.withValues(alpha: dark ? 0.50 : 0.28),
          footer.withValues(alpha: dark ? 0.65 : 0.36),
          Colors.transparent,
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                buildEmblem(size: 48, accent: footer),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: badge == null
                        ? null
                        : HubPill(badge!, color: p.accent, background: p.tint),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: type.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: type.bodySmall?.copyWith(color: p.muted)),
            if (fillHeight) const Spacer(),
            const SizedBox(height: 12),
            Divider(height: 1, color: dividerColor),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    tags.isEmpty ? 'Kuralları gör' : tags.first,
                    style: type.labelMedium?.copyWith(
                      color: footer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: footer, size: 20),
              ],
            ),
            if (tags.length > 1) ...[
              const SizedBox(height: 4),
              Text(
                tags.skip(1).join(' · '),
                style: type.labelSmall?.copyWith(color: p.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
