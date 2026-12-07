import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import 'user_avatar_badge.dart';

/// Original geometric Linkball avatar frame around [UserAvatarBadge].
/// Falls back cleanly to plain [UserAvatarBadge] if [frameId] is empty or unknown.
class CosmeticAvatarFrame extends StatelessWidget {
  final String avatarId;
  final String frameId;
  final double radius;
  final bool showLocked;
  final CosmeticFrameDef? frameOverride;

  const CosmeticAvatarFrame({
    super.key,
    required this.avatarId,
    this.frameId = '',
    this.radius = 28,
    this.showLocked = false,
    this.frameOverride,
  });

  @override
  Widget build(BuildContext context) {
    final frame = frameOverride ?? cosmeticFrameById(frameId);
    if (frame == null) {
      return UserAvatarBadge(
        avatarId: avatarId,
        radius: radius,
        showLocked: showLocked,
      );
    }
    final outer = radius * 2.38;
    return SizedBox(
      width: outer,
      height: outer,
      child: Stack(
        alignment: Alignment.center,
        children: [
          UserAvatarBadge(
            avatarId: avatarId,
            radius: radius,
            showLocked: showLocked,
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _FramePainter(frame)),
            ),
          ),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.frame);
  final CosmeticFrameDef frame;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = size.shortestSide * 0.41;
    final primary = Color(frame.primaryColor);
    final secondary = Color(frame.secondaryColor);

    // Subtle stadium aura wash behind the ring.
    if (!frame.starter) {
      canvas.drawCircle(
        Offset(cx, cy),
        baseR + size.shortestSide * 0.05,
        Paint()
          ..color = primary.withValues(alpha: 0.22)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide * 0.08,
      );
    }

    canvas.drawCircle(
      Offset(cx, cy),
      baseR,
      Paint()
        ..color = primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * 0.075,
    );

    canvas.drawCircle(
      Offset(cx, cy),
      baseR - size.shortestSide * 0.042,
      Paint()
        ..color = secondary
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * 0.026,
    );

    canvas.drawCircle(
      Offset(cx, cy),
      baseR + size.shortestSide * 0.038,
      Paint()
        ..color = const Color(0xFF0B1210).withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    final fillSecondary = Paint()..color = secondary;
    final fillPrimary = Paint()..color = primary;
    final strokeOutline = Paint()
      ..color = const Color(0xFF0B1210)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    switch (frame.motif) {
      case 'crown':
        final w = size.width;
        final h = size.height;
        final crown = Path()
          ..moveTo(w * 0.34, h * 0.14)
          ..lineTo(w * 0.41, h * 0.04)
          ..lineTo(w * 0.50, h * 0.11)
          ..lineTo(w * 0.59, h * 0.04)
          ..lineTo(w * 0.66, h * 0.14)
          ..lineTo(w * 0.62, h * 0.20)
          ..lineTo(w * 0.38, h * 0.20)
          ..close();
        canvas.drawPath(crown, fillSecondary);
        canvas.drawPath(crown, strokeOutline);
      case 'wings':
        final w = size.width;
        final h = size.height;
        for (final sign in const [-1.0, 1.0]) {
          final xEdge = cx + sign * (baseR + w * 0.075);
          final xInner = cx + sign * (baseR - w * 0.02);
          final wing = Path()
            ..moveTo(xEdge, cy + h * 0.02)
            ..quadraticBezierTo(cx + sign * w * 0.52, cy - h * 0.24, cx + sign * w * 0.28, cy - h * 0.27)
            ..lineTo(xInner, cy - h * 0.09)
            ..close();
          canvas.drawPath(wing, fillPrimary);
          canvas.drawPath(wing, Paint()..color = secondary..style = PaintingStyle.stroke..strokeWidth = 1.4);
        }
      case 'crescent':
        final moonCenter = Offset(cx, size.height * 0.12);
        final moonR = size.shortestSide * 0.08;
        final path = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: moonCenter, radius: moonR)),
          Path()..addOval(Rect.fromCircle(center: Offset(moonCenter.dx + moonR * 0.38, moonCenter.dy - moonR * 0.08), radius: moonR * 0.78)),
        );
        canvas.drawPath(path, fillSecondary);
      case 'rays':
        for (var i = 0; i < 4; i++) {
          final angle = i * math.pi / 2;
          final tip = Offset(cx + math.cos(angle) * (baseR + size.shortestSide * 0.09), cy + math.sin(angle) * (baseR + size.shortestSide * 0.09));
          final left = Offset(cx + math.cos(angle - 0.14) * baseR, cy + math.sin(angle - 0.14) * baseR);
          final right = Offset(cx + math.cos(angle + 0.14) * baseR, cy + math.sin(angle + 0.14) * baseR);
          final ray = Path()..moveTo(tip.dx, tip.dy)..lineTo(left.dx, left.dy)..lineTo(right.dx, right.dy)..close();
          canvas.drawPath(ray, fillPrimary);
        }
      case 'crystal':
        for (final dy in [cy - baseR - size.shortestSide * 0.05, cy + baseR + size.shortestSide * 0.05]) {
          final d = size.shortestSide * 0.07;
          final gem = Path()
            ..moveTo(cx, dy - d)
            ..lineTo(cx + d * 0.75, dy)
            ..lineTo(cx, dy + d)
            ..lineTo(cx - d * 0.75, dy)
            ..close();
          canvas.drawPath(gem, fillPrimary);
          canvas.drawPath(gem, Paint()..color = secondary..style = PaintingStyle.stroke..strokeWidth = 1.2);
        }
      case 'chevrons':
        final p = Paint()
          ..color = secondary
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide * 0.042
          ..strokeCap = StrokeCap.round;
        for (final a in [math.pi * 0.25, math.pi * 0.75, math.pi * 1.25, math.pi * 1.75]) {
          final r1 = baseR - size.shortestSide * 0.01;
          final r2 = baseR + size.shortestSide * 0.075;
          canvas.drawLine(
            Offset(cx + math.cos(a) * r1, cy + math.sin(a) * r1),
            Offset(cx + math.cos(a) * r2, cy + math.sin(a) * r2),
            p,
          );
        }
      case 'waves':
        final wavePaint = Paint()
          ..color = secondary
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide * 0.045
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: baseR + size.shortestSide * 0.03),
          math.pi * 0.22,
          math.pi * 0.56,
          false,
          wavePaint,
        );
      case 'stadium':
        final dashPaint = Paint()
          ..color = secondary.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.shortestSide * 0.025;
        for (var i = 0; i < 8; i++) {
          canvas.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: baseR + size.shortestSide * 0.042),
            i * math.pi / 4 + 0.08,
            math.pi / 6,
            false,
            dashPaint,
          );
        }
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame.itemId != frame.itemId;
}
