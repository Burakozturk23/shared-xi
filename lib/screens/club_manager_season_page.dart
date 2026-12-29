import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../controllers/manager_squad_draft.dart';
import '../models/manager_formation.dart';
import '../models/manager_rating.dart';
import '../models/manager_season.dart';
import '../models/manager_tactics.dart';
import '../services/manager_career_store.dart';
import '../services/manager_roster_service.dart';
import '../services/manager_season_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/club_badge.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/share_result.dart';
import '../widgets/stadium_backdrop.dart';
import 'club_manager_formation_page.dart';
import 'club_manager_prematch_page.dart';
import 'club_manager_squad_page.dart';
import 'club_manager_transfer_page.dart';

class ClubManagerSeasonPage extends StatefulWidget {
  const ClubManagerSeasonPage({
    super.key,
    required this.difficulty,
    this.store,
    this.loadRoster,
  });
  final ManagerDifficulty difficulty;
  final ManagerCareerStore? store;
  final ManagerRosterLoader? loadRoster;
  @override
  State<ClubManagerSeasonPage> createState() => _ClubManagerSeasonPageState();
}

class _ClubManagerSeasonPageState extends State<ClubManagerSeasonPage> {
  ManagerCareerStore get _store => widget.store ?? ManagerCareerStore.instance;
  ManagerCareerState? _career;
  bool _loading = true, _busy = false;
  String? _error;
  int _leg = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _career = await _store.startIfNeeded(widget.difficulty);
    } catch (e) {
      _error = managerError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(managerError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSquad({bool chooseFormation = false}) async {
    final c = _career!;
    ManagerFormation? formation;
    for (final f in ManagerFormations.all) {
      if (f.id == c.formationId) formation = f;
    }
    if (chooseFormation || formation == null) {
      formation = await Navigator.of(context).push<ManagerFormation>(
        LinkballRoute(
          builder: (_) => ClubManagerFormationPage(
            difficulty: widget.difficulty,
            careerBudget: c.budgetLink,
            selectedId: c.formationId,
          ),
        ),
      );
    }
    if (!mounted || formation == null) return;
    await Navigator.of(context).push<bool>(
      LinkballRoute(
        builder: (_) => ClubManagerSquadPage(
          difficulty: widget.difficulty,
          formation: formation!,
          store: _store,
          loadRoster: widget.loadRoster,
        ),
      ),
    );
    await _load();
  }

  Future<void> _squad({bool chooseFormation = false}) =>
      _act(() => _openSquad(chooseFormation: chooseFormation));

  Future<void> _prematch() => _act(() async {
    final c = _career!;
    final season = c.season;
    final fixture = season?.nextFixture;
    if (season == null || fixture == null) return;
    ManagerFormation? formation;
    for (final f in ManagerFormations.all) {
      if (f.id == c.formationId) formation = f;
    }
    if (formation == null) {
      await _openSquad(chooseFormation: true);
      return;
    }
    final roster = await (widget.loadRoster ?? ManagerRoster.load)();
    if (!mounted) return;
    final draft = ManagerSquadDraft(
      career: c,
      formation: formation,
      roster: roster,
    );
    if (!draft.complete) {
      await _openSquad();
      return;
    }
    final opponent = season.clubs.firstWhere(
      (club) => club.id == fixture.opponentId,
    );
    await Navigator.of(context).push<bool>(
      LinkballRoute(
        builder: (_) => ClubManagerPrematchPage(
          xi: formation!.slots.map((s) => draft.assignments[s]!).toList(),
          difficulty: widget.difficulty,
          budgetLink: c.budgetLink,
          formationId: formation.id,
          fixedOpponent: ManagerSeasonService.instance.toOpponent(opponent),
          seasonId: season.id,
          userName: season.user.name,
          fixture: fixture,
          store: _store,
        ),
      ),
    );
    await _load();
  });

  Future<void> _transfer() => _act(() async {
    await Navigator.of(context).push(
      LinkballRoute<void>(
        builder: (_) => ClubManagerTransferPage(
          difficulty: widget.difficulty,
          store: _store,
          loadRoster: widget.loadRoster,
        ),
      ),
    );
    await _load();
  });

  Future<void> _nextSeason() => _act(() async {
    await _store.nextSeason(widget.difficulty);
    await _load();
  });

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (_loading || _error != null || _career?.season == null) {
      return ManagerVipScaffold(
        variant: StadiumBackdropVariant.hub,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Sezon'),
          bottom: const ManagerAppBarHairline(),
        ),
        body: ManagerMessage(
          title: _error == null ? 'Lig hazırlanıyor' : 'Sezon açılamadı',
          message: _error ?? '20 takım, 38 hafta. Fikstürün kaydediliyor.',
          loading: _error == null,
          onRetry: _error == null ? null : _load,
        ),
      );
    }
    final c = _career!;
    final season = c.season!;
    return DefaultTabController(
      length: 3,
      child: ManagerVipScaffold(
        variant: StadiumBackdropVariant.hub,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text('Sezon ${c.seasonNumber} · ${widget.difficulty.label}'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: p.accent,
            indicatorWeight: 2.5,
            labelColor: dark ? Colors.white : p.text,
            unselectedLabelColor: p.muted,
            labelStyle: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
            dividerColor: dark
                ? Colors.white.withValues(alpha: 0.12)
                : p.border,
            tabs: const [
              Tab(text: 'Kulübüm'),
              Tab(text: 'Fikstür'),
              Tab(text: 'Puan durumu'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: TabBarView(
            children: [_overview(c, season), _fixtures(season), _table(season)],
          ),
        ),
        bottomNavigationBar: ManagerBottomBar(
          child: season.isComplete || !c.hasSquad
              ? PitchAction(
                  label: season.isComplete
                      ? 'Yeni sezona başla · +${widget.difficulty.seasonRewardLink(season.userRank())} LINK'
                      : 'Kadronu kur',
                  busy: _busy,
                  onPressed: season.isComplete ? _nextSeason : () => _squad(),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Kadroyu düzenle'),
                      onPressed: _busy ? null : () => _squad(),
                    ),
                    const SizedBox(height: 6),
                    PitchAction(
                      label: 'Maça hazırlan',
                      busy: _busy,
                      onPressed: _prematch,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _overview(ManagerCareerState c, ManagerSeason season) {
    final p = PitchColors.of(context);
    final next = season.nextFixture;
    final user = season.user;
    final opponent = next == null
        ? null
        : season.clubs.firstWhere((club) => club.id == next.opponentId);
    final opponentClub = opponent == null
        ? null
        : ManagerSeasonService.clubOf(opponent);
    return ListView(
      key: const PageStorageKey<String>('manager-overview'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (c.formatUpgradeNotice) ...[
          MatchdayVipPanel(
            accentColor: p.accent,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Yeni lig düzeni hazır',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Eski sezonun arşivlendi. Kadron, kasan ve kariyer istatistiklerin '
                  'korundu. Yeni sezon 20 takım ve 38 haftadan oluşuyor.',
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _act(() async {
                          final updated = await _store.dismissUpgrade(
                            widget.difficulty,
                          );
                          if (mounted) setState(() => _career = updated);
                        }),
                  child: const Text('Anladım'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        MatchdayVipPanel(
          accentColor: season.isComplete && season.userRank() == 1
              ? PitchColors.goldBright
              : p.accent,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                season.isComplete
                    ? season.userRank() == 1
                          ? 'Şampiyon sensin!'
                          : 'Sezon tamamlandı.'
                    : 'Hafta ${next!.week} / 38',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                season.isComplete
                    ? 'Ligi ${season.userRank()}. sırada bitirdin. Kadronla yeni bir hedef koy.'
                    : '19 rakip · İç saha ve deplasman',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: user.played / ManagerSeason.totalWeeks,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 16),
              ManagerMetrics(
                values: [
                  (label: 'Sıralama', value: '${season.userRank()}/20'),
                  (label: 'Puan', value: '${user.points}'),
                  (label: 'Kasa', value: '${c.budgetLink} LINK'),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${user.played} maç · ${user.won}G ${user.drawn}B ${user.lost}M · '
                'Goller ${user.gf}:${user.ga}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _boardPanel(c, season),
        if (next != null && opponent != null) ...[
          const PitchSectionTitle('Sıradaki rakip'),
          MatchdayVipPanel(
            accentColor: next.isHome ? p.accent : PitchColors.goldBright,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ManagerTag(
                      next.isHome ? 'İç saha' : 'Deplasman',
                      active: true,
                    ),
                    ManagerTag(next.week <= 19 ? 'İlk devre' : 'Rövanş'),
                    ManagerTag('Güç ${opponent.strength.round()}'),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (opponentClub != null) ...[
                      ClubBadge(club: opponentClub.club, size: 42),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            opponent.name,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            opponent.style.label,
                            style: Theme.of(
                              context,
                            ).textTheme.bodySmall?.copyWith(color: p.accent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  opponent.style.blurb,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const PitchSectionTitle('Kulüp yönetimi'),
          _managementTile(
            title: 'Kadro & diziliş',
            icon: Icons.groups_outlined,
            subtitle:
                '${c.squadPlayerIds.length}/11 ilk 11 · ${c.benchPlayerIds.length} yedek',
            accent: p.accent,
            onTap: _busy ? null : () => _squad(),
          ),
          const SizedBox(height: 10),
          _managementTile(
            title: 'Dizilişi değiştir',
            icon: Icons.account_tree_outlined,
            subtitle: c.formationId == null
                ? 'Oyun planını seç'
                : 'Sistem ${c.formationId}',
            accent: p.success,
            onTap: _busy ? null : () => _squad(chooseFormation: true),
          ),
          const SizedBox(height: 10),
          _managementTile(
            title: 'Transfer piyasası',
            icon: Icons.swap_horiz_rounded,
            subtitle: 'Haftalık teklifler · Yedek satışı',
            accent: PitchColors.goldBright,
            onTap: _busy ? null : _transfer,
          ),
        ],
        if (user.played > 0) ...[
          const PitchSectionTitle('Son haftanın maçları'),
          for (final f in season.matchesInWeek(user.played))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MatchdayVipPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: _leagueScore(season, f),
              ),
            ),
        ],
        const SizedBox(height: 16),
        _managementTile(
          title: 'Sezon arşivi',
          icon: Icons.history_rounded,
          subtitle: '${c.archivedSeasons.length} kayıt',
          accent: p.muted,
          onTap: () => Navigator.of(context).push(
            LinkballRoute<void>(
              builder: (_) => _ManagerArchivePage(seasons: c.archivedSeasons),
            ),
          ),
        ),
      ],
    );
  }

  Widget _managementTile({
    required String title,
    required IconData icon,
    required String subtitle,
    required Color accent,
    required VoidCallback? onTap,
  }) {
    final p = PitchColors.of(context);
    return MatchdayVipPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          HubIconBox(icon, color: accent, size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
    );
  }

  /// Board target during the season; the reward and a share card at its end.
  Widget _boardPanel(ManagerCareerState c, ManagerSeason season) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final d = widget.difficulty;
    final rank = season.userRank();
    final onTrack = rank <= d.boardTargetRank;
    // Behind the target is a warning during the season, a miss only at its end.
    final color = onTrack
        ? p.success
        : season.isComplete
        ? p.error
        : hubAmber(context);
    return MatchdayVipPanel(
      accentColor: color,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HubIconBox(
                onTrack ? Icons.verified_outlined : Icons.flag_outlined,
                color: color,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Yönetim hedefi: ilk ${d.boardTargetRank}',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            season.isComplete
                ? onTrack
                      ? 'Hedef tuttu: ligi $rank. sırada bitirdin.'
                      : 'Hedef kaçtı: ligi $rank. sırada bitirdin.'
                : season.user.played == 0
                ? 'Sezon sonunda ilk ${d.boardTargetRank} içinde olursan yönetim +${d.boardBonusLink} LINK ekler.'
                : onTrack
                ? 'Şu an $rank. sıradasın; hedefin içindesin.'
                : 'Şu an $rank. sıradasın; hedefe ${rank - d.boardTargetRank} sıra var.',
            style: text.bodyMedium?.copyWith(
              color: season.isComplete ? color : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            season.isComplete
                ? 'Sezon sonu ödülü +${d.seasonRewardLink(rank)} LINK · yeni sezonda kasana eklenir.'
                : 'Sezon sonu: sıralamaya göre LINK, hedef için +${d.boardBonusLink}, şampiyonluk için +30.',
            style: text.bodySmall?.copyWith(color: p.accent),
          ),
          if (season.isComplete) ...[
            const SizedBox(height: 12),
            ShareResultButtons(
              text: managerSeasonShare(
                season: season,
                seasonNumber: c.seasonNumber,
                difficulty: d,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _leagueScore(ManagerSeason season, LeagueFixture f) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    String name(String id) => season.clubs.firstWhere((c) => c.id == id).name;
    final isUserMatch = f.homeId == season.user.id || f.awayId == season.user.id;
    return Row(
      children: [
        Expanded(
          child: Text(
            '${name(f.homeId)} – ${name(f.awayId)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: isUserMatch ? FontWeight.w800 : FontWeight.w600,
              color: isUserMatch ? p.accent : p.text,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: dark
                ? const Color(0xFF0C1820).withValues(alpha: 0.90)
                : p.raised,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isUserMatch
                  ? p.accent.withValues(alpha: 0.55)
                  : (dark ? Colors.white.withValues(alpha: 0.12) : p.border),
            ),
          ),
          child: Text(
            '${f.homeGoals} – ${f.awayGoals}',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _fixtures(ManagerSeason season) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      key: const PageStorageKey<String>('manager-fixtures'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Text(
          '38 maçlık yolculuk',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          'Her rakiple iki kez: bir maç evinde, bir maç deplasmanda.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, label) in [
              'Tümü',
              'İlk devre',
              'Rövanş',
            ].indexed)
              ChoiceChip(
                label: Text(label),
                selected: _leg == index,
                showCheckmark: false,
                backgroundColor: dark
                    ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                    : p.surface,
                selectedColor: p.accent.withValues(alpha: dark ? 0.24 : 0.16),
                side: BorderSide(
                  color: _leg == index
                      ? p.accent.withValues(alpha: dark ? 0.85 : 0.72)
                      : (dark
                            ? Colors.white.withValues(alpha: 0.14)
                            : p.border),
                  width: _leg == index ? 1.4 : 1.0,
                ),
                labelStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: _leg == index
                      ? (dark ? Colors.white : p.accent)
                      : p.text,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onSelected: (_) => setState(() => _leg = index),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final f in season.fixtures.where(
          (f) => _leg == 0 || (_leg == 1 ? f.week <= 19 : f.week > 19),
        ))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _fixtureCard(context, season, f),
          ),
      ],
    );
  }

  Widget _table(ManagerSeason season) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      key: const PageStorageKey<String>('manager-table'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Text(
          '20 takım, tek hedef.',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          'O: oynanan · G: galibiyet · B: beraberlik · M: mağlubiyet · '
          'AV: averaj · P: puan. Tabloyu yana kaydırabilirsin.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 14),
        MatchdayVipPanel(
          padding: EdgeInsets.zero,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 16,
              horizontalMargin: 12,
              // A DataTable cell always fills the max height: room for a two-line
              // club name at the reader's text size, not a fixed 140 for every row.
              dataRowMinHeight: 56,
              dataRowMaxHeight: MediaQuery.textScalerOf(
                context,
              ).scale(64).clamp(56.0, 140.0),
              headingRowColor: WidgetStatePropertyAll(
                dark
                    ? const Color(0xFF0C1820).withValues(alpha: 0.72)
                    : p.raised.withValues(alpha: 0.75),
              ),
              columns: [
                for (final title in [
                  '#',
                  'Takım',
                  'O',
                  'G',
                  'B',
                  'M',
                  'AV',
                  'P',
                ])
                  DataColumn(
                    label: Text(
                      title,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: p.muted,
                      ),
                    ),
                    numeric: title != 'Takım',
                  ),
              ],
              rows: [
                for (final (index, c) in season.table().indexed)
                  DataRow(
                    color: c.isUser
                        ? WidgetStatePropertyAll(
                            p.accent.withValues(alpha: dark ? 0.22 : 0.14),
                          )
                        : null,
                    cells: [
                      DataCell(
                        Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: index < 4
                                ? p.success
                                : index >= 17
                                ? p.error
                                : (c.isUser ? p.accent : p.text),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 190,
                          child: Row(
                            children: [
                              if (ManagerSeasonService.clubOf(c)
                                  case final club?) ...[
                                ClubBadge(club: club.club, size: 22),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: c.isUser
                                      ? TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: dark ? Colors.white : p.accent,
                                        )
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      for (final (statIdx, n) in [
                        c.played,
                        c.won,
                        c.drawn,
                        c.lost,
                        c.gd,
                        c.points,
                      ].indexed)
                        DataCell(
                          Text(
                            '$n',
                            style: TextStyle(
                              fontWeight: (statIdx == 5 || c.isUser)
                                  ? FontWeight.w900
                                  : FontWeight.w500,
                              color: statIdx == 5 ? p.accent : null,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

Widget _fixtureCard(
  BuildContext context,
  ManagerSeason season,
  SeasonFixture f,
) {
  final p = PitchColors.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  final opponent = season.clubs.firstWhere((c) => c.id == f.opponentId);
  final home = f.isHome ? season.user.name : opponent.name;
  final away = f.isHome ? opponent.name : season.user.name;
  final isNext = season.nextFixture?.week == f.week;
  final score = f.isHome
      ? '${f.userGoals} – ${f.oppGoals}'
      : '${f.oppGoals} – ${f.userGoals}';
  final scoreColor = !f.played
      ? null
      : f.userGoals! > f.oppGoals!
      ? p.success
      : f.userGoals! < f.oppGoals!
      ? p.error
      : p.accent;
  return MatchdayVipPanel(
    accentColor: isNext ? p.accent : scoreColor,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ManagerTag('Hafta ${f.week}', active: isNext),
            ManagerTag(f.isHome ? 'İç saha' : 'Deplasman'),
            if (isNext) const ManagerTag('Sıradaki', active: true),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '$home – $away',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            if (f.played && scoreColor != null) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: dark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: scoreColor.withValues(alpha: dark ? 0.58 : 0.40),
                  ),
                ),
                child: Text(
                  score,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scoreColor,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );
}

class _ManagerArchivePage extends StatelessWidget {
  const _ManagerArchivePage({required this.seasons});
  final List<ManagerSeason> seasons;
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
        title: const Text('Sezon arşivi'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const PageStorageKey<String>('manager-archive-list'),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            if (seasons.isEmpty)
              MatchdayVipPanel(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Tamamlanan sezonların burada görünecek.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
              ),
            for (final (index, season) in seasons.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: MatchdayVipPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: PageStorageKey<String>(
                        'manager-archive-season-$index',
                      ),
                      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        'Sezon ${index + 1} · ${season.user.points} puan',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      subtitle: Text(
                        '${season.user.played} maç · Sıra ${season.userRank()}/${season.clubs.length}'
                        '${season.isCurrentFormat ? '' : ' · Eski lig düzeni'}',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: p.muted),
                      ),
                      children: [
                        for (final f in season.fixtures.where((f) => f.played))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _fixtureCard(context, season, f),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
