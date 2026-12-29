import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import '../utils/country_names.dart';
import 'bot_arena.dart';

String _position(dynamic raw) =>
    const {
      'Goalkeeper': 'Kaleci',
      'Defender': 'Defans',
      'Midfield': 'Orta saha',
      'Midfielder': 'Orta saha',
      'Attack': 'Forvet',
      'Forward': 'Forvet',
    }['$raw'] ??
    '';

/// "Portekiz · Forvet" for a catalog player; empty when the catalog has neither.
String playerMeta(Map<dynamic, dynamic> player) {
  final raw = '${player['country'] ?? ''}'.trim();
  final country = raw.isEmpty ? '' : countryNameTr(raw);
  return [
    country,
    _position(player['position']),
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// One player of a Higher or Lower pair: portrait or initials, name and value.
class VersusCard extends StatelessWidget {
  const VersusCard({
    super.key,
    required this.player,
    required this.color,
    this.value,
    this.caption,
    this.footer,
  });
  final Map<dynamic, dynamic> player;
  final Color color;

  /// Null while the value is still hidden.
  final String? value;
  final String? caption;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final name = '${player['name'] ?? 'Oyuncu'}';
    final meta = playerMeta(player);
    final radius = BorderRadius.circular(20);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: dark
            ? PitchColors.vipGlass.withValues(alpha: 0.90)
            : p.surface.withValues(alpha: 0.96),
        border: Border.all(
          color: color.withValues(alpha: dark ? 0.52 : 0.40),
          width: 1.35,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.34 : 0.06),
            blurRadius: dark ? 18 : 12,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: color.withValues(alpha: dark ? 0.18 : 0.09),
            blurRadius: 20,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.45, 1.0],
                      colors: [
                        color.withValues(alpha: dark ? 0.18 : 0.12),
                        Colors.transparent,
                        Colors.black.withValues(alpha: dark ? 0.16 : 0.02),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 1.5,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        color.withValues(alpha: dark ? 0.85 : 0.55),
                        Colors.white.withValues(alpha: dark ? 0.48 : 0.65),
                        color.withValues(alpha: dark ? 0.85 : 0.55),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: Column(
                  children: [
                    ArenaPlayerAvatar(
                      id: player['playerId'],
                      name: name,
                      size: 84,
                      ring: color,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      value ?? '?',
                      textAlign: TextAlign.center,
                      style: text.displaySmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (caption != null)
                      Text(
                        caption!,
                        textAlign: TextAlign.center,
                        style: text.labelMedium?.copyWith(color: p.muted),
                      ),
                    if (footer != null) ...[const SizedBox(height: 14), footer!],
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

/// The round "VEYA" badge between the two players.
class VersusBadge extends StatelessWidget {
  const VersusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 52,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            height: 1.4,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  PitchColors.goldBright.withValues(alpha: dark ? 0.55 : 0.35),
                  p.accent.withValues(alpha: dark ? 0.65 : 0.40),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.25, 0.75, 1.0],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
            decoration: BoxDecoration(
              color: dark
                  ? PitchColors.vipGlass.withValues(alpha: 0.94)
                  : p.surface,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: Arena.lime.withValues(alpha: dark ? 0.78 : 0.65),
                width: 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: Arena.lime.withValues(alpha: dark ? 0.32 : 0.16),
                  blurRadius: 14,
                ),
              ],
            ),
            child: Text(
              'VEYA',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: dark ? Arena.lime : p.limeInk,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A selectable statistic in the setup list.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeTone = dark ? Arena.lime : p.limeInk;
    final ink = selected ? activeTone : p.muted;
    final fill = selected
        ? (dark
              ? Color.alphaBlend(
                  Arena.lime.withValues(alpha: 0.16),
                  PitchColors.vipGlass.withValues(alpha: 0.92),
                )
              : p.limeTint)
        : (dark ? p.glass : p.surface);
    return Semantics(
      button: true,
      selected: selected,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: selected && dark
              ? [
                  BoxShadow(
                    color: Arena.lime.withValues(alpha: 0.18),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected
                  ? activeTone
                  : (dark
                        ? Colors.white.withValues(alpha: 0.12)
                        : p.border),
              width: selected ? 1.6 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: selected ? p.text : null,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 18,
                      color: activeTone,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
