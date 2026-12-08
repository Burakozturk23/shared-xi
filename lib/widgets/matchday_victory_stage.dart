import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import '../models/store_collection.dart';
import '../theme/ortak_saha_theme.dart';
import 'cosmetic_frame.dart';

/// Compact thumbnail / artwork rendering a Post-Match Victory Stage.
class MatchdayVictoryStageArtwork extends StatelessWidget {
  final CosmeticStageDef stage;
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const MatchdayVictoryStageArtwork({
    super.key,
    required this.stage,
    this.width = 88,
    this.height = 56,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(12);
    final secondary = Color(stage.secondaryColor);
    final asset = stage.assetPath;

    return SizedBox(
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: secondary.withValues(alpha: 0.56),
            width: 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (asset != null && asset.isNotEmpty)
              Image.asset(
                asset,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) =>
                    CustomPaint(painter: _StagePainter(stage)),
              )
            else
              CustomPaint(painter: _StagePainter(stage)),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    const Color(0xFF07110D).withValues(alpha: 0.42),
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

/// Hero Post-Match Victory Stage Banner displayed for the match winner and previews.
class MatchdayVictoryStageCard extends StatelessWidget {
  final String? stageId;
  final String winnerName;
  final String avatarId;
  final String frameId;
  final String? kitId;
  final String scoreText;
  final String eyebrow;
  final String? subtitle;
  final bool compact;

  const MatchdayVictoryStageCard({
    super.key,
    required this.stageId,
    required this.winnerName,
    required this.avatarId,
    required this.frameId,
    this.kitId,
    required this.scoreText,
    this.eyebrow = 'MAÇ SONU SAHNESİ',
    this.subtitle,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final stage = cosmeticStageById(stageId) ?? allCosmeticStages.first;
    final secondary = Color(stage.secondaryColor);
    final rawKitId = kitId;
    final kit = rawKitId != null && rawKitId.isNotEmpty
        ? profileKit(rawKitId)
        : null;
    final radius = BorderRadius.circular(20);
    final asset = stage.assetPath;
    final caption = subtitle ?? stage.title;

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: secondary.withValues(alpha: 0.58),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Color(stage.primaryColor).withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.6),
        child: Stack(
          children: [
            Positioned.fill(
              child: asset != null && asset.isNotEmpty
                  ? Image.asset(
                      asset,
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (_, __, ___) =>
                          CustomPaint(painter: _StagePainter(stage)),
                    )
                  : CustomPaint(painter: _StagePainter(stage)),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      const Color(0xFF07110D).withValues(alpha: 0.88),
                      const Color(0xFF07110D).withValues(alpha: 0.62),
                      const Color(0xFF07110D).withValues(alpha: 0.36),
                    ],
                  ),
                ),
              ),
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
                final narrow = constraints.maxWidth < 295 || textScale >= 1.45;
                final scorePill = Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 10 : 12,
                    vertical: compact ? 5 : 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1411).withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: secondary.withValues(alpha: 0.72),
                    ),
                  ),
                  child: Text(
                    scoreText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: const Color(0xFFF6FAF7),
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                );

                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: secondary.withValues(alpha: 0.20),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: secondary.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            eyebrow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: secondary,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                        if (kit != null)
                          Text(
                            kit.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: const Color(0xFFC9D7CF),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: compact ? 5 : 7),
                    Text(
                      winnerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: const Color(0xFFF6FAF7),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFC5D4CC),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                );

                return Padding(
                  padding: EdgeInsets.all(compact ? 12 : 16),
                  child: narrow
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CosmeticAvatarFrame(
                                  avatarId: avatarId,
                                  frameId: frameId,
                                  radius: compact ? 21 : 25,
                                ),
                                const Spacer(),
                                Flexible(child: scorePill),
                              ],
                            ),
                            const SizedBox(height: 10),
                            details,
                          ],
                        )
                      : Row(
                          children: [
                            CosmeticAvatarFrame(
                              avatarId: avatarId,
                              frameId: frameId,
                              radius: compact ? 23 : 28,
                              animateEntrance: true,
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: details),
                            const SizedBox(width: 10),
                            scorePill,
                          ],
                        ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  const _StagePainter(this.stage);
  final CosmeticStageDef stage;

  @override
  void paint(Canvas canvas, Size size) {
    final primary = Color(stage.primaryColor);
    final secondary = Color(stage.secondaryColor);
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(primary, PitchColors.dark.stadiumTop, 0.45) ?? primary,
            primary,
            const Color(0xFF08110D),
          ],
        ).createShader(rect),
    );

    // Dual stadium searchlight cones.
    for (final originX in [size.width * 0.18, size.width * 0.82]) {
      final path = Path()
        ..moveTo(originX, 0)
        ..lineTo(originX - size.width * 0.24, size.height)
        ..lineTo(originX + size.width * 0.24, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              secondary.withValues(alpha: 0.26),
              secondary.withValues(alpha: 0.0),
            ],
          ).createShader(rect),
      );
    }

    // Horizon podium glow line & midfield arc.
    final horizonY = size.height * 0.72;
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(size.width, horizonY),
      Paint()
        ..color = secondary.withValues(alpha: 0.34)
        ..strokeWidth = 1.6,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, horizonY),
        width: math.min(size.width * 0.44, 140),
        height: 46,
      ),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = secondary.withValues(alpha: 0.38)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    if (stage.itemId == 'stage_sezon_kupa') {
      final stepPaint = Paint()..color = secondary.withValues(alpha: 0.24);
      final rimPaint = Paint()
        ..color = secondary.withValues(alpha: 0.62)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3;
      final midW = math.min(size.width * 0.22, 76.0);
      final centerRect = Rect.fromLTWH(
        size.width * 0.5 - midW * 0.5,
        horizonY - size.height * 0.14,
        midW,
        size.height * 0.14,
      );
      canvas.drawRect(centerRect, stepPaint);
      canvas.drawRect(centerRect, rimPaint);
      for (final sign in const [-1.0, 1.0]) {
        final sideRect = Rect.fromLTWH(
          size.width * 0.5 + sign * midW * 0.85 - midW * 0.35,
          horizonY - size.height * 0.08,
          midW * 0.7,
          size.height * 0.08,
        );
        canvas.drawRect(sideRect, stepPaint);
        canvas.drawRect(sideRect, rimPaint);
      }
      final sparkPaint = Paint()..color = secondary.withValues(alpha: 0.65);
      for (final pos in [
        Offset(size.width * 0.28, size.height * 0.26),
        Offset(size.width * 0.50, size.height * 0.18),
        Offset(size.width * 0.72, size.height * 0.24),
        Offset(size.width * 0.38, size.height * 0.38),
        Offset(size.width * 0.64, size.height * 0.36),
      ]) {
        canvas.drawCircle(pos, math.max(1.4, size.shortestSide * 0.025), sparkPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StagePainter oldDelegate) =>
      oldDelegate.stage.itemId != stage.itemId;
}
