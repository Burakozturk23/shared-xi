import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import '../models/store_collection.dart';
import '../theme/ortak_saha_theme.dart';
import 'cosmetic_frame.dart';

/// Compact thumbnail / artwork rendering an original Linkball Match VS Card.
class MatchdayVsCardArtwork extends StatelessWidget {
  final CosmeticVsCardDef card;
  final double width;
  final double height;

  const MatchdayVsCardArtwork({
    super.key,
    required this.card,
    this.width = 58,
    this.height = 72,
  });

  @override
  Widget build(BuildContext context) {
    final asset = card.assetPath;
    final secondary = Color(card.secondaryColor);
    if (asset != null && asset.isNotEmpty) {
      return SizedBox(
        width: width,
        height: height,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: secondary.withValues(alpha: 0.52),
              width: 1.2,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                asset,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => CustomPaint(
                  painter: _VsCardPainter(card, drawPlate: true),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF07110D).withValues(alpha: 0.14),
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
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CustomPaint(painter: _VsCardPainter(card, drawPlate: true)),
      ),
    );
  }
}

class _VsCardPainter extends CustomPainter {
  const _VsCardPainter(this.card, {this.drawPlate = false});
  final CosmeticVsCardDef card;
  final bool drawPlate;

  @override
  void paint(Canvas canvas, Size size) {
    final primary = Color(card.primaryColor);
    final secondary = Color(card.secondaryColor);
    final rect = Offset.zero & size;

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            primary,
            Color.lerp(primary, const Color(0xFF0A120F), 0.62) ?? primary,
          ],
        ).createShader(rect),
    );

    // Subtle stadium floodlight halo at top center.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.15, -0.85),
          radius: 1.05,
          colors: [
            secondary.withValues(alpha: card.starter ? 0.10 : 0.22),
            Colors.transparent,
          ],
        ).createShader(rect),
    );

    final accent = Paint()..color = secondary.withValues(alpha: 0.24);
    final linePaint = Paint()
      ..color = secondary.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    switch (card.pattern) {
      case 'stripes':
        canvas.drawRect(Rect.fromLTWH(size.width * 0.16, 0, size.width * 0.12, size.height), accent);
        canvas.drawRect(Rect.fromLTWH(size.width * 0.72, 0, size.width * 0.12, size.height), accent);
      case 'split':
        canvas.drawRect(Rect.fromLTWH(size.width * 0.50, 0, size.width * 0.50, size.height), accent);
      case 'chevron':
        final p1 = Path()
          ..moveTo(size.width * 0.10, size.height * 0.30)
          ..lineTo(size.width * 0.50, size.height * 0.14)
          ..lineTo(size.width * 0.90, size.height * 0.30);
        final p2 = Path()
          ..moveTo(size.width * 0.10, size.height * 0.72)
          ..lineTo(size.width * 0.50, size.height * 0.88)
          ..lineTo(size.width * 0.90, size.height * 0.72);
        canvas.drawPath(p1, linePaint);
        canvas.drawPath(p2, linePaint);
      case 'diagonal':
        final sash = Path()
          ..moveTo(0, size.height * 0.95)
          ..lineTo(size.width * 0.75, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width * 0.25, size.height)
          ..close();
        canvas.drawPath(sash, accent);
      case 'beams':
        final beam = Path()
          ..moveTo(size.width * 0.20, 0)
          ..lineTo(size.width * 0.50, size.height * 0.72)
          ..lineTo(size.width * 0.80, 0)
          ..close();
        canvas.drawPath(beam, accent);
      case 'crown':
      case 'star':
        canvas.drawCircle(
          Offset(size.width * 0.82, size.height * 0.22),
          size.shortestSide * 0.24,
          Paint()..color = secondary.withValues(alpha: 0.20),
        );
        canvas.drawCircle(
          Offset(size.width * 0.82, size.height * 0.22),
          size.shortestSide * 0.12,
          Paint()..color = secondary.withValues(alpha: 0.45),
        );
      case 'trophy':
        final leftBeam = Path()
          ..moveTo(0, 0)
          ..lineTo(size.width * 0.42, 0)
          ..lineTo(size.width * 0.65, size.height)
          ..lineTo(size.width * 0.28, size.height)
          ..close();
        final rightBeam = Path()
          ..moveTo(size.width, 0)
          ..lineTo(size.width * 0.58, 0)
          ..lineTo(size.width * 0.35, size.height)
          ..lineTo(size.width * 0.72, size.height)
          ..close();
        canvas.drawPath(leftBeam, accent);
        canvas.drawPath(rightBeam, accent);
        final cupCenter = Offset(size.width * 0.50, size.height * 0.42);
        final r = size.shortestSide * 0.22;
        final cup = Path()
          ..moveTo(cupCenter.dx - r, cupCenter.dy - r * 0.7)
          ..lineTo(cupCenter.dx + r, cupCenter.dy - r * 0.7)
          ..quadraticBezierTo(cupCenter.dx + r * 0.85, cupCenter.dy + r * 0.45, cupCenter.dx, cupCenter.dy + r * 0.6)
          ..quadraticBezierTo(cupCenter.dx - r * 0.85, cupCenter.dy + r * 0.45, cupCenter.dx - r, cupCenter.dy - r * 0.7)
          ..close();
        canvas.drawPath(cup, Paint()..color = secondary.withValues(alpha: 0.42));
        canvas.drawPath(cup, linePaint);
        canvas.drawLine(
          Offset(cupCenter.dx, cupCenter.dy + r * 0.6),
          Offset(cupCenter.dx, cupCenter.dy + r * 1.1),
          linePaint,
        );
        canvas.drawLine(
          Offset(cupCenter.dx - r * 0.5, cupCenter.dy + r * 1.1),
          Offset(cupCenter.dx + r * 0.5, cupCenter.dy + r * 1.1),
          linePaint,
        );
      default:
        canvas.drawCircle(
          Offset(size.width * 0.50, size.height * 0.50),
          size.shortestSide * 0.26,
          linePaint,
        );
    }

    // Fine editorial pitch hairline near bottom.
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.88),
      Offset(size.width * 0.92, size.height * 0.88),
      Paint()
        ..color = secondary.withValues(alpha: 0.16)
        ..strokeWidth = 1,
    );

    if (drawPlate) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(size.width * 0.14, size.height * 0.68, size.width * 0.72, size.height * 0.18),
          const Radius.circular(6),
        ),
        Paint()..color = const Color(0xFF0B1210).withValues(alpha: 0.78),
      );
    }

    final highTier = card.rarity == 'epic' || card.rarity == 'legendary';
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = card.rarity == 'legendary' ? 2.4 : 2.0;
    if (highTier) {
      borderPaint.shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          secondary,
          Colors.white.withValues(alpha: 0.75),
          secondary.withValues(alpha: 0.5),
        ],
      ).createShader(rect);
    } else {
      borderPaint.color = secondary.withValues(alpha: 0.65);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(11)),
      borderPaint,
    );
  }

  @override
  bool shouldRepaint(_VsCardPainter old) => old.card.itemId != card.itemId;
}

/// Live "Maç Kimliğim" card combining Avatar + Frame + VS Match Card + Kit swatch.
class MatchIdentityCard extends StatelessWidget {
  final String displayName;
  final String subtitle;
  final String avatarId;
  final String frameId;
  final String vsCardId;
  final String kitId;
  final bool compact;
  final String eyebrow;
  final VoidCallback? onPreviewTap;

  const MatchIdentityCard({
    super.key,
    required this.displayName,
    required this.subtitle,
    required this.avatarId,
    required this.frameId,
    required this.vsCardId,
    required this.kitId,
    this.compact = false,
    this.eyebrow = 'MAÇ KİMLİĞİM',
    this.onPreviewTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = cosmeticVsCardById(vsCardId) ?? allCosmeticVsCards.first;
    final kit = profileKit(kitId);
    final secondary = Color(card.secondaryColor);
    final radius = BorderRadius.circular(18);

    Widget previewControl() => OutlinedButton(
      key: const ValueKey('dolabim-match-preview-btn'),
      onPressed: onPreviewTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: PitchColors.dark.accent,
        side: BorderSide(color: PitchColors.dark.accent),
        backgroundColor: const Color(0xFF0B1210).withValues(alpha: 0.55),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: const Text('Maç Önizleme'),
    );

    final cardBody = LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context).scale(14) >= 19;
        final narrow = constraints.maxWidth < 305 || scaled;

        final infoColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              eyebrow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: secondary,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFFF2F6F1),
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFFC2D0C8),
              ),
            ),
            if (kit != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1210).withValues(alpha: 0.58),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Color(kit.secondary).withValues(alpha: 0.55),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(kit.primary), Color(kit.secondary)],
                          stops: const [0.5, 0.5],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        kit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: const Color(0xFFF2F6F1),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );

        return Padding(
          padding: EdgeInsets.all(compact ? 11 : 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CosmeticAvatarFrame(
                    avatarId: avatarId,
                    frameId: frameId,
                    radius: compact ? 22 : 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: infoColumn),
                  if (onPreviewTap != null && !narrow) ...[
                    const SizedBox(width: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Rakiplerin seni\nböyle görür',
                          textAlign: TextAlign.right,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: const Color(0xFFC2D0C8),
                          ),
                        ),
                        const SizedBox(height: 6),
                        previewControl(),
                      ],
                    ),
                  ],
                ],
              ),
              if (onPreviewTap != null && narrow) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Rakiplerin seni böyle görür',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFC2D0C8),
                      ),
                    ),
                    previewControl(),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );

    final asset = card.assetPath;
    if (asset != null && asset.isNotEmpty) {
      return Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: secondary.withValues(alpha: 0.56),
            width: 1.3,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16.7),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, __, ___) => CustomPaint(
                    painter: _VsCardPainter(card),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        const Color(0xFF07110D).withValues(alpha: 0.88),
                        const Color(0xFF07110D).withValues(alpha: 0.60),
                        const Color(0xFF07110D).withValues(alpha: 0.34),
                      ],
                    ),
                  ),
                ),
              ),
              cardBody,
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: radius,
      child: CustomPaint(
        painter: _VsCardPainter(card),
        child: cardBody,
      ),
    );
  }
}
