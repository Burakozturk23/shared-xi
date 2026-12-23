import 'package:flutter/material.dart';

import '../theme/ortak_saha_theme.dart';
import 'hub_ui.dart';

/// Destination poster card used by the games and online hubs: optional layered
/// emblem and count pill, title and description, then a hairline above an
/// accent footer link.
class PitchTile extends StatelessWidget {
  const PitchTile({
    super.key,
    required this.title,
    required this.caption,
    required this.icon,
    required this.onTap,
    this.countLabel,
    this.description,
    this.footerColor,
    this.featured = false,
    this.preview,
    this.accentColor,
    this.emblem,
  });

  final String title, caption;
  final String? countLabel, description;

  /// Short content hint above the footer, e.g. "Club Manager · +4".
  final String? preview;
  final IconData icon;
  final VoidCallback onTap;
  final Color? footerColor;

  /// Optional signature category accent color.
  final Color? accentColor;

  /// Optional layered vector emblem displayed in place of the default icon box.
  final Widget? emblem;

  /// Full-width hero variant (championship gold atmosphere, larger title).
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final compactScale = textScale >= 1.5;
    final gap = (featured && compactScale) ? 8.0 : 12.0;

    final gold = dark ? PitchColors.goldBright : p.gold;
    final tone = accentColor ?? (featured ? gold : p.accent);
    final footer = featured ? gold : (footerColor ?? tone);

    final iconBox =
        emblem ??
        HubIconBox(
          icon,
          size: featured ? (compactScale ? 44 : 50) : 46,
          color: tone,
          background: tone.withValues(alpha: dark ? 0.16 : 0.10),
        );

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            iconBox,
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.topRight,
                child: countLabel == null
                    ? null
                    : HubPill(
                        countLabel!,
                        color: featured ? gold : tone,
                        background: featured
                            ? p.goldSoft
                            : tone.withValues(alpha: dark ? 0.16 : 0.10),
                      ),
              ),
            ),
          ],
        ),
        SizedBox(height: gap),
        Text(
          title,
          style: (featured ? text.titleLarge : text.titleSmall)?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: 4),
          Text(description!, style: text.bodySmall?.copyWith(color: p.muted)),
        ],
        if (!featured) const Spacer(),
        if (preview != null) ...[
          SizedBox(height: compactScale && featured ? 6 : 10),
          Text(
            preview!,
            style: text.labelMedium?.copyWith(
              color: p.muted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
        SizedBox(height: gap),
        Divider(
          height: 1,
          thickness: 1,
          color: featured
              ? p.gold.withValues(alpha: dark ? 0.28 : 0.22)
              : p.border,
        ),
        SizedBox(height: gap),
        Row(
          children: [
            Expanded(
              child: Text(
                caption,
                style: text.labelMedium?.copyWith(
                  color: footer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (featured && !compactScale)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF4C8E00),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: PitchColors.lime.withValues(alpha: 0.26),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 2.5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'OYNA',
                          style: text.labelSmall?.copyWith(
                            color: PitchColors.onAction,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          size: 14,
                          color: PitchColors.onAction,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Icon(
                featured
                    ? Icons.arrow_forward_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: footer,
              ),
          ],
        ),
      ],
    );

    final radius = BorderRadius.circular(featured ? 24 : 20);
    final card = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: dark
            ? const Color(0xFF0E1A22).withValues(alpha: 0.86)
            : p.surface.withValues(alpha: 0.95),
        border: Border.all(
          color: tone.withValues(
            alpha: featured
                ? (dark ? 0.62 : 0.44)
                : (dark ? 0.42 : 0.26),
          ),
          width: featured ? 1.5 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: (featured ? p.gold : Colors.black).withValues(
              alpha: featured
                  ? (dark ? 0.22 : 0.12)
                  : (dark ? 0.30 : 0.05),
            ),
            blurRadius: featured ? 22 : 14,
            offset: Offset(0, featured ? 8 : 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: featured
                              ? const Alignment(0.75, -0.85)
                              : const Alignment(-0.5, -0.95),
                          radius: 1.25,
                          colors: [
                            tone.withValues(
                              alpha: featured
                                  ? (dark ? 0.22 : 0.11)
                                  : (dark ? 0.18 : 0.08),
                            ),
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
                  height: 1.5,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            tone.withValues(alpha: dark ? 0.65 : 0.38),
                            Colors.white.withValues(alpha: dark ? 0.32 : 0.45),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(
                    featured ? (compactScale ? 14 : 16) : 16,
                  ),
                  child: body,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      child: featured
          ? card
          : ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 176),
              child: card,
            ),
    );
  }
}

/// At most two columns. Intrinsic row heights allow wrapped and enlarged text;
/// there is no fixed aspect ratio or clipped description.
class PitchTileGrid extends StatelessWidget {
  const PitchTileGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns = constraints.maxWidth >= 280 * textScale ? 2 : 1;
      return Column(
        children: [
          for (var index = 0; index < children.length; index += columns)
            Padding(
              padding: EdgeInsets.only(
                bottom: index + columns < children.length ? 16 : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: children[index]),
                    if (columns == 2) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: index + 1 < children.length
                            ? children[index + 1]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
