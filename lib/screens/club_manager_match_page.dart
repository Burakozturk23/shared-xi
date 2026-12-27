import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/game_audio.dart';
import '../models/manager_match.dart';
import '../models/manager_pool.dart';
import '../models/manager_rating.dart';
import '../models/manager_season.dart';
import '../models/manager_tactics.dart';
import '../services/manager_career_store.dart';
import '../services/manager_match_service.dart';
import '../services/manager_roster_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';

class ClubManagerMatchPage extends StatefulWidget {
  const ClubManagerMatchPage({
    super.key,
    required this.xi,
    required this.difficulty,
    required this.budgetLink,
    required this.formationId,
    required this.opponent,
    required this.seasonId,
    required this.fixture,
    this.userName = 'Senin XI',
    this.tactics = const ManagerTactics(),
    this.store,
  });
  final List<ManagerPoolPlayer> xi;
  final ManagerDifficulty difficulty;
  final int budgetLink;
  final String formationId, seasonId;
  final String userName;
  final ManagerTactics tactics;
  final ManagerOpponent opponent;
  final SeasonFixture fixture;
  final ManagerCareerStore? store;
  @override
  State<ClubManagerMatchPage> createState() => _ClubManagerMatchPageState();
}

class _ClubManagerMatchPageState extends State<ClubManagerMatchPage> {
  /// First half, shown before the half-time decision.
  ManagerMatchResult? _halfTime;
  ManagerHalftimePlan? _plan;
  ManagerMatchResult? _result;
  ManagerCareerState? _saved;
  bool _running = true, _allowExit = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _firstHalf();
  }

  // The week's seed fixes the first half; the decision only reshapes the
  // second, so leaving and coming back cannot re-roll it.
  ManagerMatchResult _simulate(ManagerHalftimePlan plan) =>
      ManagerMatchService.instance.simulate(
        xi: widget.xi,
        difficulty: widget.difficulty,
        budgetLink: widget.budgetLink,
        tactics: widget.tactics,
        opponent: widget.opponent,
        homeName: widget.userName,
        userIsHome: widget.fixture.isHome,
        homeAdvantage: 3,
        chargeSquadCost: false,
        halftime: plan,
        seed: ManagerRoster.seedFor(
          '${widget.seasonId}:${widget.fixture.week}',
        ),
      );

  Future<void> _firstHalf() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;
    setState(() {
      _halfTime = _simulate(ManagerHalftimePlan.keep);
      _running = false;
    });
  }

  void _decide(ManagerHalftimePlan plan) {
    _plan = plan;
    _run();
  }

  Future<void> _run() async {
    if (!mounted) return;
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      // Retain the same result if persistence needs a retry.
      _result ??= _simulate(_plan ?? ManagerHalftimePlan.keep);
      _saved = await (widget.store ?? ManagerCareerStore.instance)
          .applyMatchResult(
            difficulty: widget.difficulty,
            seasonId: widget.seasonId,
            week: widget.fixture.week,
            opponentId: widget.fixture.opponentId,
            userGoals: _result!.userGoals,
            oppGoals: _result!.opponentGoals,
          );
      // Played once the result is stored; a retry of the same week stays silent.
      AppFeedback.sfx(
        _result!.userGoals > 0 ? Sfx.goal : Sfx.whistle,
        eventId: 'cm:${widget.seasonId}:${widget.fixture.week}',
      );
    } catch (e) {
      _error = managerError(e);
    }
    if (mounted) setState(() => _running = false);
  }

  void _finish() {
    // The half-time decision has to be taken; nothing is saved before it.
    if (_running || _allowExit || _awaitingDecision) return;
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(_saved != null);
    });
  }

  bool get _awaitingDecision =>
      _halfTime != null && _plan == null && _error == null;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _allowExit,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _finish();
    },
    child: ManagerVipScaffold(
      variant: StadiumBackdropVariant.match,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Hafta ${widget.fixture.week} · Maç'),
        automaticallyImplyLeading: false,
        leading: _running || _awaitingDecision
            ? null
            : IconButton(
                tooltip: 'Geri',
                onPressed: _finish,
                icon: const Icon(Icons.arrow_back),
              ),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: _running || _error != null
            ? ManagerMessage(
                title: _error == null
                    ? (_plan == null
                          ? 'İlk yarı oynanıyor'
                          : 'İkinci yarı oynanıyor')
                    : 'Sonuç kaydedilemedi',
                message:
                    _error ??
                    (_plan == null
                        ? 'Sahadaki planın ilk 45 dakikası oynanıyor.'
                        : 'Kararın uygulanıyor; ligin diğer maçları da hazırlanıyor.'),
                loading: _error == null,
                onRetry: _error == null ? null : _run,
              )
            : _awaitingDecision
            ? _halfTimeBody(_halfTime!)
            : _body(_result!),
      ),
      bottomNavigationBar: _running || _awaitingDecision
          ? null
          : ManagerBottomBar(
              child: PitchAction(
                label: _saved == null ? 'Maç planına dön' : 'Sezona dön',
                onPressed: _finish,
              ),
            ),
    ),
  );

  Widget _broadcastScoreboard({
    required String homeName,
    required String awayName,
    required String scoreText,
    required Color accent,
    Widget? footer,
  }) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget scorePill() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: dark
            ? Color.alphaBlend(
                accent.withValues(alpha: 0.14),
                const Color(0xFF0A141B),
              )
            : accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: dark ? 0.65 : 0.45),
          width: 1.3,
        ),
        boxShadow: dark
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.22),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          scoreText,
          style: text.headlineMedium?.copyWith(
            fontWeight: FontWeight.w900,
            color: dark ? Colors.white : p.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );

    return MatchdayVipPanel(
      accentColor: accent,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: LayoutBuilder(
        builder: (context, box) {
          final stacked = box.maxWidth < 290 || scale > 1.45;
          return Column(
            children: [
              if (stacked) ...[
                Text(
                  homeName,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                scorePill(),
                const SizedBox(height: 8),
                Text(
                  awayName,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  textAlign: TextAlign.center,
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        homeName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    scorePill(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        awayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.start,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              if (footer != null) ...[
                const SizedBox(height: 10),
                footer,
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _halfTimeBody(ManagerMatchResult r) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final mine = r.halfTimeUser, theirs = r.halfTimeOpponent;
    final home = widget.fixture.isHome;
    final suggestion = mine < theirs
        ? ManagerHalftimePlan.push
        : mine > theirs
        ? ManagerHalftimePlan.protect
        : null;
    return ListView(
      key: const PageStorageKey<String>('manager-halftime'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Center(
          child: ManagerTag('DEVRE ARASI', active: true, color: p.accent),
        ),
        const SizedBox(height: 10),
        _broadcastScoreboard(
          homeName: r.homeName,
          awayName: r.awayName,
          scoreText: home ? '$mine – $theirs' : '$theirs – $mine',
          accent: p.accent,
        ),
        const PitchSectionTitle('İkinci yarı için kararın'),
        Text(
          mine < theirs
              ? 'Gerideysen risk almak puanı kurtarabilir.'
              : mine > theirs
              ? 'Öndesin; skoru korumak ya da farkı açmak senin elinde.'
              : 'Skor eşit; dengeyi bozmak iki yöne de işleyebilir.',
          style: text.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 12),
        for (final plan in ManagerHalftimePlan.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MatchdayVipPanel(
              key: ValueKey('halftime-${plan.name}'),
              accentColor: plan == suggestion ? p.accent : null,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => _decide(plan),
              child: Row(
                children: [
                  HubIconBox(
                    switch (plan) {
                      ManagerHalftimePlan.keep => Icons.balance_rounded,
                      ManagerHalftimePlan.push => Icons.trending_up_rounded,
                      ManagerHalftimePlan.protect => Icons.shield_outlined,
                    },
                    color: plan == suggestion ? p.accent : p.muted,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              plan.label,
                              style: text.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (plan == suggestion)
                              ManagerTag(
                                'ÖNERİLEN',
                                active: true,
                                color: p.accent,
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          plan.detail,
                          style: text.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, color: p.muted),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _body(ManagerMatchResult r) {
    final p = PitchColors.of(context);
    final color = r.isWin
        ? p.success
        : r.isDraw
        ? p.accent
        : p.error;
    final stats = r.stats;
    return ListView(
      key: const PageStorageKey<String>('manager-match-result'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Center(
          child: HubIconBox(
            r.isWin ? Icons.emoji_events_outlined : Icons.sports_soccer,
            color: color,
            size: 56,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          r.outcomeLabel,
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w900,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 14),
        _broadcastScoreboard(
          homeName: r.homeName,
          awayName: r.awayName,
          scoreText: '${stats.goalsHome} – ${stats.goalsAway}',
          accent: color,
          footer: ManagerTag(
            widget.fixture.isHome ? 'İç saha' : 'Deplasman',
            color: color,
          ),
        ),
        const SizedBox(height: 14),
        ManagerMetrics(
          values: [
            (
              label: 'Maç puanı',
              value: r.isWin
                  ? '+3'
                  : r.isDraw
                  ? '+1'
                  : '+0',
            ),
            (
              label: r.isDraw ? 'Beraberlik primi' : 'Prim',
              value: '+${r.winBonus} LINK',
            ),
            (label: 'Kasa', value: '${_saved!.budgetLink} LINK'),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Devre ${widget.fixture.isHome ? '${r.halfTimeUser}–${r.halfTimeOpponent}' : '${r.halfTimeOpponent}–${r.halfTimeUser}'}'
          ' · İkinci yarı: ${r.halftime.label}',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 4),
        Text(
          'Sonuç kaydedildi · ${_saved!.season!.user.played}/38 maç tamamlandı.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        const PitchSectionTitle('Maçın sayıları'),
        Text(
          'İstatistikler ev sahibi – deplasman sırasıyla gösterilir.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 10),
        MatchdayVipPanel(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              _statBarRow(
                label: 'Şut',
                homeDisplay: '${stats.shotsHome}',
                awayDisplay: '${stats.shotsAway}',
                homeValue: stats.shotsHome.toDouble(),
                awayValue: stats.shotsAway.toDouble(),
              ),
              _statDivider(),
              _statBarRow(
                label: 'İsabetli şut',
                homeDisplay: '${stats.shotsOnHome}',
                awayDisplay: '${stats.shotsOnAway}',
                homeValue: stats.shotsOnHome.toDouble(),
                awayValue: stats.shotsOnAway.toDouble(),
              ),
              _statDivider(),
              _statBarRow(
                label: 'Topa sahip olma',
                homeDisplay: '%${stats.possessionHome.round()}',
                awayDisplay: '%${stats.possessionAway.round()}',
                homeValue: stats.possessionHome,
                awayValue: stats.possessionAway,
              ),
              _statDivider(),
              _statBarRow(
                label: 'Gol beklentisi',
                homeDisplay: '${stats.xgHome}',
                awayDisplay: '${stats.xgAway}',
                homeValue: stats.xgHome,
                awayValue: stats.xgAway,
              ),
              _statDivider(),
              _statBarRow(
                label: 'Korner',
                homeDisplay: '${stats.cornersHome}',
                awayDisplay: '${stats.cornersAway}',
                homeValue: stats.cornersHome.toDouble(),
                awayValue: stats.cornersAway.toDouble(),
              ),
              _statDivider(),
              _statBarRow(
                label: 'Faul',
                homeDisplay: '${stats.foulsHome}',
                awayDisplay: '${stats.foulsAway}',
                homeValue: stats.foulsHome.toDouble(),
                awayValue: stats.foulsAway.toDouble(),
              ),
            ],
          ),
        ),
        const PitchSectionTitle('Maçın hikâyesi'),
        for (final e in r.events)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _eventCard(e),
          ),
      ],
    );
  }

  Widget _statDivider() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Divider(
      height: 18,
      color: dark
          ? Colors.white.withValues(alpha: 0.08)
          : PitchColors.of(context).border,
    );
  }

  Widget _statBarRow({
    required String label,
    required String homeDisplay,
    required String awayDisplay,
    required double homeValue,
    required double awayValue,
  }) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final total = homeValue + awayValue;
    final homeRatio = total <= 0 ? 0.5 : (homeValue / total).clamp(0.06, 0.94);
    final awayRatio = 1.0 - homeRatio;
    final homeColor = widget.fixture.isHome ? p.accent : PitchColors.goldBright;
    final awayColor = widget.fixture.isHome ? PitchColors.goldBright : p.accent;
    return Column(
      children: [
        Row(
          children: [
            Text(
              homeDisplay,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: homeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: p.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              awayDisplay,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
                color: awayColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  flex: (homeRatio * 100).round().clamp(1, 99),
                  child: Container(
                    color: homeColor.withValues(alpha: dark ? 0.85 : 0.78),
                  ),
                ),
                Container(
                  width: 2,
                  color: dark ? const Color(0xFF0A141B) : p.surface,
                ),
                Expanded(
                  flex: (awayRatio * 100).round().clamp(1, 99),
                  child: Container(
                    color: awayColor.withValues(alpha: dark ? 0.85 : 0.78),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _eventCard(ManagerMatchEvent e) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final isUserGoal =
        e.isGoal && (e.isHome == widget.fixture.isHome);
    final accent = !e.isGoal
        ? null
        : isUserGoal
        ? p.success
        : PitchColors.goldBright;
    return MatchdayVipPanel(
      accentColor: accent,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (e.isGoal && accent != null) Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (accent ?? p.muted).withValues(
                          alpha: dark ? 0.20 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (accent ?? p.muted).withValues(alpha: 0.42),
                        ),
                      ),
                      child: Text(
                        "${e.minute}'",
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w900,
                              color: accent ?? p.muted,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                    if (e.isGoal) ...[
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.sports_soccer_rounded,
                          size: 16,
                          color: accent,
                        ),
                      ),
                    ],
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        e.text,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: e.isGoal
                              ? FontWeight.w800
                              : FontWeight.w400,
                        ),
                      ),
                    ),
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
