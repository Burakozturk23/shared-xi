import 'package:flutter/material.dart';

import '../data/build_xi_formations.dart';
import '../models/squad_challenge.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/stadium_backdrop.dart';

class BuildXiFormationSelectionPage extends StatelessWidget {
  const BuildXiFormationSelectionPage({
    super.key,
    required this.theme,
    required this.catalog,
  });
  final SquadTheme theme;
  final SquadCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return ManagerVipScaffold(
      variant: StadiumBackdropVariant.hub,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Dizilişini seç'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            MatchdayVipPanel(
              accentColor: p.accent,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    theme.name,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ManagerTag('Antrenman', active: true),
                      ManagerTag('160 kadro kredisi'),
                      ManagerTag('Süre sınırı yok'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            for (final f in catalog.formations.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _formationCard(context, f),
              ),
          ],
        ),
      ),
    );
  }

  Widget _formationCard(BuildContext context, Formation f) {
    final p = PitchColors.of(context);
    return MatchdayVipPanel(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: () => Navigator.of(context).pop(f),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.name,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '11 oyuncu · Bağ kur, bütçeyi yönet',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: '${f.name} diziliş önizlemesi',
            child: ExcludeSemantics(child: _MiniFormationPitch(formation: f)),
          ),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
    );
  }
}

class _MiniFormationPitch extends StatelessWidget {
  const _MiniFormationPitch({required this.formation});
  final Formation formation;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 54,
      height: 68,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(11),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xE80C261D), Color(0xE8081914)]
              : const [Color(0xFFE3F2EA), Color(0xFFD5EADF)],
        ),
        border: Border.all(
          color: dark
              ? p.accent.withValues(alpha: 0.34)
              : const Color(0xFF2B7A54).withValues(alpha: 0.28),
        ),
      ),
      child: CustomPaint(
        painter: _MiniFormationPainter(
          slots: formation.slots,
          dotColor: p.accent,
          lineColor: dark
              ? Colors.white.withValues(alpha: 0.16)
              : const Color(0xFF1F6A46).withValues(alpha: 0.22),
          glow: dark,
        ),
      ),
    );
  }
}

class _MiniFormationPainter extends CustomPainter {
  const _MiniFormationPainter({
    required this.slots,
    required this.dotColor,
    required this.lineColor,
    required this.glow,
  });

  final List<FormationSlot> slots;
  final Color dotColor;
  final Color lineColor;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;

    // Subtle halfway line & center circle.
    final midY = size.height / 2;
    canvas.drawLine(Offset(4, midY), Offset(size.width - 4, midY), linePaint);
    canvas.drawCircle(Offset(size.width / 2, midY), 6, linePaint);

    final dotPaint = Paint()..color = dotColor;
    final haloPaint = Paint()..color = dotColor.withValues(alpha: 0.32);

    const padX = 7.0;
    const padY = 7.0;
    final usableW = size.width - padX * 2;
    final usableH = size.height - padY * 2;
    for (final slot in slots) {
      final dx = padX + (1.0 - slot.x).clamp(0.0, 1.0) * usableW;
      final dy = padY + (1.0 - slot.y).clamp(0.0, 1.0) * usableH;
      final center = Offset(dx, dy);
      if (glow) {
        canvas.drawCircle(center, 4.4, haloPaint);
      }
      canvas.drawCircle(center, 2.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_MiniFormationPainter old) =>
      old.slots != slots ||
      old.dotColor != dotColor ||
      old.lineColor != lineColor ||
      old.glow != glow;
}
