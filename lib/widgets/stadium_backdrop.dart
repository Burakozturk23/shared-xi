import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../theme/ortak_saha_theme.dart';

/// Atmospheric stadium backdrop with floodlights, readability scrims, and subtle
/// pitch linework for Matchday ("Ortak Saha: Maç Günü Edition") screens.
class StadiumBackdrop extends StatelessWidget {
  const StadiumBackdrop({
    super.key,
    required this.child,
    this.imageOpacity = 0.52,
    this.showPitchLines = true,
    this.tunnelVignette = false,
    this.enableImage = true,
  });

  final Widget child;
  final double imageOpacity;
  final bool showPitchLines;
  final bool tunnelVignette;
  final bool enableImage;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final effectiveImageOpacity = dark
        ? imageOpacity.clamp(0.0, 1.0)
        : (imageOpacity * 0.14).clamp(0.04, 0.12);

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(color: p.background),
                  if (enableImage)
                    Opacity(
                      opacity: effectiveImageOpacity,
                      child: Image.asset(
                        'assets/brand/stadium_matchday_bg.webp',
                        fit: BoxFit.cover,
                        cacheWidth: 720,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, _, _) =>
                            _FallbackStadiumGlow(p: p, dark: dark),
                      ),
                    ),
                  // Directional scrim keeps UI typography crisp in dark and light themes.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.48, 1.0],
                        colors: dark
                            ? [
                                p.stadiumTop.withValues(alpha: 0.76),
                                p.background.withValues(alpha: 0.56),
                                p.pitchTurf.withValues(alpha: 0.74),
                              ]
                            : [
                                p.stadiumTop.withValues(alpha: 0.88),
                                p.background.withValues(alpha: 0.84),
                                p.pitchTurf.withValues(alpha: 0.90),
                              ],
                      ),
                    ),
                  ),
                  // Upper-left warm championship gold floodlight accent.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.9, -0.95),
                        radius: 1.25,
                        colors: [
                          p.gold.withValues(alpha: dark ? 0.18 : 0.07),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  // Upper-right electric cyan floodlight accent.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.95, -0.9),
                        radius: 1.25,
                        colors: [
                          p.accent.withValues(alpha: dark ? 0.16 : 0.06),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  if (tunnelVignette)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.0, -0.06),
                          radius: 1.1,
                          stops: const [0.46, 1.0],
                          colors: [
                            Colors.transparent,
                            (dark ? p.stadiumTop : p.background).withValues(
                              alpha: dark ? 0.62 : 0.18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (showPitchLines)
                    CustomPaint(
                      painter: _PitchLinesPainter(
                        lineColor: p.accent.withValues(
                          alpha: dark ? 0.11 : 0.08,
                        ),
                        accentColor: p.gold.withValues(
                          alpha: dark ? 0.09 : 0.06,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _FallbackStadiumGlow extends StatelessWidget {
  const _FallbackStadiumGlow({required this.p, required this.dark});

  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [p.stadiumTop, p.background, p.pitchTurf]
              : [p.stadiumTop, p.background, p.pitchTurf],
        ),
      ),
    );
  }
}

class _PitchLinesPainter extends CustomPainter {
  const _PitchLinesPainter({
    required this.lineColor,
    required this.accentColor,
  });

  final Color lineColor;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    final halfwayY = size.height * 0.64;
    final horizontalInset = size.width * 0.08;

    // Perspective halfway line.
    canvas.drawLine(
      Offset(horizontalInset, halfwayY),
      Offset(size.width - horizontalInset, halfwayY),
      paint,
    );

    // Subtle perspective side touchlines.
    canvas.drawLine(
      Offset(size.width * 0.16, size.height * 0.50),
      Offset(size.width * 0.02, size.height * 0.98),
      paint,
    );
    canvas.drawLine(
      Offset(size.width * 0.84, size.height * 0.50),
      Offset(size.width * 0.98, size.height * 0.98),
      paint,
    );

    // Perspective center circle & center spot.
    final ellipseWidth = size.width * 0.48;
    final ellipseHeight = ellipseWidth * 0.34;
    final centerRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, halfwayY),
      width: ellipseWidth,
      height: ellipseHeight,
    );
    canvas.drawOval(centerRect, paint);

    final spotPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(size.width * 0.5, halfwayY), 2.5, spotPaint);

    // Lower penalty arc accent.
    final penaltyArc = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.86),
      width: size.width * 0.56,
      height: size.height * 0.11,
    );
    canvas.drawArc(
      penaltyArc,
      3.14159,
      3.14159,
      false,
      paint..color = accentColor,
    );
  }

  @override
  bool shouldRepaint(covariant _PitchLinesPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor ||
      oldDelegate.accentColor != accentColor;
}

/// Beveled frosted-glass container for Matchday cards and overlays.
class MatchdayGlassCard extends StatelessWidget {
  const MatchdayGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 20,
    this.borderColor,
    this.glowColor,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? borderColor;
  final Color? glowColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final effectiveBorder = borderColor ?? p.border;
    final effectiveBg = backgroundColor ?? p.glass;

    final shadows = <BoxShadow>[
      if (glowColor != null)
        BoxShadow(
          color: glowColor!.withValues(alpha: dark ? 0.22 : 0.12),
          blurRadius: 20,
          offset: const Offset(0, 8),
        )
      else
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.34 : 0.06),
          blurRadius: dark ? 18 : 14,
          offset: const Offset(0, 6),
        ),
    ];

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: effectiveBg,
        border: Border.all(color: effectiveBorder, width: 1.2),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.28, 1.0],
              colors: [
                Colors.white.withValues(alpha: dark ? 0.06 : 0.35),
                Colors.transparent,
                Colors.black.withValues(alpha: dark ? 0.12 : 0.02),
              ],
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 3D beveled championship CTA button.
class MatchdayActionButton extends StatefulWidget {
  const MatchdayActionButton({
    super.key,
    required this.label,
    this.onPressed,
    this.leadingIcon,
    this.trailingIcon,
    this.busy = false,
    this.expanded = true,
    this.topColor,
    this.bottomColor,
    this.foregroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final bool busy;
  final bool expanded;
  final Color? topColor;
  final Color? bottomColor;
  final Color? foregroundColor;

  @override
  State<MatchdayActionButton> createState() => _MatchdayActionButtonState();
}

class _MatchdayActionButtonState extends State<MatchdayActionButton> {
  bool _pressed = false;

  void _handleTap() {
    if (widget.busy || widget.onPressed == null) return;
    unawaited(AppFeedback.selection());
    widget.onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null && !widget.busy;

    final top = widget.topColor ?? PitchColors.lime;
    final bottom = widget.bottomColor ?? PitchColors.limeDeep;
    final fg = widget.foregroundColor ?? PitchColors.onAction;
    final lipColor =
        Color.lerp(bottom, Colors.black, 0.38) ?? const Color(0xFF4A8500);

    final radius = BorderRadius.circular(18);
    final pressOffset = (_pressed && enabled && !disableAnimations) ? 1.5 : 0.0;
    final bottomLipPadding = (_pressed && enabled && !disableAnimations)
        ? 1.5
        : 3.0;

    final buttonFace = AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, pressOffset, 0),
      decoration: BoxDecoration(
        borderRadius: radius,
        color: lipColor,
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: top.withValues(alpha: dark ? 0.28 : 0.16),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      padding: EdgeInsets.only(bottom: bottomLipPadding),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: enabled ? _handleTap : null,
          onHighlightChanged: enabled
              ? (value) {
                  if (mounted && _pressed != value) {
                    setState(() => _pressed = value);
                  }
                }
              : null,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, bottom],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: dark ? 0.22 : 0.36),
                width: 1,
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 53),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 13,
                ),
                child: Row(
                  mainAxisSize: widget.expanded
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.busy) ...[
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          valueColor: AlwaysStoppedAnimation<Color>(fg),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ] else if (widget.leadingIcon != null) ...[
                      Icon(widget.leadingIcon, size: 20, color: fg),
                      const SizedBox(width: 10),
                    ],
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Satoshi',
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          letterSpacing: 0.2,
                          color: fg,
                        ),
                      ),
                    ),
                    if (!widget.busy && widget.trailingIcon != null) ...[
                      const SizedBox(width: 8),
                      Icon(widget.trailingIcon, size: 20, color: fg),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final opacityWrapped = AnimatedOpacity(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 140),
      opacity: enabled ? 1.0 : 0.56,
      child: widget.expanded
          ? SizedBox(width: double.infinity, child: buttonFace)
          : buttonFace,
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: opacityWrapped,
    );
  }
}
