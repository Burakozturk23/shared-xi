import 'dart:async';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../screens/sign_in_page.dart';
import '../screens/store_page.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'energy_sheet.dart';
import 'pitch_ui.dart';

/// Midnight Pitch hub building blocks shared by the four shell tabs.

/// Groups thousands with dots, as Turkish copy does: 1450 -> 1.450.
String groupedNumber(int value) {
  final digits = value.abs().toString();
  final out = StringBuffer(value < 0 ? '-' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Turkish-aware uppercase: i -> İ and ı -> I ("Liste" -> "LİSTE").
String upperTr(String value) =>
    value.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// Warm amber for story, streak and reward accents; darker on light theme
/// so it keeps text contrast.
Color hubAmber(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFB64A)
    : const Color(0xFF8A5A00);

/// Uppercase micro label (Inter 12 SemiBold, +0.05em tracking).
TextStyle? hubCaps(BuildContext context, {Color? color}) =>
    Theme.of(context).textTheme.labelMedium?.copyWith(
      color: color ?? PitchColors.of(context).muted,
      letterSpacing: .6,
      height: 1.3,
    );

/// Large Satoshi metric used for coins, energy and profile stats.
TextStyle? hubMetric(BuildContext context, {Color? color}) =>
    Theme.of(context).textTheme.headlineSmall?.copyWith(
      fontSize: 28,
      height: 32 / 28,
      fontWeight: FontWeight.w800,
      color: color,
    );

class HubPill extends StatelessWidget {
  const HubPill(
    this.label, {
    super.key,
    required this.color,
    required this.background,
    this.icon,
    this.dot = false,
  });
  final String label;
  final Color color, background;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark
        ? Color.alphaBlend(
            background.withValues(alpha: 0.42),
            const Color(0xFF152530).withValues(alpha: 0.82),
          )
        : background;
    return Container(
      constraints: const BoxConstraints(minHeight: 26),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: color.withValues(alpha: dark ? 0.36 : 0.24),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: dark
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.65),
                          blurRadius: 6,
                        ),
                      ]
                    : null,
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: hubCaps(context, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class HubIconBox extends StatelessWidget {
  const HubIconBox(
    this.icon, {
    super.key,
    this.color,
    this.size = 48,
    this.background,
  });
  final IconData icon;
  final Color? color, background;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = color ?? p.accent;
    final radius = BorderRadius.circular(size * .29);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dark
            ? Color.alphaBlend(
                (background ?? tone.withValues(alpha: 0.10)).withValues(
                  alpha: 0.45,
                ),
                const Color(0xFF12212B).withValues(alpha: 0.88),
              )
            : (background ?? p.raised),
        borderRadius: radius,
        gradient: RadialGradient(
          center: const Alignment(0, -0.35),
          radius: 0.95,
          colors: [
            tone.withValues(alpha: dark ? 0.24 : 0.14),
            Colors.transparent,
          ],
        ),
        border: Border.all(
          color: tone.withValues(alpha: dark ? 0.36 : 0.26),
          width: 1.05,
        ),
        boxShadow: dark
            ? [
                BoxShadow(
                  color: tone.withValues(alpha: 0.14),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (dark)
            Positioned(
              left: 4,
              right: 4,
              top: 0,
              height: 1.2,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Colors.white.withValues(alpha: 0.34),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Icon(icon, size: size / 2, color: tone),
        ],
      ),
    );
  }
}

/// Section heading with an optional leading icon and trailing note or link.
class HubSectionHeader extends StatelessWidget {
  const HubSectionHeader(
    this.title, {
    super.key,
    this.icon,
    this.iconColor,
    this.trailing,
  });
  final String title;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 22,
            color: iconColor ?? PitchColors.of(context).accent,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    ),
  );
}

/// Muted trailing note for section headers ("Toplam 23 Mod").
class HubNote extends StatelessWidget {
  const HubNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.labelMedium,
    textAlign: TextAlign.end,
  );
}

/// Hero atmosphere: Option D VIP smoky glass surface with thin top sheen
/// and an optional [accent] (e.g. [hubAmber] for stories) glow.
class HubHeroCard extends StatelessWidget {
  const HubHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.accent,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = accent ?? p.accent;
    final baseGlass = dark
        ? const Color(0xFF0E1B24).withValues(alpha: 0.88)
        : p.surface.withValues(alpha: 0.95);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: baseGlass,
        border: Border.all(
          color: tone.withValues(alpha: dark ? 0.48 : 0.34),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : tone).withValues(
              alpha: dark ? 0.36 : 0.08,
            ),
            blurRadius: dark ? 22 : 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.85, -0.95),
                          radius: 1.25,
                          colors: [
                            tone.withValues(alpha: dark ? 0.22 : 0.11),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.0, 0.35, 1.0],
                          colors: [
                            Colors.white.withValues(alpha: dark ? 0.08 : 0.35),
                            Colors.transparent,
                            Colors.black.withValues(alpha: dark ? 0.18 : 0.02),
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
                  height: 1.6,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            tone.withValues(alpha: dark ? 0.85 : 0.50),
                            Colors.white.withValues(alpha: dark ? 0.55 : 0.60),
                            tone.withValues(alpha: dark ? 0.85 : 0.50),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(padding: padding, child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lightweight Option D VIP smoky glass panel without BackdropFilter (60 FPS).
class MatchdayVipPanel extends StatelessWidget {
  const MatchdayVipPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 18,
    this.accentColor,
    this.topHighlightColors,
    this.topHighlightStops,
    this.highlighted = false,
    this.showSpecular = true,
    this.fillColor,
    this.borderColor,
    this.borderWidth,
    this.radialCenter = const Alignment(0.0, -1.1),
    this.radialRadius = 1.2,
    this.radialAlpha,
    this.showRadialGlow,
    this.glowShadow = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? accentColor;
  final List<Color>? topHighlightColors;
  final List<double>? topHighlightStops;
  final bool highlighted;
  final bool showSpecular;
  final Color? fillColor;
  final Color? borderColor;
  final double? borderWidth;
  final AlignmentGeometry radialCenter;
  final double radialRadius;
  final double? radialAlpha;
  final bool? showRadialGlow;
  final bool glowShadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = accentColor ?? p.border;
    final radius = BorderRadius.circular(borderRadius);
    final bg =
        fillColor ??
        (dark
            ? (highlighted
                  ? PitchColors.vipGlassHighlight.withValues(alpha: 0.92)
                  : PitchColors.vipGlassSurface.withValues(alpha: 0.86))
            : (highlighted
                  ? Color.alphaBlend(
                      accent.withValues(alpha: 0.06),
                      p.surface.withValues(alpha: 0.96),
                    )
                  : p.surface.withValues(alpha: 0.95)));
    final effectiveBorderColor =
        borderColor ??
        (highlighted
            ? accent.withValues(alpha: dark ? 0.56 : 0.44)
            : (accentColor != null
                  ? accent.withValues(alpha: dark ? 0.48 : 0.34)
                  : (dark ? Colors.white.withValues(alpha: 0.13) : p.border)));
    final effectiveBorderWidth = borderWidth ?? (highlighted ? 1.3 : 1.1);
    final effectiveShowRadial =
        showRadialGlow ?? (highlighted || accentColor != null);
    final effectiveRadialAlpha =
        radialAlpha ??
        (dark ? (highlighted ? 0.18 : 0.14) : (highlighted ? 0.10 : 0.08));
    final highlight =
        topHighlightColors ??
        [
          Colors.transparent,
          (accentColor ?? Colors.white).withValues(alpha: dark ? 0.45 : 0.28),
          Colors.white.withValues(alpha: dark ? 0.28 : 0.45),
          Colors.transparent,
        ];

    final inner = Stack(
      children: [
        if (effectiveShowRadial)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: radialCenter,
                    radius: radialRadius,
                    colors: [
                      accent.withValues(alpha: effectiveRadialAlpha),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (showSpecular)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 1.5,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: highlight,
                    stops: topHighlightStops,
                  ),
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
        color: bg,
        border: Border.all(
          color: effectiveBorderColor,
          width: effectiveBorderWidth,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: dark ? 16 : 12,
            offset: const Offset(0, 5),
          ),
          if ((glowShadow || highlighted) && dark)
            BoxShadow(
              color: accent.withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: onTap == null
              ? inner
              : InkWell(
                  borderRadius: radius,
                  onTap: onTap,
                  child: inner,
                ),
        ),
      ),
    );
  }
}

/// Option D VIP smoky glass bottom sheet shell with top neon/gold sheen bar
/// and integrated drag handle (no BackdropFilter for 60 FPS).
class MatchdaySheetFrame extends StatelessWidget {
  const MatchdaySheetFrame({
    super.key,
    required this.child,
    this.accentColor,
    this.showDragHandle = true,
  });

  final Widget child;
  final Color? accentColor;
  final bool showDragHandle;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = accentColor ?? p.gold;
    final bg = dark
        ? PitchColors.vipGlassSurface.withValues(alpha: 0.94)
        : p.surface.withValues(alpha: 0.98);
    const radius = BorderRadius.vertical(top: Radius.circular(26));

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: bg,
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.38 : 0.28),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.55 : 0.14),
            blurRadius: 28,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.22, 1.0],
                        colors: [
                          accent.withValues(alpha: dark ? 0.12 : 0.06),
                          Colors.transparent,
                          Colors.black.withValues(alpha: dark ? 0.18 : 0.02),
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
                height: 2.5,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          PitchColors.goldBright.withValues(
                            alpha: dark ? 0.90 : 0.72,
                          ),
                          PitchColors.lime.withValues(alpha: dark ? 0.82 : 0.65),
                          p.accent.withValues(alpha: dark ? 0.90 : 0.72),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (showDragHandle)
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: dark
                                  ? Colors.white.withValues(alpha: 0.24)
                                  : p.border,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    Flexible(child: child),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One play style of a mode ("Zincir Ustalığı"): icon, title and its rules
/// as a checklist. [specs] is split on " · ", the catalog's rule separator.
class ModeStyleCard extends StatelessWidget {
  const ModeStyleCard({
    super.key,
    required this.icon,
    required this.title,
    required this.specs,
    required this.onTap,
  });
  final IconData icon;
  final String title, specs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$title. $specs',
      excludeSemantics: true,
      child: PitchPanel(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                HubIconBox(icon, size: 44),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: text.titleMedium)),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: p.muted),
              ],
            ),
            const SizedBox(height: 10),
            for (final spec in specs.split(' · '))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        spec,
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Equal-width single choice ("Kolay · Normal · Zor"). Labels wrap instead
/// of overflowing, so it holds at 320 px and large text scales.
class HubSegmented<T> extends StatelessWidget {
  const HubSegmented({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final Map<T, String> options;
  final T value;

  /// Null disables every option (e.g. while a request is in flight).
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(upperTr(label), style: hubCaps(context)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFF0D1820).withValues(alpha: 0.88)
                : p.surface.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.24 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, entry) in options.entries.indexed) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: _Segment(
                      label: entry.value,
                      selected: entry.key == value,
                      onTap: onChanged == null
                          ? null
                          : () => onChanged!(entry.key),
                      style: text.labelLarge,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.style,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? p.tint : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? p.accent.withValues(alpha: .5)
                : Colors.transparent,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: style?.copyWith(
                    fontSize: 14,
                    color: selected ? p.accent : p.muted,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small metric tile: caps label, large value, muted note ("0 / 1 · harf
/// tamamlandı").
class HubStatTile extends StatelessWidget {
  const HubStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.note,
  });
  final String label, value, note;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: dark
            ? PitchColors.vipGlass.withValues(alpha: 0.84)
            : p.surface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.24 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            if (dark)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: 1.2,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.24),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(upperTr(label), style: hubCaps(context)),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: hubMetric(context)?.copyWith(fontSize: 22),
                  ),
                  Text(
                    note,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Verdict colour of a [HubResultCard]: a win, a correct answer, a medal or
/// a neutral close (wrong answer, file closed, loss).
enum HubResultTone { win, good, gold, neutral }

/// Result emblem shared by game results: toned glow, large icon, caps
/// kicker, title, optional reward chips and notes. Announced as a live
/// region so screen readers read the verdict when it appears.
class HubResultCard extends StatelessWidget {
  const HubResultCard({
    super.key,
    required this.tone,
    required this.icon,
    required this.kicker,
    required this.title,
    this.subtitle,
    this.coins,
    this.xp,
    this.eloDelta,
    this.notes = const [],
    this.titleKey,
  });
  final HubResultTone tone;
  final IconData icon;
  final String kicker, title;
  final String? subtitle;

  /// Key for the title text, for pages whose tests locate the answer.
  final Key? titleKey;

  /// Server-granted rewards; null or zero hides coins/xp, null hides eloDelta.
  final int? coins, xp, eloDelta;
  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final color = switch (tone) {
      HubResultTone.win => p.limeInk,
      HubResultTone.good => p.success,
      HubResultTone.gold => hubAmber(context),
      HubResultTone.neutral => p.muted,
    };
    final chips = [
      if (eloDelta != null)
        (
          Icons.military_tech_rounded,
          'Elo ${eloDelta! > 0 ? '+' : ''}$eloDelta',
          eloDelta! >= 0 ? p.limeInk : p.error,
        ),
      if ((coins ?? 0) > 0)
        (Icons.monetization_on_rounded, '+$coins Link Coin', hubAmber(context)),
      if ((xp ?? 0) > 0) (Icons.bolt_rounded, '+$xp XP', p.accent),
    ];
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          color: dark
              ? const Color(0xFF0E1B24).withValues(alpha: 0.90)
              : p.surface.withValues(alpha: 0.96),
          border: Border.all(
            color: color.withValues(alpha: dark ? 0.56 : 0.40),
            width: 1.3,
          ),
          boxShadow: [
            BoxShadow(
              color: (dark ? color : Colors.black).withValues(
                alpha: dark ? 0.22 : 0.08,
              ),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0, -0.95),
                        radius: 1.15,
                        colors: [
                          color.withValues(alpha: dark ? 0.24 : 0.12),
                          Colors.transparent,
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
                height: 2,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.transparent,
                          color.withValues(alpha: dark ? 0.90 : 0.60),
                          Colors.white.withValues(alpha: dark ? 0.55 : 0.65),
                          color.withValues(alpha: dark ? 0.90 : 0.60),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: dark
                              ? const Color(0xFF11202B).withValues(alpha: 0.92)
                              : p.background.withValues(alpha: .6),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: color.withValues(alpha: .65),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: color.withValues(
                                alpha: dark ? 0.28 : 0.14,
                              ),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: Icon(icon, size: 38, color: color),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      upperTr(kicker),
                      textAlign: TextAlign.center,
                      style: hubCaps(context, color: color),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      key: titleKey,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(color: p.muted),
                      ),
                    ],
                    if (chips.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (glyph, label, tint) in chips)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: tint.withValues(
                                  alpha: dark ? 0.16 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: tint.withValues(
                                    alpha: dark ? 0.38 : 0.26,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(glyph, size: 18, color: tint),
                                  const SizedBox(width: 6),
                                  Text(
                                    label,
                                    style: text.labelLarge?.copyWith(
                                      color: tint,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                    for (final note in notes) ...[
                      const SizedBox(height: 10),
                      HubSpecNote(note),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Muted rules summary with an info mark ("Toplam 120 sn · Tur 30 sn").
class HubSpecNote extends StatelessWidget {
  const HubSpecNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.info_outline_rounded, size: 18, color: p.accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted, height: 1.45),
          ),
        ),
      ],
    );
  }
}

/// Compact lime action for list rows. Keeps a 48 dp touch target.
class HubCompactAction extends StatelessWidget {
  const HubCompactAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(14);
    final textStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w800,
    );

    if (outlined) {
      final fg = enabled ? p.limeInk : p.muted;
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          shape: RoundedRectangleBorder(borderRadius: radius),
          foregroundColor: fg,
          backgroundColor: dark
              ? const Color(0xFF11202A).withValues(alpha: 0.86)
              : p.limeTint,
          side: BorderSide(
            color: (enabled ? p.limeInk : p.border).withValues(
              alpha: enabled ? 0.55 : 0.7,
            ),
            width: 1.1,
          ),
          textStyle: textStyle,
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(label, textAlign: TextAlign.center)),
            if (icon != null) ...[
              const SizedBox(width: 6),
              Icon(icon, size: 18),
            ],
          ],
        ),
      );
    }

    final fg = enabled ? PitchColors.onAction : p.muted;
    return Semantics(
      button: true,
      enabled: enabled,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: enabled ? const Color(0xFF4A8500) : p.border,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: PitchColors.lime.withValues(
                      alpha: dark ? 0.30 : 0.16,
                    ),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: EdgeInsets.only(bottom: enabled ? 2.5 : 0),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onPressed,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: enabled ? null : p.raised,
                  gradient: enabled
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [PitchColors.lime, PitchColors.limeDeep],
                        )
                      : null,
                  border: Border.all(
                    color: enabled
                        ? Colors.white.withValues(alpha: dark ? 0.32 : 0.42)
                        : p.border,
                    width: 1,
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 64,
                    minHeight: 38,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: textStyle?.copyWith(color: fg),
                          ),
                        ),
                        if (icon != null) ...[
                          const SizedBox(width: 6),
                          Icon(icon, size: 18, color: fg),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact coin and energy capsules in the shell app bar. Server values
/// only; a failed request shows a dash, never a zero.
class HubEconomyPills extends StatelessWidget {
  const HubEconomyPills({
    super.key,
    required this.resources,
    required this.onCoins,
    required this.onEnergy,
    this.stacked = false,
  });
  final HomeResourcesController resources;
  final VoidCallback onCoins, onEnergy;
  final bool stacked;

  /// Shell wiring: coins open the store (or sign-in for guests), energy
  /// opens the energy sheet and re-reads the server state afterwards.
  static Widget live(
    BuildContext context,
    HomeResourcesController resources, {
    bool stacked = false,
    VoidCallback? onStore,
  }) => ListenableBuilder(
    listenable: resources,
    builder: (context, _) => HubEconomyPills(
      resources: resources,
      stacked: stacked,
      onCoins: () async {
        if (onStore != null && resources.account?.linked == true) {
          onStore();
          return;
        }
        await Navigator.of(context).push(
          LinkballRoute(
            builder: (_) => resources.account?.linked == true
                ? const StorePage()
                : const LinkballSignInPage(allowSkip: false),
          ),
        );
      },
      onEnergy: () async {
        await showEnergySheet(context);
        await resources.refreshEnergy();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final data = resources.energy;
    final linked = resources.account?.linked == true;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final effectiveStacked = stacked || screenWidth < 360 || textScale > 1.25;
    final pillBg = dark
        ? PitchColors.vipGlassSurface.withValues(alpha: 0.84)
        : p.surface;
    final coins = resources.walletFailed || resources.wallet == null
        ? '—'
        : groupedNumber(resources.wallet!.coins);
    final available = (data?['available'] as num?)?.toInt();
    final capacity = (data?['capacity'] as num?)?.toInt();
    final energyKnown =
        !resources.energyFailed && available != null && capacity != null;
    final refillAt = data?['nextRefillAt'];
    final refill = refillAt is num
        ? DateTime.fromMillisecondsSinceEpoch(refillAt.toInt())
        : null;
    final energyNote = resources.energyFailed
        ? 'Yenilemek için aşağı çek'
        : data == null
        ? 'Enerji durumun'
        : data['enabled'] == false
        ? 'Henüz etkin değil'
        : (data['reserved'] as num? ?? 0) > 0
        ? '${data['reserved']} enerji ayrıldı'
        : energyKnown && available >= capacity
        ? 'Tam dolu'
        : refill != null
        ? '+1 enerji ${_clock(refill)}'
        : 'Dolum ve bonuslar';
    final iconSize = effectiveStacked ? 15.0 : 17.0;
    final coinPill = _Pill(
      label:
          'Link Coin: $coins. ${resources.walletFailed
              ? 'Yenilemek için aşağı çek'
              : linked
              ? 'Mağazaya git'
              : 'Hesabını bağla'}',
      icon: Icons.monetization_on_rounded,
      iconColor: dark ? p.gold : hubAmber(context),
      leading: Image.asset(
        kArenaJeHudCoinAsset,
        width: iconSize,
        height: iconSize,
        cacheWidth: 64,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.monetization_on_rounded,
          size: effectiveStacked ? 14 : 15,
          color: dark ? p.gold : hubAmber(context),
        ),
      ),
      value: coins,
      trailing: Icon(
        Icons.add_rounded,
        size: effectiveStacked ? 13 : 14,
        color: p.limeInk,
      ),
      onTap: onCoins,
      background: pillBg,
      borderColor: p.gold.withValues(alpha: dark ? 0.40 : 0.34),
      minHeight: effectiveStacked ? 26 : 30,
      compact: effectiveStacked,
    );
    final energyPill = _Pill(
      label:
          'Taktik Enerji: ${energyKnown ? '$available / $capacity' : '—'}. $energyNote',
      icon: Icons.bolt_rounded,
      iconColor: dark ? p.accent : p.limeInk,
      leading: Image.asset(
        kArenaJeHudEnergyAsset,
        width: iconSize,
        height: iconSize,
        cacheWidth: 64,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          Icons.bolt_rounded,
          size: effectiveStacked ? 14 : 15,
          color: dark ? p.accent : p.limeInk,
        ),
      ),
      value: energyKnown ? '$available/$capacity' : '—',
      onTap: onEnergy,
      background: pillBg,
      borderColor: p.accent.withValues(alpha: dark ? 0.40 : 0.34),
      minHeight: effectiveStacked ? 26 : 30,
      compact: effectiveStacked,
    );
    if (effectiveStacked) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [coinPill, const SizedBox(height: 4), energyPill],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [coinPill, const SizedBox(width: 5), energyPill],
    );
  }
}

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.onTap,
    required this.background,
    required this.borderColor,
    required this.minHeight,
    required this.compact,
    this.leading,
    this.trailing,
  });
  final String label, value;
  final IconData icon;
  final Color iconColor, background, borderColor;
  final double minHeight;
  final bool compact;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: background,
        shape: StadiumBorder(side: BorderSide(color: borderColor)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            // Visual height 30 (or 26 stacked); the app bar row keeps the 48 dp touch band.
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  leading ??
                      Icon(icon, size: compact ? 14 : 15, color: iconColor),
                  const SizedBox(width: 4),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: compact ? 12 : 12.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.text,
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: 2),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Time left until daily missions and puzzles reset at 00:00 Türkiye time
/// (UTC+3 all year).
Duration dailyResetRemaining(DateTime now) {
  final utc = now.toUtc();
  final local = utc.add(const Duration(hours: 3));
  final midnight = DateTime.utc(
    local.year,
    local.month,
    local.day + 1,
  ).subtract(const Duration(hours: 3));
  return midnight.difference(utc);
}

/// Ticking "HH:MM:SS" pill counting down to the daily reset.
class DailyResetCountdown extends StatefulWidget {
  const DailyResetCountdown({super.key, this.now = DateTime.now});
  final DateTime Function() now;

  @override
  State<DailyResetCountdown> createState() => _DailyResetCountdownState();
}

class _DailyResetCountdownState extends State<DailyResetCountdown> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final left = dailyResetRemaining(widget.now());
    String two(int v) => v.toString().padLeft(2, '0');
    final h = left.inHours, m = left.inMinutes % 60, s = left.inSeconds % 60;
    return Semantics(
      label: 'Günlükler $h saat $m dakika sonra yenilenir',
      excludeSemantics: true,
      child: HubPill(
        '${two(h)}:${two(m)}:${two(s)}',
        icon: Icons.schedule_rounded,
        color: p.accent,
        background: p.tint,
      ),
    );
  }
}
