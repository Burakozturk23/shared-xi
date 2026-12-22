import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../theme/ortak_saha_theme.dart';

class PitchPanel extends StatelessWidget {
  const PitchPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.accentColor,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? accentColor;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);
    final borderColor = accentColor != null
        ? accentColor!.withValues(alpha: dark ? 0.42 : 0.32)
        : (dark ? Colors.white.withValues(alpha: 0.12) : p.border);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: dark
            ? const Color(0xFF0E1A22).withValues(alpha: 0.84)
            : p.surface.withValues(alpha: 0.95),
        border: Border.all(color: borderColor, width: 1.05),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.28 : 0.06),
            blurRadius: dark ? 14 : 12,
            offset: Offset(0, dark ? 6 : 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                if (dark)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.34, 1.0],
                            colors: [
                              Colors.white.withValues(alpha: 0.09),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.18),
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
                  height: 1.2,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            (accentColor ?? Colors.white).withValues(
                              alpha: dark ? 0.32 : 0.24,
                            ),
                            Colors.white.withValues(alpha: dark ? 0.26 : 0.45),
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

class PitchSectionTitle extends StatelessWidget {
  const PitchSectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

class PitchRow extends StatelessWidget {
  const PitchRow({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.leading,
    this.highlight = false,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Widget? leading;
  final bool highlight;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = highlight ? p.accent : p.gold;
    return PitchPanel(
      onTap: onTap,
      accentColor: highlight ? p.accent : null,
      child: Row(
        children: [
          leading ??
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  color: dark
                      ? const Color(0xFF13242F).withValues(alpha: 0.88)
                      : (highlight ? p.tint : p.raised),
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.3),
                    radius: 0.95,
                    colors: [
                      tone.withValues(
                        alpha: highlight
                            ? (dark ? 0.24 : 0.14)
                            : (dark ? 0.14 : 0.08),
                      ),
                      Colors.transparent,
                    ],
                  ),
                  border: Border.all(
                    color: tone.withValues(
                      alpha: highlight
                          ? (dark ? 0.38 : 0.28)
                          : (dark ? 0.22 : 0.18),
                    ),
                  ),
                ),
                child: Icon(
                  icon,
                  color: highlight ? p.accent : p.muted,
                  size: 24,
                ),
              ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          trailing ??
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dark
                      ? Colors.white.withValues(alpha: 0.07)
                      : p.raised.withValues(alpha: 0.9),
                  border: Border.all(
                    color: dark
                        ? Colors.white.withValues(alpha: 0.12)
                        : p.border,
                  ),
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: highlight ? p.accent : p.muted,
                ),
              ),
        ],
      ),
    );
  }
}

/// Option D 3D beveled primary action & metallic glass secondary action.
/// Respects Reduce Motion and preserves the 56 dp touch target.
class PitchAction extends StatefulWidget {
  const PitchAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.secondary = false,
    this.neutral = false,
    this.busy = false,
    this.icon = Icons.arrow_forward_rounded,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool secondary, neutral, busy;
  final IconData icon;
  @override
  State<PitchAction> createState() => _PitchActionState();
}

class _PitchActionState extends State<PitchAction> {
  bool _pressed = false;

  void _tap() {
    if (widget.busy || widget.onPressed == null) return;
    AppFeedback.selection();
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final enabled = !widget.busy && widget.onPressed != null;
    final radius = BorderRadius.circular(16);

    if (widget.secondary) {
      final fg = !enabled
          ? p.muted
          : widget.neutral
          ? p.text
          : p.accent;
      final border = !enabled
          ? p.border
          : widget.neutral
          ? (dark ? Colors.white.withValues(alpha: 0.22) : p.border)
          : p.accent.withValues(alpha: dark ? 0.56 : 0.45);
      final bg = dark
          ? const Color(0xFF101E27).withValues(alpha: enabled ? 0.86 : 0.55)
          : p.surface.withValues(alpha: enabled ? 0.95 : 0.65);

      return Semantics(
        button: true,
        enabled: enabled,
        child: AnimatedScale(
          scale: !reduced && _pressed && enabled ? 0.985 : 1.0,
          duration: reduced ? Duration.zero : const Duration(milliseconds: 95),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: bg,
              border: Border.all(color: border, width: 1.15),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.24 : 0.05,
                        ),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: enabled ? _tap : null,
                  onHighlightChanged: enabled
                      ? (v) {
                          if (mounted && _pressed != v) {
                            setState(() => _pressed = v);
                          }
                        }
                      : null,
                  child: Stack(
                    children: [
                      if (dark && enabled)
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
                                    Colors.white.withValues(alpha: 0.28),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  widget.label,
                                  style: Theme.of(context).textTheme.labelLarge
                                      ?.copyWith(
                                        color: fg,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              widget.busy
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: fg,
                                      ),
                                    )
                                  : Icon(widget.icon, size: 22, color: fg),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    const baseLip = 3.5;
    final pressOffset = (_pressed && enabled && !reduced) ? 1.8 : 0.0;
    final bottomLip = (_pressed && enabled && !reduced) ? 1.7 : baseLip;
    final fg = enabled ? PitchColors.onAction : p.muted;

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedContainer(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, pressOffset, 0),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: enabled
              ? const Color(0xFF4A8500)
              : (dark
                    ? const Color(0xFF1A2830).withValues(alpha: 0.72)
                    : p.border),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: PitchColors.lime.withValues(
                      alpha: dark ? 0.30 : 0.16,
                    ),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        padding: EdgeInsets.only(bottom: enabled ? bottomLip : 0),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: enabled ? _tap : null,
            onHighlightChanged: enabled
                ? (v) {
                    if (mounted && _pressed != v) {
                      setState(() => _pressed = v);
                    }
                  }
                : null,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: radius,
                color: enabled
                    ? null
                    : (dark
                          ? const Color(0xFF15222A).withValues(alpha: 0.80)
                          : p.raised),
                gradient: enabled
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      )
                    : null,
                border: Border.all(
                  color: enabled
                      ? Colors.white.withValues(alpha: dark ? 0.34 : 0.45)
                      : p.border,
                  width: 1,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 53),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.label,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: fg,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      widget.busy
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: fg,
                              ),
                            )
                          : Icon(widget.icon, size: 22, color: fg),
                    ],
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

class PitchField extends StatelessWidget {
  const PitchField({super.key, required this.child, this.height = 136});
  final Widget child;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _FieldPainter(PitchColors.of(context).border),
      child: child,
    ),
  );
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(12)),
      p,
    );
    canvas.drawLine(
      Offset(size.width / 2, 1),
      Offset(size.width / 2, size.height - 1),
      p,
    );
    canvas.drawCircle(size.center(Offset.zero), size.height * .24, p);
    canvas.drawRect(
      Rect.fromLTWH(1, size.height * .28, size.width * .13, size.height * .44),
      p,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * .87,
        size.height * .28,
        size.width * .13 - 1,
        size.height * .44,
      ),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant _FieldPainter oldDelegate) =>
      oldDelegate.color != color;
}
