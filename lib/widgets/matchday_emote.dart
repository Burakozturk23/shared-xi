import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/cosmetics_models.dart';
import '../theme/ortak_saha_theme.dart';
import 'matchday_rarity.dart';

/// Custom-drawn Ortak Saha vector badge for an in-match emote reaction.
class MatchdayEmoteArtwork extends StatelessWidget {
  final CosmeticEmoteDef emote;
  final double size;
  final BorderRadius? borderRadius;

  const MatchdayEmoteArtwork({
    super.key,
    required this.emote,
    this.size = 56,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(size * 0.28);
    final primary = Color(emote.primaryColor);
    final secondary = Color(emote.secondaryColor);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final p = PitchColors.of(context);
    final rarity = MatchdayRarityStyle.fromKey(emote.rarity, p, dark: dark);

    return SizedBox(
      width: size,
      height: size,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: RadialGradient(
            center: const Alignment(-0.25, -0.35),
            radius: 1.05,
            colors: [
              Color.lerp(primary, secondary, 0.22) ?? primary,
              primary,
              const Color(0xFF07110D),
            ],
          ),
          border: Border.all(
            color: emote.rarity == 'standard'
                ? secondary.withValues(alpha: 0.65)
                : rarity.borderColor.withValues(alpha: 0.9),
            width: emote.rarity == 'legendary' ? 2.0 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: secondary.withValues(alpha: dark ? 0.24 : 0.16),
              blurRadius: size * 0.18,
              spreadRadius: 0.5,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _EmoteMotifPainter(emote: emote),
        ),
      ),
    );
  }
}

class _EmoteMotifPainter extends CustomPainter {
  final CosmeticEmoteDef emote;
  const _EmoteMotifPainter({required this.emote});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final r = math.min(w, h) * 0.34;
    final accent = Color(emote.secondaryColor);

    final ringPaint = Paint()
      ..color = accent.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, w * 0.032);
    canvas.drawCircle(Offset(cx, cy), r * 1.18, ringPaint);

    final fillPaint = Paint()
      ..color = accent.withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.8, w * 0.068);
    final whiteStroke = Paint()
      ..color = const Color(0xFFF8FAFC)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = math.max(1.4, w * 0.045);

    switch (emote.motif) {
      case 'handshake':
        // GG crest with twin overlapping shields + GG monogram
        final rect = Rect.fromCenter(center: Offset(cx, cy), width: r * 1.65, height: r * 1.25);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r * 0.35)), fillPaint);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(r * 0.35)), stroke);
        _drawTag(canvas, size, 'GG', accent, scale: 0.31);
        break;
      case 'var':
        final screen = Rect.fromCenter(
          center: Offset(cx, cy - r * 0.06),
          width: r * 1.7,
          height: r * 1.18,
        );
        canvas.drawRRect(RRect.fromRectAndRadius(screen, Radius.circular(r * 0.22)), fillPaint);
        canvas.drawRRect(RRect.fromRectAndRadius(screen, Radius.circular(r * 0.22)), stroke);
        canvas.drawLine(
          Offset(cx - r * 0.45, cy + r * 0.78),
          Offset(cx + r * 0.45, cy + r * 0.78),
          stroke,
        );
        _drawTag(canvas, size, 'VAR', const Color(0xFFF8FAFC), scale: 0.24);
        break;
      case 'goal':
        // Net crossbar + curling ball trajectory
        final goalPath = Path()
          ..moveTo(cx - r * 0.78, cy + r * 0.65)
          ..lineTo(cx - r * 0.78, cy - r * 0.55)
          ..lineTo(cx + r * 0.78, cy - r * 0.55)
          ..lineTo(cx + r * 0.78, cy + r * 0.65);
        canvas.drawPath(goalPath, whiteStroke);
        canvas.drawCircle(
          Offset(cx + r * 0.35, cy - r * 0.16),
          r * 0.28,
          Paint()..color = accent,
        );
        final arc = Path()
          ..moveTo(cx - r * 0.45, cy + r * 0.52)
          ..quadraticBezierTo(cx - r * 0.05, cy - r * 0.12, cx + r * 0.22, cy - r * 0.14);
        canvas.drawPath(arc, stroke);
        break;
      case 'card':
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(-0.18);
        final cardRect = Rect.fromCenter(center: Offset.zero, width: r * 1.08, height: r * 1.48);
        canvas.drawRRect(
          RRect.fromRectAndRadius(cardRect, Radius.circular(r * 0.18)),
          Paint()..color = accent,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(cardRect, Radius.circular(r * 0.18)),
          whiteStroke,
        );
        canvas.restore();
        break;
      case 'bolt':
        final bolt = Path()
          ..moveTo(cx + r * 0.18, cy - r * 0.92)
          ..lineTo(cx - r * 0.52, cy + r * 0.05)
          ..lineTo(cx + r * 0.06, cy + r * 0.05)
          ..lineTo(cx - r * 0.2, cy + r * 0.92)
          ..lineTo(cx + r * 0.54, cy - r * 0.12)
          ..lineTo(cx - r * 0.04, cy - r * 0.12)
          ..close();
        canvas.drawPath(bolt, fillPaint);
        canvas.drawPath(bolt, stroke);
        break;
      case 'clap':
        for (var i = -1; i <= 1; i++) {
          final dx = i * r * 0.42;
          final dy = i == 0 ? -r * 0.12 : r * 0.08;
          canvas.drawLine(
            Offset(cx + dx, cy - r * 0.72 + dy),
            Offset(cx + dx, cy + r * 0.28 + dy),
            stroke,
          );
        }
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, cy + r * 0.18), width: r * 1.2, height: r * 0.9),
          0,
          math.pi,
          false,
          whiteStroke,
        );
        break;
      case 'spark':
        final star = _starPath(cx, cy, 4, r * 0.92, r * 0.34);
        canvas.drawPath(star, fillPaint);
        canvas.drawPath(star, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.2, Paint()..color = const Color(0xFFF8FAFC));
        break;
      case 'sweat':
        canvas.drawCircle(Offset(cx, cy), r * 0.72, fillPaint);
        canvas.drawCircle(Offset(cx, cy), r * 0.72, stroke);
        canvas.drawLine(Offset(cx - r * 0.28, cy + r * 0.24), Offset(cx + r * 0.28, cy + r * 0.24), stroke);
        final drop = Path()
          ..moveTo(cx + r * 0.56, cy - r * 0.84)
          ..quadraticBezierTo(cx + r * 0.85, cy - r * 0.32, cx + r * 0.56, cy - r * 0.24)
          ..quadraticBezierTo(cx + r * 0.28, cy - r * 0.32, cx + r * 0.56, cy - r * 0.84)
          ..close();
        canvas.drawPath(drop, Paint()..color = const Color(0xFF38BDF8));
        break;
      case 'shades':
        final l = Rect.fromCenter(center: Offset(cx - r * 0.42, cy - r * 0.08), width: r * 0.68, height: r * 0.46);
        final rr = Rect.fromCenter(center: Offset(cx + r * 0.42, cy - r * 0.08), width: r * 0.68, height: r * 0.46);
        canvas.drawRRect(RRect.fromRectAndRadius(l, Radius.circular(r * 0.14)), Paint()..color = accent);
        canvas.drawRRect(RRect.fromRectAndRadius(rr, Radius.circular(r * 0.14)), Paint()..color = accent);
        canvas.drawLine(Offset(cx - r * 0.08, cy - r * 0.1), Offset(cx + r * 0.08, cy - r * 0.1), whiteStroke);
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, cy + r * 0.36), width: r * 0.75, height: r * 0.4),
          0.15,
          math.pi - 0.3,
          false,
          whiteStroke,
        );
        break;
      case 'clock':
        canvas.drawCircle(Offset(cx, cy), r * 0.78, fillPaint);
        canvas.drawCircle(Offset(cx, cy), r * 0.78, stroke);
        canvas.drawLine(Offset(cx, cy), Offset(cx, cy - r * 0.45), whiteStroke);
        canvas.drawLine(Offset(cx, cy), Offset(cx + r * 0.38, cy + r * 0.12), stroke);
        break;
      case 'target':
        canvas.drawCircle(Offset(cx, cy), r * 0.82, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.44, whiteStroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.18, Paint()..color = accent);
        break;
      case 'smirk':
        canvas.drawCircle(Offset(cx, cy), r * 0.74, fillPaint);
        canvas.drawCircle(Offset(cx, cy), r * 0.74, stroke);
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx + r * 0.08, cy + r * 0.18), width: r * 0.76, height: r * 0.46),
          0.25,
          math.pi * 0.65,
          false,
          whiteStroke,
        );
        break;
      case 'lion':
      case 'crown':
        final crown = Path()
          ..moveTo(cx - r * 0.76, cy + r * 0.5)
          ..lineTo(cx - r * 0.76, cy - r * 0.35)
          ..lineTo(cx - r * 0.34, cy + r * 0.05)
          ..lineTo(cx, cy - r * 0.65)
          ..lineTo(cx + r * 0.34, cy + r * 0.05)
          ..lineTo(cx + r * 0.76, cy - r * 0.35)
          ..lineTo(cx + r * 0.76, cy + r * 0.5)
          ..close();
        canvas.drawPath(crown, fillPaint);
        canvas.drawPath(crown, stroke);
        break;
      case 'eagle':
        final wings = Path()
          ..moveTo(cx - r * 0.88, cy - r * 0.32)
          ..lineTo(cx - r * 0.25, cy - r * 0.08)
          ..lineTo(cx, cy - r * 0.58)
          ..lineTo(cx + r * 0.25, cy - r * 0.08)
          ..lineTo(cx + r * 0.88, cy - r * 0.32)
          ..lineTo(cx + r * 0.45, cy + r * 0.46)
          ..lineTo(cx, cy + r * 0.22)
          ..lineTo(cx - r * 0.45, cy + r * 0.46)
          ..close();
        canvas.drawPath(wings, fillPaint);
        canvas.drawPath(wings, stroke);
        break;
      case 'wave':
        for (var i = 0; i < 2; i++) {
          final dy = (i - 0.5) * r * 0.58;
          final p = Path()
            ..moveTo(cx - r * 0.78, cy + dy)
            ..quadraticBezierTo(cx - r * 0.35, cy + dy - r * 0.36, cx, cy + dy)
            ..quadraticBezierTo(cx + r * 0.35, cy + dy + r * 0.36, cx + r * 0.78, cy + dy);
          canvas.drawPath(p, i == 0 ? stroke : whiteStroke);
        }
        break;
      case 'crescent':
        canvas.drawCircle(Offset(cx - r * 0.14, cy), r * 0.66, Paint()..color = accent);
        canvas.drawCircle(
          Offset(cx + r * 0.08, cy),
          r * 0.52,
          Paint()..color = Color(emote.primaryColor),
        );
        final miniStar = _starPath(cx + r * 0.38, cy, 5, r * 0.28, r * 0.12);
        canvas.drawPath(miniStar, Paint()..color = accent);
        break;
      case 'star':
      default:
        final p = _starPath(cx, cy, 5, r * 0.85, r * 0.38);
        canvas.drawPath(p, fillPaint);
        canvas.drawPath(p, stroke);
        break;
    }
  }

  void _drawTag(Canvas canvas, Size size, String text, Color color, {required double scale}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: math.max(8, size.width * scale),
          fontWeight: FontWeight.w900,
          letterSpacing: -0.3,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
  }

  Path _starPath(double cx, double cy, int points, double outerR, double innerR) {
    final path = Path();
    final step = math.pi / points;
    for (var i = 0; i < points * 2; i++) {
      final rad = i.isEven ? outerR : innerR;
      final angle = -math.pi / 2 + i * step;
      final x = cx + math.cos(angle) * rad;
      final y = cy + math.sin(angle) * rad;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _EmoteMotifPainter oldDelegate) =>
      oldDelegate.emote.itemId != emote.itemId ||
      oldDelegate.emote.primaryColor != emote.primaryColor ||
      oldDelegate.emote.secondaryColor != emote.secondaryColor;
}

/// Interactive 6-slot emote loadout editor in Dolabım -> Tepkiler.
class MatchdayEmoteDeckPanel extends StatefulWidget {
  final List<String> loadout;
  final List<CosmeticEmoteDef> emotes;
  final bool busy;
  final Future<void> Function(List<String> nextLoadout) onSaveLoadout;

  const MatchdayEmoteDeckPanel({
    super.key,
    required this.loadout,
    required this.emotes,
    required this.busy,
    required this.onSaveLoadout,
  });

  @override
  State<MatchdayEmoteDeckPanel> createState() => _MatchdayEmoteDeckPanelState();
}

class _MatchdayEmoteDeckPanelState extends State<MatchdayEmoteDeckPanel> {
  int? _swapIndex;

  @override
  void didUpdateWidget(covariant MatchdayEmoteDeckPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_swapIndex != null && _swapIndex! >= widget.loadout.length) {
      _swapIndex = null;
    }
  }

  Future<void> _tapSlot(int index) async {
    if (widget.busy || index >= widget.loadout.length) return;
    if (_swapIndex == null) {
      setState(() => _swapIndex = index);
      return;
    }
    final first = _swapIndex!;
    setState(() => _swapIndex = null);
    if (first == index || first >= widget.loadout.length) return;
    final next = List<String>.from(widget.loadout);
    final tmp = next[first];
    next[first] = next[index];
    next[index] = tmp;
    await widget.onSaveLoadout(next);
  }

  Future<void> _removeSlot(int index) async {
    if (widget.busy || index >= widget.loadout.length || widget.loadout.length <= 1) {
      return;
    }
    setState(() => _swapIndex = null);
    final next = List<String>.from(widget.loadout)..removeAt(index);
    await widget.onSaveLoadout(next);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final swapActive = _swapIndex != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MAÇ İÇİ TEPKİ DESTESİ (${widget.loadout.length}/$maxEmoteLoadout)',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: p.accent,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      swapActive
                          ? 'Yer değiştirmek için ikinci bir dolu yuvaya dokun.'
                          : 'Maçta hızlı göndermek için 6’ya kadar tepki seç. Sırayı değiştirmek için dokun.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (swapActive)
                TextButton(
                  onPressed: () => setState(() => _swapIndex = null),
                  child: const Text('İptal'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final cols = w < 380 ? 3 : 6;
              final tileW = (w - (cols - 1) * 8) / cols;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < maxEmoteLoadout; i++)
                    SizedBox(
                      width: tileW,
                      child: _buildSlotTile(context, p, dark, i),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSlotTile(BuildContext context, PitchColors p, bool dark, int index) {
    final filled = index < widget.loadout.length;
    if (!filled) {
      return Container(
        key: ValueKey('emote-slot-$index'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: p.raised.withValues(alpha: dark ? 0.45 : 0.65),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: p.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline_rounded, size: 22, color: p.muted),
            const SizedBox(height: 4),
            Text(
              'Boş #${index + 1}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: p.muted,
              ),
            ),
          ],
        ),
      );
    }

    final id = widget.loadout[index];
    final emote = cosmeticEmoteById(id, widget.emotes) ?? allCosmeticEmotes.first;
    final selected = _swapIndex == index;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          key: ValueKey('emote-slot-$index'),
          onTap: widget.busy ? null : () => _tapSlot(index),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
            decoration: BoxDecoration(
              color: selected ? p.tint : p.raised,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.accent : p.border,
                width: selected ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MatchdayEmoteArtwork(emote: emote, size: 38),
                const SizedBox(height: 5),
                Text(
                  emote.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.loadout.length > 1)
          Positioned(
            top: -5,
            right: -4,
            child: InkWell(
              key: ValueKey('emote-slot-remove-$id'),
              onTap: widget.busy ? null : () => _removeSlot(index),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.border),
                ),
                child: Icon(Icons.close_rounded, size: 13, color: p.muted),
              ),
            ),
          ),
      ],
    );
  }
}

/// Anchored live match reaction picker popover with mute toggle & cooldown.
class MatchdayEmotePickerOverlay extends StatelessWidget {
  final List<String> loadout;
  final List<CosmeticEmoteDef> emotes;
  final bool muted;
  final int cooldownRemainingMs;
  final bool sending;
  final ValueChanged<String> onSelectEmote;
  final VoidCallback onToggleMute;
  final VoidCallback onClose;

  const MatchdayEmotePickerOverlay({
    super.key,
    required this.loadout,
    this.emotes = allCosmeticEmotes,
    required this.muted,
    this.cooldownRemainingMs = 0,
    this.sending = false,
    required this.onSelectEmote,
    required this.onToggleMute,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final items = (loadout.isEmpty ? defaultEmoteLoadout : loadout).take(maxEmoteLoadout).toList();
    final onCooldown = cooldownRemainingMs > 0;
    final canSend = !onCooldown && !sending;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 344),
      child: Material(
        color: p.glass,
        elevation: 10,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      onCooldown
                          ? 'Bekleme: ${(cooldownRemainingMs / 1000).ceil()} sn'
                          : 'Maç İçi Tepki',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: onCooldown ? p.gold : p.text,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('match-emote-mute-btn'),
                    onPressed: onToggleMute,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      muted ? Icons.volume_off_rounded : Icons.notifications_active_outlined,
                      size: 16,
                      color: muted ? p.error : p.accent,
                    ),
                    label: Text(
                      muted ? 'Sesi Aç' : 'Sustur',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: muted ? p.error : p.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    tooltip: 'Kapat',
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = items.length <= 2 ? 2 : 3;
                  final tileW = (constraints.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in items)
                        () {
                          final emote = cosmeticEmoteById(id, emotes) ?? allCosmeticEmotes.first;
                          return SizedBox(
                            width: tileW,
                            child: InkWell(
                              key: ValueKey('match-emote-pick-$id'),
                              onTap: canSend ? () => onSelectEmote(id) : null,
                              borderRadius: BorderRadius.circular(14),
                              child: Opacity(
                                opacity: canSend ? 1.0 : 0.48,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: p.raised,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      MatchdayEmoteArtwork(emote: emote, size: 38),
                                      const SizedBox(height: 4),
                                      Text(
                                        emote.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }(),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating non-blocking match reaction bubble with finite entrance motion.
class MatchdayEmoteToast extends StatelessWidget {
  final String emoteId;
  final String senderName;
  final bool isMine;
  final int seq;
  final List<CosmeticEmoteDef> emotes;

  const MatchdayEmoteToast({
    super.key,
    required this.emoteId,
    required this.senderName,
    required this.isMine,
    required this.seq,
    this.emotes = allCosmeticEmotes,
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final emote = cosmeticEmoteById(emoteId, emotes) ?? allCosmeticEmotes.first;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final accent = Color(emote.secondaryColor);

    Widget bubble = Container(
      key: const ValueKey('match-emote-bubble'),
      constraints: const BoxConstraints(maxWidth: 260),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.glass,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.72), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MatchdayEmoteArtwork(emote: emote, size: 38),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMine ? 'SEN' : senderName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isMine ? p.limeInk : p.accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  emote.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!reduce) {
      bubble = TweenAnimationBuilder<double>(
        key: ValueKey('match-emote-anim-$seq'),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (context, t, child) {
          final opacity = t.clamp(0.0, 1.0);
          final scale = 0.85 + 0.15 * t;
          return Opacity(
            opacity: opacity,
            child: Transform.scale(scale: scale, child: child),
          );
        },
        child: bubble,
      );
    }

    return IgnorePointer(child: bubble);
  }
}
