import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';
import 'hub_ui.dart';

/// Shared Option D VIP smoky glass container for Story Mode screens.
/// Uses layered translucent fills, a 1.5px top specular sheen, and subtle
/// elevation without [BackdropFilter] to preserve 60 FPS Android performance.
class StoryGlassPanel extends StatelessWidget {
  const StoryGlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.accent,
    this.highlighted = false,
    this.onTap,
    this.borderRadius = 20,
    this.showSpecular = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accent;
  final bool highlighted;
  final VoidCallback? onTap;
  final double borderRadius;
  final bool showSpecular;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final resolvedAccent = accent ?? p.accent;
    final radius = BorderRadius.circular(borderRadius);
    final fill = dark
        ? (highlighted
              ? const Color(0xFF12232D).withValues(alpha: 0.92)
              : const Color(0xFF0E1A22).withValues(alpha: 0.88))
        : (highlighted
              ? Color.alphaBlend(
                  resolvedAccent.withValues(alpha: 0.06),
                  p.surface.withValues(alpha: 0.96),
                )
              : p.surface.withValues(alpha: 0.94));
    final borderColor = highlighted
        ? resolvedAccent.withValues(alpha: dark ? 0.56 : 0.44)
        : (accent != null
              ? resolvedAccent.withValues(alpha: dark ? 0.30 : 0.24)
              : (dark
                    ? Colors.white.withValues(alpha: 0.10)
                    : p.border));

    final content = Stack(
      children: [
        if (highlighted || accent != null)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.85, -1.05),
                    radius: 1.35,
                    colors: [
                      resolvedAccent.withValues(
                        alpha: dark
                            ? (highlighted ? 0.18 : 0.09)
                            : (highlighted ? 0.10 : 0.05),
                      ),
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
                    colors: [
                      Colors.transparent,
                      PitchColors.goldBright.withValues(
                        alpha: dark ? (highlighted ? 0.68 : 0.38) : 0.34,
                      ),
                      resolvedAccent.withValues(
                        alpha: dark ? (highlighted ? 0.78 : 0.48) : 0.40,
                      ),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.28, 0.72, 1.0],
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
        color: fill,
        borderRadius: radius,
        border: Border.all(
          color: borderColor,
          width: highlighted ? 1.3 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.06),
            blurRadius: dark ? 16 : 10,
            offset: const Offset(0, 5),
          ),
          if (highlighted && dark)
            BoxShadow(
              color: resolvedAccent.withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: onTap != null
              ? InkWell(onTap: onTap, borderRadius: radius, child: content)
              : content,
        ),
      ),
    );
  }
}

/// Shared story surfaces use the same palette in both app themes.
class StoryArchiveHero extends StatelessWidget {
  const StoryArchiveHero({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    this.footer,
    this.assetPath,
    this.accent,
    this.badge,
  });

  final String eyebrow, title, description;
  final IconData icon;
  final Widget? footer;
  final String? assetPath;
  final Color? accent;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    final resolvedAccent = accent ?? p.accent;
    return StoryGlassPanel(
      accent: resolvedAccent,
      highlighted: true,
      padding: EdgeInsets.all(largeText ? 14 : 20),
      borderRadius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (assetPath != null)
                ArenaJeModeIcon(
                  assetPath: assetPath,
                  fallbackIcon: icon,
                  accent: resolvedAccent,
                  size: largeText ? 40 : 54,
                )
              else
                HubIconBox(
                  icon,
                  color: resolvedAccent,
                  size: largeText ? 38 : 48,
                  background: resolvedAccent.withValues(alpha: 0.12),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: resolvedAccent.withValues(
                              alpha: dark ? 0.16 : 0.11,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: resolvedAccent.withValues(
                                alpha: dark ? 0.42 : 0.30,
                              ),
                            ),
                          ),
                          child: Text(
                            eyebrow,
                            style: text.labelMedium?.copyWith(
                              color: resolvedAccent,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        if (badge != null)
                          HubPill(
                            badge!,
                            color: dark
                                ? PitchColors.goldBright
                                : hubAmber(context),
                            background:
                                (dark
                                        ? PitchColors.goldBright
                                        : hubAmber(context))
                                    .withValues(alpha: 0.14),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: largeText ? 10 : 16),
          Text(
            title,
            style: text.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: largeText ? 1.18 : null,
            ),
          ),
          SizedBox(height: largeText ? 6 : 8),
          Text(
            description,
            style: text.bodyMedium?.copyWith(
              color: p.muted,
              height: largeText ? 1.35 : 1.5,
            ),
          ),
          if (footer != null) ...[
            SizedBox(height: largeText ? 12 : 18),
            footer!,
          ],
        ],
      ),
    );
  }
}

class StoryArchiveProgress extends StatelessWidget {
  const StoryArchiveProgress({
    super.key,
    required this.completed,
    required this.total,
    required this.label,
    this.accent,
  });

  final int completed, total;
  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final resolvedAccent = accent ?? p.accent;
    final ratio = total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final percent = (ratio * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '$completed / $total $label',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '%$percent',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: resolvedAccent,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: ratio,
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          color: resolvedAccent,
          backgroundColor: dark
              ? Colors.white.withValues(alpha: 0.12)
              : p.raised,
          // Keep the progress role's numeric percentage value from Flutter.
          semanticsLabel: '$label, $completed / $total',
        ),
      ],
    );
  }
}

/// Informational counters are deliberately distinct from selectable filters.
class StoryArchiveStats extends StatelessWidget {
  const StoryArchiveStats({super.key, required this.items, this.accent});

  final List<(IconData, String)> items;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final resolvedAccent = accent ?? p.accent;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (icon, label) in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xFF0E1A22).withValues(alpha: 0.80)
                  : p.raised,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: resolvedAccent.withValues(alpha: dark ? 0.30 : 0.22),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17, color: resolvedAccent),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: p.text,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

class StoryArchiveRewards extends StatelessWidget {
  const StoryArchiveRewards({
    super.key,
    required this.storageId,
    required this.summary,
    required this.children,
  });

  final String storageId, summary;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return StoryGlassPanel(
      padding: EdgeInsets.zero,
      accent: p.limeInk,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey(storageId),
          leading: Icon(Icons.toll_outlined, color: p.limeInk),
          title: Text(
            summary,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            'Ödüller ve koleksiyon bonusları',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.muted),
          ),
          iconColor: p.accent,
          collapsedIconColor: p.muted,
          shape: const Border(),
          collapsedShape: const Border(),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

/// Give long club/country names the full card width at large text sizes.
class StoryArchiveEntry extends StatelessWidget {
  const StoryArchiveEntry({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.highlight = false,
    this.leading,
    this.accent,
    this.badgeText,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool highlight;
  final Widget? leading;
  final Color? accent;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final resolvedAccent = accent ?? (highlight ? p.accent : p.muted);
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;

    final leadingWidget =
        leading ??
        HubIconBox(
          icon,
          color: resolvedAccent,
          size: 46,
          background: resolvedAccent.withValues(alpha: dark ? 0.14 : 0.10),
        );
    final trailingWidget =
        trailing ?? Icon(Icons.chevron_right_rounded, color: p.muted);

    if (largeText) {
      return StoryGlassPanel(
        onTap: onTap,
        accent: highlight ? resolvedAccent : null,
        highlighted: highlight,
        padding: const EdgeInsets.all(12),
        borderRadius: 18,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                leadingWidget,
                const Spacer(),
                trailingWidget,
              ],
            ),
            if (badgeText != null) ...[
              const SizedBox(height: 6),
              HubPill(
                badgeText!,
                color: resolvedAccent,
                background: resolvedAccent.withValues(alpha: 0.14),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              title,
              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: text.bodySmall?.copyWith(color: p.muted, height: 1.35),
              ),
            ],
          ],
        ),
      );
    }

    return StoryGlassPanel(
      onTap: onTap,
      accent: highlight ? resolvedAccent : null,
      highlighted: highlight,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      borderRadius: 18,
      child: Row(
        children: [
          leadingWidget,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badgeText != null) ...[
                  HubPill(
                    badgeText!,
                    color: resolvedAccent,
                    background: resolvedAccent.withValues(alpha: 0.14),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  title,
                  style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle!,
                    style: text.bodySmall?.copyWith(
                      color: p.muted,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailingWidget,
        ],
      ),
    );
  }
}

/// Multi-stage wrappable VIP stepper for Story Mode flows.
class StoryStageStepper extends StatelessWidget {
  const StoryStageStepper({
    super.key,
    required this.steps,
    required this.currentIndex,
    required this.completedCount,
    this.accent,
  });

  final List<String> steps;
  final int currentIndex;
  final int completedCount;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeTone = accent ?? p.accent;
    final doneTone = dark ? PitchColors.lime : p.limeInk;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < steps.length; i++)
          Builder(
            builder: (context) {
              final done = i < completedCount;
              final active = !done && i == currentIndex;
              final tone = done
                  ? doneTone
                  : active
                  ? activeTone
                  : p.muted;
              final fill = done
                  ? (dark
                        ? Color.alphaBlend(
                            doneTone.withValues(alpha: 0.16),
                            const Color(0xFF0E1A22).withValues(alpha: 0.90),
                          )
                        : p.limeTint)
                  : active
                  ? (dark
                        ? Color.alphaBlend(
                            activeTone.withValues(alpha: 0.18),
                            const Color(0xFF0E1A22).withValues(alpha: 0.92),
                          )
                        : activeTone.withValues(alpha: 0.12))
                  : (dark
                        ? const Color(0xFF0E1A22).withValues(alpha: 0.68)
                        : p.raised);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: done || active
                        ? tone.withValues(alpha: dark ? 0.62 : 0.48)
                        : (dark
                              ? Colors.white.withValues(alpha: 0.10)
                              : p.border),
                    width: active ? 1.4 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      done
                          ? Icons.check_circle_rounded
                          : active
                          ? Icons.play_circle_filled_rounded
                          : Icons.lock_outline_rounded,
                      size: 16,
                      color: tone,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        steps[i],
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: done || active ? p.text : p.muted,
                          fontWeight: active || done
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// VIP timeline / ordering card with numbered rank badge and accessible controls.
class StoryOrderCard extends StatelessWidget {
  const StoryOrderCard({
    super.key,
    required this.index,
    required this.total,
    required this.label,
    this.onUp,
    this.onDown,
    this.upKey,
    this.downKey,
    this.isDraggingTarget = false,
    this.showDragHandle = false,
    this.onRemove,
    this.removeKey,
    this.upTooltip = 'Yukarı taşı',
    this.downTooltip = 'Aşağı taşı',
    this.removeTooltip = 'Kaldır',
  });

  final int index;
  final int total;
  final String label;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final Key? upKey;
  final Key? downKey;
  final bool isDraggingTarget;
  final bool showDragHandle;
  final VoidCallback? onRemove;
  final Key? removeKey;
  final String upTooltip;
  final String downTooltip;
  final String removeTooltip;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final compactLayout = MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 360;

    final badge = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.accent.withValues(alpha: dark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: p.accent.withValues(alpha: dark ? 0.50 : 0.36),
        ),
      ),
      child: Text(
        '${index + 1}',
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: p.accent,
          fontWeight: FontWeight.w900,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );

    final controls = Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IconButton(
          key: upKey,
          tooltip: upTooltip,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: index == 0 ? null : onUp,
          icon: const Icon(Icons.arrow_upward_rounded, size: 20),
        ),
        IconButton(
          key: downKey,
          tooltip: downTooltip,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: index >= total - 1 ? null : onDown,
          icon: const Icon(Icons.arrow_downward_rounded, size: 20),
        ),
        if (onRemove != null)
          IconButton(
            key: removeKey,
            tooltip: removeTooltip,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        if (showDragHandle)
          Icon(Icons.drag_indicator_rounded, color: p.muted, size: 20),
      ],
    );

    return StoryGlassPanel(
      accent: isDraggingTarget ? PitchColors.lime : p.accent,
      highlighted: isDraggingTarget,
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      borderRadius: 16,
      child: compactLayout
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    badge,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          label,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.4,
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            )
          : Row(
              children: [
                badge,
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.38,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                controls,
              ],
            ),
    );
  }
}

/// Shared VIP stadium lineup pitch diagram for Missing XI tasks
/// (used by UCL Moments and International Glory).
class StoryLineupPitch extends StatelessWidget {
  const StoryLineupPitch({
    super.key,
    required this.clubName,
    required this.rows,
    this.caption = 'Maçın başlangıç kadrosu · şematik yerleşim',
  });

  final String clubName;
  final List<List<String>> rows;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF0E3E30),
            Color(0xFF145441),
            Color(0xFF0C3428),
          ],
        ),
        border: Border.all(
          color: const Color(0xFF56B894).withValues(alpha: 0.60),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: CustomPaint(
          painter: _StoryPitchMarkingsPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Text(
                    '$clubName · ilk 11',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final name in row)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: _PitchNode(name: name),
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Divider(
                  color: Colors.white.withValues(alpha: 0.22),
                  height: 16,
                ),
                Text(
                  caption,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PitchNode extends StatelessWidget {
  const _PitchNode({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    final missing = name == '?';
    const gold = PitchColors.goldBright;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: missing
                ? gold.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: 0.32),
            border: Border.all(
              color: missing ? gold : Colors.white.withValues(alpha: 0.62),
              width: missing ? 1.8 : 1.2,
            ),
            boxShadow: missing
                ? [
                    BoxShadow(
                      color: gold.withValues(alpha: 0.45),
                      blurRadius: 10,
                    ),
                  ]
                : null,
          ),
          child: missing
              ? const Text(
                  '?',
                  style: TextStyle(
                    color: gold,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                )
              : const Icon(
                  Icons.sports_soccer_rounded,
                  color: Colors.white,
                  size: 17,
                ),
        ),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: missing
                ? gold.withValues(alpha: 0.20)
                : Colors.black.withValues(alpha: 0.24),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            missing ? 'Eksik' : name,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: missing ? gold : Colors.white,
              fontSize: 10.5,
              fontWeight: missing ? FontWeight.w800 : FontWeight.w600,
              height: 1.15,
            ),
          ),
        ),
      ],
    );
  }
}

class _StoryPitchMarkingsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final insetRect = Rect.fromLTWH(
      10,
      10,
      size.width - 20,
      size.height - 20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(insetRect, const Radius.circular(12)),
      line,
    );

    final midY = size.height * 0.5;
    canvas.drawLine(Offset(10, midY), Offset(size.width - 10, midY), line);
    canvas.drawCircle(Offset(size.width / 2, midY), 30, line);

    final boxW = size.width * 0.44;
    final boxH = 32.0;
    canvas.drawRect(
      Rect.fromLTWH((size.width - boxW) / 2, 10, boxW, boxH),
      line,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        (size.width - boxW) / 2,
        size.height - 10 - boxH,
        boxW,
        boxH,
      ),
      line,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
