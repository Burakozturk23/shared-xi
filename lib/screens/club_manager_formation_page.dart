import 'package:flutter/material.dart';

import '../models/manager_formation.dart';
import '../models/manager_rating.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

class ClubManagerFormationPage extends StatelessWidget {
  const ClubManagerFormationPage({
    super.key,
    required this.difficulty,
    required this.careerBudget,
    this.selectedId,
  });
  final ManagerDifficulty difficulty;
  final int careerBudget;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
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
                    'Oyunun sahada başlar.',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ManagerTag(difficulty.label, active: true),
                      ManagerTag('Kasa $careerBudget LINK'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Sistemi seç, oyuncuları uygun mevkilerine yerleştir. '
                    'Diziliş değişince dışarıda kalan oyuncular yedeklerinde kalır.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
            for (final category in ManagerFormations.categories) ...[
              PitchSectionTitle(category),
              for (final f in ManagerFormations.all.where(
                (f) => f.category == category,
              ))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _formationCard(context, f, p, dark),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _formationCard(
    BuildContext context,
    ManagerFormation f,
    PitchColors p,
    bool dark,
  ) {
    final isSelected = selectedId == f.id;
    final dotColor = isSelected ? p.success : p.accent;
    return MatchdayVipPanel(
      accentColor: isSelected ? p.accent : null,
      padding: const EdgeInsets.all(15),
      onTap: () => Navigator.of(context).pop(f),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  f.label,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (isSelected) ...[
                ManagerTag('SEÇİLİ', active: true, color: p.success),
                const SizedBox(width: 6),
              ],
              Icon(Icons.chevron_right_rounded, color: p.muted),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            f.blurb,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final group in ['GK', 'DEF', 'MID', 'ATT'])
                ManagerTag(
                  '${ManagerFormation.groupShortLabel(group)} ${f.countGroup(group)}',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            label: '${f.label} saha dizilişi',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: dark
                        ? const [Color(0xE80C261D), Color(0xE8081914)]
                        : const [Color(0xFFE3F2EA), Color(0xFFD5EADF)],
                  ),
                  border: Border.all(
                    color: dark
                        ? dotColor.withValues(alpha: 0.28)
                        : const Color(0xFF2B7A54).withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    for (final row in f.rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final _ in row)
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: dotColor,
                                  boxShadow: dark
                                      ? [
                                          BoxShadow(
                                            color: dotColor.withValues(
                                              alpha: 0.65,
                                            ),
                                            blurRadius: 6,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
