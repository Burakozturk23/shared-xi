import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/telemetry_service.dart';
import '../theme/ortak_saha_theme.dart';
import 'hub_ui.dart';
import 'pitch_ui.dart';
import 'stadium_backdrop.dart';

String managerError(Object error) {
  if (error is StateError) return error.message.toString();
  // Anything else is unexpected: keep a trace instead of only a generic line.
  TelemetryService.recordNonFatal(
    error,
    StackTrace.current,
    reason: 'managerError',
  );
  return 'İşlem tamamlanamadı. Yeniden deneyebilirsin.';
}

/// Thin gold-to-cyan VIP specular hairline divider for transparent AppBars.
class ManagerAppBarHairline extends StatelessWidget
    implements PreferredSizeWidget {
  const ManagerAppBarHairline({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(1.2);

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 1.2,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            PitchColors.goldBright.withValues(alpha: dark ? 0.50 : 0.32),
            p.accent.withValues(alpha: dark ? 0.60 : 0.36),
            Colors.transparent,
          ],
          stops: const [0.0, 0.25, 0.75, 1.0],
        ),
      ),
    );
  }
}

/// Wraps a Club Manager screen in Seçenek D's VIP stadium tunnel backdrop with
/// a transparent Scaffold so the stadium atmosphere flows edge to edge.
class ManagerVipScaffold extends StatelessWidget {
  const ManagerVipScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.variant = StadiumBackdropVariant.hub,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;
  final StadiumBackdropVariant variant;

  @override
  Widget build(BuildContext context) => StadiumBackdrop(
    variant: variant,
    showPitchLines: false,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: appBar,
      body: body,
      bottomNavigationBar: bottomNavigationBar,
    ),
  );
}

/// Dark smoky glass bottom CTA dock with a top gold-cyan specular rim.
class ManagerBottomBar extends StatelessWidget {
  const ManagerBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xF00C171E)
            : p.surface.withValues(alpha: 0.96),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.38 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ManagerAppBarHairline(),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: child,
          ),
        ],
      ),
    );
  }
}

/// Compact OVR rating badge used on tactical pitch cards, sheets, and transfers.
class ManagerOvrBadge extends StatelessWidget {
  const ManagerOvrBadge({
    super.key,
    required this.rating,
    this.size = 40,
    this.compact = false,
  });

  final int rating;
  final double size;
  final bool compact;

  Color _tone(PitchColors p) {
    if (rating >= 85) return PitchColors.goldBright;
    if (rating >= 78) return p.success;
    return p.accent;
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = _tone(p);
    if (compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: dark ? 0.22 : 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: tone.withValues(alpha: dark ? 0.65 : 0.45)),
        ),
        child: Text(
          '$rating',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: dark ? tone : p.text,
            fontWeight: FontWeight.w900,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        color: dark
            ? Color.alphaBlend(
                tone.withValues(alpha: 0.16),
                const Color(0xFF0E1A22),
              )
            : tone.withValues(alpha: 0.12),
        border: Border.all(
          color: tone.withValues(alpha: dark ? 0.65 : 0.42),
          width: 1.2,
        ),
        boxShadow: dark
            ? [
                BoxShadow(
                  color: tone.withValues(alpha: 0.18),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'GÜÇ',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 8.5,
                height: 1.0,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w800,
                color: p.muted,
              ),
            ),
            Text(
              '$rating',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                height: 1.05,
                fontWeight: FontWeight.w900,
                color: dark ? tone : p.text,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ManagerMessage extends StatelessWidget {
  const ManagerMessage({
    super.key,
    required this.title,
    required this.message,
    this.loading = false,
    this.onRetry,
  });
  final String title, message;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final isError = onRetry != null && !loading;
    final accent = isError ? p.error : p.accent;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
      children: [
        MatchdayVipPanel(
          accentColor: accent,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  HubIconBox(
                    isError
                        ? Icons.error_outline_rounded
                        : Icons.sports_soccer_rounded,
                    color: accent,
                    size: 48,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
              if (loading) ...[
                const SizedBox(height: 18),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: const LinearProgressIndicator(minHeight: 5),
                ),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                PitchAction(
                  label: 'Yeniden dene',
                  icon: Icons.refresh_rounded,
                  onPressed: onRetry,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class ManagerMetrics extends StatelessWidget {
  const ManagerMetrics({super.key, required this.values});
  final List<({String label, String value})> values;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = (box.maxWidth / (108 * scale)).floor().clamp(
          1,
          values.length,
        );
        final width = (box.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final value in values)
              SizedBox(
                width: width,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF0E1A22).withValues(alpha: 0.88)
                        : p.surface.withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.13)
                          : p.border,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.26 : 0.05,
                        ),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 12,
                        right: 12,
                        height: 1.4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.transparent,
                                p.accent.withValues(alpha: dark ? 0.55 : 0.35),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              value.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: p.muted),
                            ),
                            const SizedBox(height: 5),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                value.value,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      color: p.accent,
                                      fontWeight: FontWeight.w900,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class ManagerTag extends StatelessWidget {
  const ManagerTag(this.text, {super.key, this.active = false, this.color});
  final String text;
  final bool active;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = color ?? (active ? p.accent : p.muted);
    final highlighted = active || color != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlighted
            ? tone.withValues(alpha: dark ? 0.18 : 0.12)
            : (dark
                  ? const Color(0xFF10202A).withValues(alpha: 0.84)
                  : p.raised),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted
              ? tone.withValues(alpha: dark ? 0.48 : 0.34)
              : (dark ? Colors.white.withValues(alpha: 0.12) : p.border),
        ),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: highlighted ? tone : p.muted,
          fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    );
  }
}

/// Reusable emerald VIP tactical football pitch surface with subtle mowed turf
/// bands and crisp white-glass pitch markings, wrapped in [RepaintBoundary].
class TacticalPitchCanvas extends StatelessWidget {
  const TacticalPitchCanvas({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
    this.borderRadius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    return RepaintBoundary(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [
                    Color(0xF00B251C),
                    Color(0xF0091D17),
                    Color(0xF0081613),
                  ]
                : const [
                    Color(0xFFE4F3EA),
                    Color(0xFFD8ECE0),
                    Color(0xFFCEE6D8),
                  ],
          ),
          border: Border.all(
            color: dark
                ? p.accent.withValues(alpha: 0.28)
                : const Color(0xFF2B7A54).withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.34 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _TacticalPitchPainter(
                  lineColor: dark
                      ? Colors.white.withValues(alpha: 0.15)
                      : const Color(0xFF1F6A46).withValues(alpha: 0.22),
                  stripeColor: dark
                      ? Colors.white.withValues(alpha: 0.025)
                      : const Color(0xFF1F6A46).withValues(alpha: 0.045),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 16,
              right: 16,
              height: 1.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.45 : 0.30,
                      ),
                      p.accent.withValues(alpha: dark ? 0.55 : 0.35),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

class _TacticalPitchPainter extends CustomPainter {
  const _TacticalPitchPainter({
    required this.lineColor,
    required this.stripeColor,
  });

  final Color lineColor;
  final Color stripeColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Alternating mowed grass bands.
    final stripePaint = Paint()..color = stripeColor;
    const bands = 8;
    final bandH = size.height / bands;
    for (var i = 0; i < bands; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * bandH, size.width, bandH),
        stripePaint,
      );
    }

    final stroke = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const inset = 10.0;
    final field = Rect.fromLTWH(
      inset,
      inset,
      (size.width - inset * 2).clamp(0.0, size.width),
      (size.height - inset * 2).clamp(0.0, size.height),
    );
    if (field.width <= 20 || field.height <= 20) return;

    // Outer pitch rectangle.
    canvas.drawRRect(
      RRect.fromRectAndRadius(field, const Radius.circular(8)),
      stroke,
    );

    // Halfway line & center circle.
    final midY = field.center.dy;
    canvas.drawLine(
      Offset(field.left, midY),
      Offset(field.right, midY),
      stroke,
    );
    final circleR = math.min(field.width * 0.16, field.height * 0.12);
    canvas.drawCircle(field.center, circleR, stroke);
    canvas.drawCircle(
      field.center,
      2.5,
      Paint()..color = lineColor.withValues(alpha: (lineColor.a * 1.4).clamp(0, 1)),
    );

    // Top and bottom penalty areas & 6-yard boxes.
    final boxW = field.width * 0.54;
    final boxH = field.height * 0.14;
    final sixW = field.width * 0.28;
    final sixH = field.height * 0.055;
    final boxLeft = field.center.dx - boxW / 2;
    final sixLeft = field.center.dx - sixW / 2;

    canvas.drawRect(Rect.fromLTWH(boxLeft, field.top, boxW, boxH), stroke);
    canvas.drawRect(Rect.fromLTWH(sixLeft, field.top, sixW, sixH), stroke);

    canvas.drawRect(
      Rect.fromLTWH(boxLeft, field.bottom - boxH, boxW, boxH),
      stroke,
    );
    canvas.drawRect(
      Rect.fromLTWH(sixLeft, field.bottom - sixH, sixW, sixH),
      stroke,
    );
  }

  @override
  bool shouldRepaint(_TacticalPitchPainter old) =>
      old.lineColor != lineColor || old.stripeColor != stripeColor;
}
