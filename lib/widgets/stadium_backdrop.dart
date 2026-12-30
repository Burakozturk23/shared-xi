import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../theme/ortak_saha_theme.dart';
import 'arena_je_assets.dart';

/// Visual intensity variants for [StadiumBackdrop].
enum StadiumBackdropVariant {
  /// Full VIP Skybox showcase used on the Arena lobby tab.
  arena,

  /// Calm, high-contrast tunnel scrim for live matches without distracting edge bars.
  match,

  /// Smoky unified hub scrim used on non-Arena tabs and secondary pages.
  hub,
}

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
    this.skyboxFrame = false,
    this.variant,
  });

  final Widget child;
  final double imageOpacity;
  final bool showPitchLines;
  final bool tunnelVignette;
  final bool enableImage;
  final bool skyboxFrame;
  final StadiumBackdropVariant? variant;

  StadiumBackdropVariant? get _effectiveVariant =>
      variant ?? (skyboxFrame ? StadiumBackdropVariant.arena : null);

  Widget _buildBackgroundImage(PitchColors p, bool dark) {
    final fallbackBrand = Image.asset(
      'assets/brand/stadium_matchday_bg.webp',
      fit: BoxFit.cover,
      cacheWidth: 720,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _FallbackStadiumGlow(p: p, dark: dark),
    );
    final activeVariant = _effectiveVariant;
    if (activeVariant == null) return fallbackBrand;
    final skyboxImage = Image.asset(
      kArenaJeSkyboxBgAsset,
      fit: BoxFit.cover,
      cacheWidth: 900,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => fallbackBrand,
    );
    return Image.asset(
      kArenaJeTunnelBgAsset,
      fit: BoxFit.cover,
      cacheWidth: 900,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => skyboxImage,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeVariant = _effectiveVariant;
    final isArena = activeVariant == StadiumBackdropVariant.arena;
    final isDarkArena = isArena && dark;
    final effectiveImageOpacity = switch (activeVariant) {
      StadiumBackdropVariant.arena => dark ? 0.95 : 0.20,
      StadiumBackdropVariant.match => dark
          ? imageOpacity.clamp(0.24, 0.34)
          : (imageOpacity * 0.28).clamp(0.05, 0.10),
      StadiumBackdropVariant.hub => dark
          ? imageOpacity.clamp(0.28, 0.42)
          : (imageOpacity * 0.26).clamp(0.06, 0.12),
      null => dark
          ? imageOpacity.clamp(0.0, 1.0)
          : (imageOpacity * 0.14).clamp(0.04, 0.12),
    };
    final scrimStops = isArena
        ? const [0.0, 0.16, 0.54, 0.84, 1.0]
        : const [0.0, 0.48, 1.0];
    final scrimColors = switch (activeVariant) {
      StadiumBackdropVariant.arena => dark
          ? [
              p.stadiumTop.withValues(alpha: 0.50),
              p.stadiumTop.withValues(alpha: 0.08),
              Colors.black.withValues(alpha: 0.04),
              p.background.withValues(alpha: 0.22),
              p.background.withValues(alpha: 0.60),
            ]
          : [
              p.stadiumTop.withValues(alpha: 0.82),
              p.background.withValues(alpha: 0.72),
              p.background.withValues(alpha: 0.68),
              p.background.withValues(alpha: 0.78),
              p.pitchTurf.withValues(alpha: 0.88),
            ],
      StadiumBackdropVariant.match => dark
          ? [
              p.stadiumTop.withValues(alpha: 0.80),
              p.background.withValues(alpha: 0.72),
              p.pitchTurf.withValues(alpha: 0.84),
            ]
          : [
              p.stadiumTop.withValues(alpha: 0.92),
              p.background.withValues(alpha: 0.88),
              p.pitchTurf.withValues(alpha: 0.93),
            ],
      StadiumBackdropVariant.hub => dark
          ? [
              p.stadiumTop.withValues(alpha: 0.72),
              p.background.withValues(alpha: 0.58),
              p.pitchTurf.withValues(alpha: 0.76),
            ]
          : [
              p.stadiumTop.withValues(alpha: 0.88),
              p.background.withValues(alpha: 0.83),
              p.pitchTurf.withValues(alpha: 0.90),
            ],
      null => dark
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
    };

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
                      child: _buildBackgroundImage(p, dark),
                    ),
                  // Directional scrim keeps UI typography crisp in dark and light themes.
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: scrimStops,
                        colors: scrimColors,
                      ),
                    ),
                  ),
                  if (!isDarkArena) ...[
                    // Upper-left warm championship gold floodlight accent.
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(-0.9, -0.95),
                          radius: 1.25,
                          colors: [
                            p.gold.withValues(
                              alpha: dark
                                  ? 0.18
                                  : (isArena ? 0.12 : 0.07),
                            ),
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
                            p.accent.withValues(
                              alpha: dark
                                  ? 0.16
                                  : (isArena ? 0.10 : 0.06),
                            ),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (tunnelVignette && !isDarkArena)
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
                  if (showPitchLines && !isDarkArena)
                    CustomPaint(
                      painter: _PitchLinesPainter(
                        lineColor: p.accent.withValues(
                          alpha: isArena
                              ? (dark ? 0.05 : 0.04)
                              : (dark ? 0.11 : 0.08),
                        ),
                        accentColor: p.gold.withValues(
                          alpha: isArena
                              ? (dark ? 0.04 : 0.03)
                              : (dark ? 0.09 : 0.06),
                        ),
                      ),
                    ),
                  if (activeVariant != null &&
                      !isDarkArena &&
                      activeVariant != StadiumBackdropVariant.match)
                    _SkyboxFrameOverlay(
                      p: p,
                      dark: dark,
                      variant: activeVariant,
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

class _SkyboxFrameOverlay extends StatelessWidget {
  const _SkyboxFrameOverlay({
    required this.p,
    required this.dark,
    required this.variant,
  });

  final PitchColors p;
  final bool dark;
  final StadiumBackdropVariant variant;

  @override
  Widget build(BuildContext context) {
    final ledFactor = switch (variant) {
      StadiumBackdropVariant.arena => dark ? 1.0 : 0.36,
      StadiumBackdropVariant.match => dark ? 0.78 : 0.28,
      StadiumBackdropVariant.hub => dark ? 0.85 : 0.30,
    };
    final ceilingAlpha = switch (variant) {
      StadiumBackdropVariant.arena => dark ? 0.48 : 0.10,
      StadiumBackdropVariant.match => dark ? 0.32 : 0.06,
      StadiumBackdropVariant.hub => dark ? 0.26 : 0.05,
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        // Soft VIP skybox ceiling shadow.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.22, 0.42],
              colors: [
                Colors.black.withValues(alpha: ceilingAlpha),
                Colors.black.withValues(alpha: ceilingAlpha * 0.33),
                Colors.transparent,
              ],
            ),
          ),
        ),
        // Edge light accents scaled per backdrop variant.
        CustomPaint(
          painter: _SkyboxLedPainter(
            leftLedColor: PitchColors.goldBright,
            rightLedColor: p.accent,
            topRimColor: dark ? Colors.white : p.border,
            ledFactor: ledFactor,
            dark: dark,
            variant: variant,
          ),
        ),
      ],
    );
  }
}

class _SkyboxLedPainter extends CustomPainter {
  const _SkyboxLedPainter({
    required this.leftLedColor,
    required this.rightLedColor,
    required this.topRimColor,
    required this.ledFactor,
    required this.dark,
    required this.variant,
  });

  final Color leftLedColor;
  final Color rightLedColor;
  final Color topRimColor;
  final double ledFactor;
  final bool dark;
  final StadiumBackdropVariant variant;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final glowWidth = switch (variant) {
      StadiumBackdropVariant.arena => 22.0,
      StadiumBackdropVariant.match => 14.0,
      StadiumBackdropVariant.hub => 16.0,
    };
    final leftAlpha = switch (variant) {
      StadiumBackdropVariant.arena => 0.18,
      StadiumBackdropVariant.match => 0.16,
      StadiumBackdropVariant.hub => 0.11,
    };
    final rightAlpha = switch (variant) {
      StadiumBackdropVariant.arena => 0.16,
      StadiumBackdropVariant.match => 0.15,
      StadiumBackdropVariant.hub => 0.11,
    };

    // Soft ambient inward edge glow complementing the skybox imagery.
    final leftGlowRect = Rect.fromLTWH(0, 0, glowWidth, size.height);
    final leftGlow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          leftLedColor.withValues(alpha: leftAlpha * ledFactor),
          leftLedColor.withValues(alpha: 0.0),
        ],
      ).createShader(leftGlowRect);
    canvas.drawRect(leftGlowRect, leftGlow);

    final rightGlowRect = Rect.fromLTWH(
      size.width - glowWidth,
      0,
      glowWidth,
      size.height,
    );
    final rightGlow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerRight,
        end: Alignment.centerLeft,
        colors: [
          rightLedColor.withValues(alpha: rightAlpha * ledFactor),
          rightLedColor.withValues(alpha: 0.0),
        ],
      ).createShader(rightGlowRect);
    canvas.drawRect(rightGlowRect, rightGlow);

    if (variant == StadiumBackdropVariant.match) {
      // Crisp 2.5px edge light strips at the extreme borders so the board keeps
      // 100% width with a clean center.
      final margin = size.height * 0.08;
      final lineHeight = size.height - margin * 2;
      if (lineHeight > 0) {
        final leftLineRect = Rect.fromLTWH(0, margin, 2.5, lineHeight);
        canvas.drawRect(
          leftLineRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.18, 0.82, 1.0],
              colors: [
                leftLedColor.withValues(alpha: 0.0),
                leftLedColor.withValues(alpha: 0.62 * ledFactor),
                leftLedColor.withValues(alpha: 0.48 * ledFactor),
                leftLedColor.withValues(alpha: 0.0),
              ],
            ).createShader(leftLineRect),
        );

        final rightLineRect = Rect.fromLTWH(
          size.width - 2.5,
          margin,
          2.5,
          lineHeight,
        );
        canvas.drawRect(
          rightLineRect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.18, 0.82, 1.0],
              colors: [
                rightLedColor.withValues(alpha: 0.0),
                rightLedColor.withValues(alpha: 0.60 * ledFactor),
                rightLedColor.withValues(alpha: 0.46 * ledFactor),
                rightLedColor.withValues(alpha: 0.0),
              ],
            ).createShader(rightLineRect),
        );
      }
    }

    if (variant == StadiumBackdropVariant.arena) {
      // Subtle arched canopy rim highlight near top.
      final arcPath = Path()
        ..moveTo(0, 18)
        ..quadraticBezierTo(size.width * 0.5, 2, size.width, 18);
      canvas.drawPath(
        arcPath,
        Paint()
          ..color = topRimColor.withValues(alpha: dark ? 0.14 : 0.20)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkyboxLedPainter oldDelegate) =>
      oldDelegate.leftLedColor != leftLedColor ||
      oldDelegate.rightLedColor != rightLedColor ||
      oldDelegate.topRimColor != topRimColor ||
      oldDelegate.ledFactor != ledFactor ||
      oldDelegate.dark != dark ||
      oldDelegate.variant != variant;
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
    final effectiveBorder = borderColor ??
        (dark ? Colors.white.withValues(alpha: 0.14) : p.border);
    final effectiveBg =
        backgroundColor ??
        (dark
            ? PitchColors.vipGlassSurface.withValues(alpha: 0.86)
            : p.surface.withValues(alpha: 0.94));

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
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.28, 1.0],
                      colors: [
                        Colors.white.withValues(alpha: dark ? 0.06 : 0.35),
                        Colors.transparent,
                        Colors.black.withValues(alpha: dark ? 0.14 : 0.02),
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
              height: 1.3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        (glowColor ?? Colors.white).withValues(
                          alpha: dark ? 0.42 : 0.26,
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
    this.lipColor,
    this.lipHeight = 3.0,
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
  final Color? lipColor;
  final double lipHeight;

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
        widget.lipColor ??
        Color.lerp(bottom, Colors.black, 0.38) ??
        const Color(0xFF4A8500);

    final radius = BorderRadius.circular(18);
    final baseLip = widget.lipHeight.clamp(1.5, 8.0);
    final pressOffset = (_pressed && enabled && !disableAnimations)
        ? (baseLip * 0.5)
        : 0.0;
    final bottomLipPadding = (_pressed && enabled && !disableAnimations)
        ? (baseLip * 0.5)
        : baseLip;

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
                  color: top.withValues(alpha: dark ? 0.34 : 0.18),
                  blurRadius: baseLip >= 4.5 ? 22 : 16,
                  offset: Offset(0, baseLip >= 4.5 ? 8 : 6),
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

/// Thin gold-to-cyan VIP specular hairline divider for transparent AppBars.
class MatchdayAppBarHairline extends StatelessWidget
    implements PreferredSizeWidget {
  const MatchdayAppBarHairline({super.key}) : _edgeToEdge = false;

  /// Full-width 1px gold/border/cyan divider used on bot menu AppBars.
  const MatchdayAppBarHairline.edgeToEdge({super.key}) : _edgeToEdge = true;

  final bool _edgeToEdge;

  @override
  Size get preferredSize => Size.fromHeight(_edgeToEdge ? 1.0 : 1.2);

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_edgeToEdge) {
      return Container(
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              PitchColors.goldBright.withValues(alpha: dark ? 0.55 : 0.34),
              p.border.withValues(alpha: dark ? 0.65 : 0.85),
              p.accent.withValues(alpha: dark ? 0.55 : 0.34),
            ],
          ),
        ),
      );
    }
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

/// Wraps a screen in Option D's VIP stadium tunnel backdrop with a transparent
/// Scaffold so the stadium atmosphere flows edge to edge.
class MatchdayVipScaffold extends StatelessWidget {
  const MatchdayVipScaffold({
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
