import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../models/manager_pool.dart';
import '../models/manager_rating.dart';
import '../models/manager_season.dart';
import '../models/manager_tactics.dart';
import '../services/manager_career_store.dart';
import '../services/manager_match_service.dart';
import '../services/manager_opponent_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/club_badge.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'club_manager_match_page.dart';

class ClubManagerPrematchPage extends StatefulWidget {
  const ClubManagerPrematchPage({
    super.key,
    required this.xi,
    required this.difficulty,
    required this.budgetLink,
    required this.formationId,
    required this.fixedOpponent,
    required this.seasonId,
    required this.fixture,
    this.userName = 'Senin XI',
    this.store,
  });
  final List<ManagerPoolPlayer> xi;
  final ManagerDifficulty difficulty;
  final int budgetLink;
  final String formationId, seasonId;
  final String userName;
  final ManagerOpponent fixedOpponent;
  final SeasonFixture fixture;
  final ManagerCareerStore? store;
  @override
  State<ClubManagerPrematchPage> createState() =>
      _ClubManagerPrematchPageState();
}

class _ClubManagerPrematchPageState extends State<ClubManagerPrematchPage> {
  static const _balancedPreset = ManagerTactics();
  static const _pressPreset = ManagerTactics(
    press: .85,
    tempo: .8,
    width: .7,
  );
  static const _controlPreset = ManagerTactics(
    press: .25,
    tempo: .3,
    width: .4,
  );

  ManagerTactics _tactics = _balancedPreset;
  bool _starting = false;

  bool _isPreset(ManagerTactics preset) =>
      (_tactics.press - preset.press).abs() < 0.01 &&
      (_tactics.tempo - preset.tempo).abs() < 0.01 &&
      (_tactics.width - preset.width).abs() < 0.01;

  Future<void> _kickoff() async {
    if (_starting) return;
    setState(() => _starting = true);
    final played = await Navigator.of(context).push<bool>(
      LinkballRoute(
        builder: (_) => ClubManagerMatchPage(
          xi: widget.xi,
          difficulty: widget.difficulty,
          budgetLink: widget.budgetLink,
          formationId: widget.formationId,
          tactics: _tactics,
          opponent: widget.fixedOpponent,
          seasonId: widget.seasonId,
          userName: widget.userName,
          fixture: widget.fixture,
          store: widget.store,
        ),
      ),
    );
    if (!mounted) return;
    if (played == true) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final opponent = widget.fixedOpponent;
    final matchup = ManagerOpponentService.instance
        .matchupMultiplier(_tactics, opponent.style)
        .clamp(.88, 1.14);
    final power =
        (ManagerMatchService.instance.powerOf(widget.xi, tactics: _tactics) *
                    matchup +
                (widget.fixture.isHome ? 3 : 0))
            .clamp(40.0, 99.0);
    final matchupColor = matchup >= 1.02
        ? p.success
        : matchup <= .96
        ? p.error
        : p.accent;
    return ManagerVipScaffold(
      variant: StadiumBackdropVariant.match,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Maç planı'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            MatchdayVipPanel(
              accentColor: widget.fixture.isHome
                  ? p.accent
                  : PitchColors.goldBright,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ManagerTag('Hafta ${widget.fixture.week}/38'),
                      ManagerTag(
                        widget.fixture.isHome ? 'İç saha' : 'Deplasman',
                        active: true,
                      ),
                      ManagerTag(opponent.style.label),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      if (opponent.club case final club?) ...[
                        ClubBadge(club: club.club, size: 46),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              opponent.name,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w900),
                            ),
                            if (opponent.club case final club?) ...[
                              const SizedBox(height: 2),
                              Text(
                                '${club.league} · tüm zamanların yıldızları: '
                                '${club.forwards.take(3).join(', ')}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: p.muted),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    opponent.style.blurb,
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 14),
                  ManagerMetrics(
                    values: [
                      (label: 'Senin gücün', value: '${power.round()}'),
                      (
                        label: 'Rakip gücü',
                        value:
                            '${(opponent.basePower + (widget.fixture.isHome ? 0 : 3)).round()}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Ev sahibi avantajı güce +3 ekler.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
            const PitchSectionTitle('Taktik tahtası'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _presetChip('Dengeli', _balancedPreset),
                _presetChip('Önde baskı', _pressPreset),
                _presetChip('Kontrollü', _controlPreset),
              ],
            ),
            const SizedBox(height: 12),
            MatchdayVipPanel(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
              child: Column(
                children: [
                  _slider(
                    'Baskı',
                    _tactics.pressLabel,
                    _tactics.press,
                    (v) =>
                        setState(() => _tactics = _tactics.copyWith(press: v)),
                  ),
                  _slider(
                    'Tempo',
                    _tactics.tempoLabel,
                    _tactics.tempo,
                    (v) =>
                        setState(() => _tactics = _tactics.copyWith(tempo: v)),
                  ),
                  _slider(
                    'Genişlik',
                    _tactics.widthLabel,
                    _tactics.width,
                    (v) =>
                        setState(() => _tactics = _tactics.copyWith(width: v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            MatchdayVipPanel(
              accentColor: matchupColor,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      HubIconBox(
                        matchup >= 1.02
                            ? Icons.verified_outlined
                            : matchup <= .96
                            ? Icons.warning_amber_rounded
                            : Icons.balance_rounded,
                        color: matchupColor,
                        size: 38,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              matchup >= 1.02
                                  ? 'Planın rakibe uyumlu'
                                  : matchup <= .96
                                  ? 'Bu plan risk taşıyor'
                                  : 'Dengeli bir eşleşme',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Plan etkisi: ${_effect(matchup) >= 0 ? '+' : '−'}%${_effect(matchup).abs()} güç',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: matchupColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('${opponent.style.label}: ${opponent.style.advice}'),
                  const SizedBox(height: 8),
                  Text(
                    'Devre arasında ikinci yarı için bir karar daha vereceksin.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Galibiyet +${widget.difficulty.winBonusLink} · '
                    'beraberlik +${widget.difficulty.drawBonusLink} LINK',
                    style: TextStyle(
                      color: p.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ManagerBottomBar(
        child: PitchAction(
          label: 'Maça çık',
          icon: Icons.sports_soccer,
          busy: _starting,
          onPressed: _kickoff,
        ),
      ),
    );
  }

  Widget _presetChip(String label, ManagerTactics preset) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = _isPreset(preset);
    return ActionChip(
      label: Text(label),
      backgroundColor: active
          ? p.accent.withValues(alpha: dark ? 0.24 : 0.16)
          : (dark
                ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                : p.surface),
      side: BorderSide(
        color: active
            ? p.accent.withValues(alpha: dark ? 0.85 : 0.72)
            : (dark ? Colors.white.withValues(alpha: 0.14) : p.border),
        width: active ? 1.4 : 1.0,
      ),
      labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
        color: active ? (dark ? Colors.white : p.accent) : p.text,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onPressed: () => setState(() => _tactics = preset),
    );
  }

  /// Tactics and matchup against this opponent, as whole power percent.
  int _effect(double matchup) =>
      ((_tactics.powerMultiplier() * matchup - 1) * 100).round();

  Widget _slider(
    String label,
    String valueLabel,
    double value,
    ValueChanged<double> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          ManagerTag(valueLabel, active: true),
        ],
      ),
      Slider(value: value, divisions: 20, label: valueLabel, onChanged: change),
    ],
  );
}
