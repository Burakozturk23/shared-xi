import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../models/cosmetics_models.dart';
import '../theme/ortak_saha_theme.dart';
import 'cosmetic_frame.dart';

/// Circular Victory Celebration emblem artwork (WebP or procedural Ortak Saha fallback).
class MatchdayVictoryEmblemArtwork extends StatelessWidget {
  final CosmeticVictoryDef victory;
  final double size;

  const MatchdayVictoryEmblemArtwork({
    super.key,
    required this.victory,
    this.size = 64,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = Color(victory.secondaryColor);
    final primary = Color(victory.primaryColor);
    final asset = victory.assetPath;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    secondary.withValues(alpha: 0.34),
                    primary.withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                  stops: const [0.35, 0.75, 1.0],
                ),
              ),
            ),
          ),
          Container(
            width: size * 0.90,
            height: size * 0.90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0A1410),
              border: Border.all(
                color: secondary.withValues(alpha: 0.72),
                width: 1.6,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: asset != null && asset.isNotEmpty
                ? Image.asset(
                    asset,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, __, ___) => CustomPaint(
                      painter: _VictoryEmblemPainter(victory),
                    ),
                  )
                : CustomPaint(painter: _VictoryEmblemPainter(victory)),
          ),
        ],
      ),
    );
  }
}

/// Bounded one-shot Post-Match Victory Celebration overlay / preview scene.
/// Runs a finite 2200ms TweenAnimationBuilder and respects reduce-motion.
class MatchdayVictoryScene extends StatefulWidget {
  final String? victoryId;
  final String winnerName;
  final String avatarId;
  final String frameId;
  final bool viewerWon;
  final String? scoreLine;
  final VoidCallback? onDismiss;
  final bool isFullscreen;
  final bool playAudio;
  final String? audioEventId;

  const MatchdayVictoryScene({
    super.key,
    required this.victoryId,
    required this.winnerName,
    required this.avatarId,
    required this.frameId,
    this.viewerWon = true,
    this.scoreLine,
    this.onDismiss,
    this.isFullscreen = false,
    this.playAudio = false,
    this.audioEventId,
  });

  @override
  State<MatchdayVictoryScene> createState() => _MatchdayVictorySceneState();

  Widget _buildBody(BuildContext context) {
    final victory = cosmeticVictoryById(victoryId) ?? allCosmeticVictories.first;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      return _buildScene(context, victory, 1.0);
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey('victory-anim-${victory.itemId}-${viewerWon ? 'win' : 'rival'}'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 2200),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => _buildScene(context, victory, progress),
    );
  }

  Widget _buildScene(
    BuildContext context,
    CosmeticVictoryDef victory,
    double t,
  ) {
    final secondary = Color(victory.secondaryColor);
    final primary = Color(victory.primaryColor);
    final introScale = 0.88 + 0.12 * Curves.easeOutBack.transform(t.clamp(0.0, 1.0));
    final eyebrow = viewerWon
        ? 'GALİBİYET KUTLAMASI'
        : 'RAKİBİN ZAFER KUTLAMASI';
    final headline = viewerWon
        ? 'ZAFER SENİN!'
        : '$winnerName KAZANDI';
    final sub = scoreLine != null && scoreLine!.isNotEmpty
        ? '${victory.title} · $scoreLine'
        : victory.title;

    final cardContent = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 372),
      child: Container(
        margin: EdgeInsets.symmetric(
          horizontal: isFullscreen ? 20 : 12,
          vertical: isFullscreen ? 20 : 10,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: isFullscreen ? 22 : 16,
          vertical: isFullscreen ? 22 : 16,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.lerp(primary, const Color(0xFF0A1410), 0.56) ?? primary,
              const Color(0xFF09120E),
            ],
          ),
          border: Border.all(
            color: (viewerWon ? secondary : const Color(0xFF94A3B8))
                .withValues(alpha: 0.72),
            width: 1.6,
          ),
          boxShadow: [
            BoxShadow(
              color: secondary.withValues(alpha: 0.24),
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (viewerWon ? secondary : const Color(0xFF64748B))
                      .withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (viewerWon ? secondary : const Color(0xFF94A3B8))
                        .withValues(alpha: 0.58),
                  ),
                ),
                child: Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: viewerWon ? secondary : const Color(0xFFE2E8F0),
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              SizedBox(height: isFullscreen ? 14 : 10),
              Transform.scale(
                scale: introScale,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    MatchdayVictoryEmblemArtwork(
                      victory: victory,
                      size: isFullscreen ? 124 : 92,
                    ),
                    Positioned(
                      bottom: 0,
                      child: CosmeticAvatarFrame(
                        avatarId: avatarId,
                        frameId: frameId,
                        radius: isFullscreen ? 24 : 18,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: isFullscreen ? 14 : 10),
              Text(
                headline,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFFF8FAF9),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                sub,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: const Color(0xFFC5D5CC),
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (onDismiss != null) ...[
                const SizedBox(height: 14),
                FilledButton(
                  key: const ValueKey('victory-overlay-dismiss-btn'),
                  onPressed: onDismiss,
                  style: FilledButton.styleFrom(
                    backgroundColor: viewerWon
                        ? PitchColors.lime
                        : const Color(0xFF1E293B),
                    foregroundColor: viewerWon
                        ? PitchColors.onAction
                        : const Color(0xFFF8FAFC),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                  ),
                  child: const Text(
                    'Devam Et',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final inner = Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF060C09)
                    .withValues(alpha: isFullscreen ? 0.84 : 0.72),
                gradient: RadialGradient(
                  radius: 0.95,
                  colors: [
                    secondary.withValues(alpha: viewerWon ? 0.22 : 0.12),
                    const Color(0xFF060C09)
                        .withValues(alpha: isFullscreen ? 0.90 : 0.78),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _VictoryParticlesPainter(
                victory: victory,
                progress: t,
              ),
            ),
          ),
        ),
        Center(child: cardContent),
      ],
    );

    if (onDismiss == null) {
      return inner;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismiss,
      child: inner,
    );
  }
}

class _MatchdayVictorySceneState extends State<MatchdayVictoryScene> {
  void _triggerAudioIfNeeded() {
    if (!widget.playAudio) return;
    unawaited(
      AppFeedback.victoryCelebration(
        victoryId: widget.victoryId,
        viewerWon: widget.viewerWon,
        eventId: widget.audioEventId,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _triggerAudioIfNeeded();
  }

  @override
  void didUpdateWidget(covariant MatchdayVictoryScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playAudio &&
        (!oldWidget.playAudio ||
            widget.audioEventId != oldWidget.audioEventId)) {
      _triggerAudioIfNeeded();
    }
  }

  @override
  Widget build(BuildContext context) => widget._buildBody(context);
}

/// Launches an interactive full-screen preview dialog of a Victory Celebration.
Future<void> showMatchdayVictoryFullscreenPreview(
  BuildContext context, {
  required String victoryId,
  required String winnerName,
  required String avatarId,
  required String frameId,
  bool viewerWon = true,
  String? scoreLine,
}) {
  final previewEventId =
      'preview:$victoryId:${DateTime.now().microsecondsSinceEpoch}';
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierColor: Colors.black87,
    builder: (dialogCtx) => Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: MatchdayVictoryScene(
        key: const ValueKey('victory-fullscreen-scene'),
        victoryId: victoryId,
        winnerName: winnerName,
        avatarId: avatarId,
        frameId: frameId,
        viewerWon: viewerWon,
        scoreLine: scoreLine,
        isFullscreen: true,
        playAudio: true,
        audioEventId: previewEventId,
        onDismiss: () => Navigator.of(dialogCtx).pop(),
      ),
    ),
  );
}

class _VictoryEmblemPainter extends CustomPainter {
  const _VictoryEmblemPainter(this.victory);
  final CosmeticVictoryDef victory;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final primary = Color(victory.primaryColor);
    final secondary = Color(victory.secondaryColor);
    final center = Offset(size.width / 2, size.height / 2);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(primary, secondary, 0.25) ?? primary,
            const Color(0xFF08110D),
          ],
        ).createShader(rect),
    );

    final rayPaint = Paint()
      ..color = secondary.withValues(alpha: 0.45)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = (math.pi * 2 / 8) * i;
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * (size.width * 0.18),
        center + Offset(math.cos(angle), math.sin(angle)) * (size.width * 0.42),
        rayPaint,
      );
    }

    canvas.drawCircle(
      center,
      size.width * 0.18,
      Paint()..color = secondary,
    );
  }

  @override
  bool shouldRepaint(covariant _VictoryEmblemPainter oldDelegate) =>
      oldDelegate.victory.itemId != victory.itemId;
}

class _VictoryParticlesPainter extends CustomPainter {
  const _VictoryParticlesPainter({
    required this.victory,
    required this.progress,
  });

  final CosmeticVictoryDef victory;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final secondary = Color(victory.secondaryColor);
    final primary = Color(victory.primaryColor);
    final center = Offset(size.width / 2, size.height * 0.42);
    final p = progress.clamp(0.0, 1.0);
    final fade = (1.0 - (p - 0.72).clamp(0.0, 0.28) / 0.28).clamp(0.25, 1.0);

    // Searchlight cones or sonic shockwave ring depending on effect.
    if (victory.effect == 'waves' || victory.effect == 'burst') {
      final waveRadius = math.max(size.width, size.height) * 0.55 * p;
      canvas.drawCircle(
        center,
        waveRadius,
        Paint()
          ..color = secondary.withValues(alpha: 0.26 * (1.0 - p))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.0,
      );
    } else if (victory.effect == 'beams') {
      final beamAlpha = 0.22 * fade;
      for (final xSign in [-1.0, 1.0]) {
        final beam = Path()
          ..moveTo(size.width * 0.5 + xSign * size.width * 0.36, 0)
          ..lineTo(center.dx - size.width * 0.08 * xSign, size.height)
          ..lineTo(center.dx + size.width * 0.14 * xSign, size.height)
          ..close();
        canvas.drawPath(
          beam,
          Paint()..color = secondary.withValues(alpha: beamAlpha),
        );
      }
    }

    // 28 deterministic seeded particles matched to effect motif.
    final count = 28;
    for (var i = 0; i < count; i++) {
      final seed = (i * 0.61803398875) % 1.0;
      final angle = seed * math.pi * 2;
      final speed = 0.45 + ((i * 7) % 11) / 11.0;
      final dist = (size.shortestSide * 0.12 +
              size.longestSide * 0.44 * speed * Curves.easeOutQuad.transform(p)) %
          (size.longestSide * 0.62);
      final driftY = victory.effect == 'confetti' || victory.effect == 'feathers'
          ? 32.0 * p * p
          : victory.effect == 'ember'
              ? -36.0 * p
              : 0.0;
      final pos = Offset(
        center.dx + math.cos(angle) * dist,
        center.dy + math.sin(angle) * dist + driftY,
      );
      final color = i.isEven
          ? secondary.withValues(alpha: 0.78 * fade)
          : (Color.lerp(primary, secondary, 0.55) ?? secondary)
              .withValues(alpha: 0.72 * fade);

      if (victory.effect == 'bolts') {
        final tail = pos - Offset(math.cos(angle), math.sin(angle)) * 12;
        canvas.drawLine(
          tail,
          pos,
          Paint()
            ..color = color
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round,
        );
      } else if (victory.effect == 'confetti' || victory.effect == 'feathers') {
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(angle + p * 4.2);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-4.5, -2.0, 9, 4),
            const Radius.circular(1.5),
          ),
          Paint()..color = color,
        );
        canvas.restore();
      } else {
        canvas.drawCircle(pos, 2.2 + (i % 3) * 1.1, Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _VictoryParticlesPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.victory.itemId != victory.itemId;
}
