import 'dart:math';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../controllers/manager_squad_draft.dart';
import '../models/manager_formation.dart';
import '../models/manager_pool.dart';
import '../models/manager_rating.dart';
import '../services/manager_career_store.dart';
import '../services/manager_roster_service.dart';
import '../services/manager_season_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'club_manager_prematch_page.dart';

class ClubManagerSquadPage extends StatefulWidget {
  const ClubManagerSquadPage({
    super.key,
    required this.difficulty,
    required this.formation,
    this.store,
    this.loadRoster,
  });
  final ManagerDifficulty difficulty;
  final ManagerFormation formation;
  final ManagerCareerStore? store;
  final ManagerRosterLoader? loadRoster;
  @override
  State<ClubManagerSquadPage> createState() => _ClubManagerSquadPageState();
}

class _ClubManagerSquadPageState extends State<ClubManagerSquadPage> {
  ManagerCareerStore get _store => widget.store ?? ManagerCareerStore.instance;
  ManagerRoster? _roster;
  ManagerSquadDraft? _draft;
  List<ManagerPoolPlayer> _pool = [];
  bool _loading = true, _busy = false, _allowExit = false, _asking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final career = await _store.startIfNeeded(widget.difficulty);
      final roster = await (widget.loadRoster ?? ManagerRoster.load)();
      if (!mounted) return;
      _roster = roster;
      _setCareer(career);
    } catch (e) {
      _error = managerError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _setCareer(ManagerCareerState career) {
    _draft = ManagerSquadDraft(
      career: career,
      formation: widget.formation,
      roster: _roster!,
    );
    _pool = _roster!.poolFor(
      formation: widget.formation,
      ownedIds: career.ownedIds,
      weekKey: career.currentMarketKey,
    );
  }

  void _toast(Object e) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(e is String ? e : managerError(e))));

  Future<bool> _save({bool play = false}) async {
    if (_busy || _draft == null) return false;
    if (play && !_draft!.complete) return false;
    setState(() => _busy = true);
    try {
      final career = await _store.saveSquad(
        difficulty: widget.difficulty,
        seasonId: _draft!.career.season!.id,
        formation: widget.formation,
        assignments: _draft!.assignments,
      );
      if (!mounted) return true;
      setState(() => _setCareer(career));
      if (play) {
        final fixture = career.season!.nextFixture;
        if (fixture == null) throw StateError('Bu sezon tamamlandı.');
        final opponent = career.season!.clubs.firstWhere(
          (c) => c.id == fixture.opponentId,
        );
        final played = await Navigator.of(context).push<bool>(
          LinkballRoute(
            builder: (_) => ClubManagerPrematchPage(
              xi: widget.formation.slots
                  .map((s) => _draft!.assignments[s]!)
                  .toList(),
              difficulty: widget.difficulty,
              budgetLink: career.budgetLink,
              formationId: widget.formation.id,
              fixedOpponent: ManagerSeasonService.instance.toOpponent(opponent),
              seasonId: career.season!.id,
              userName: career.season!.user.name,
              fixture: fixture,
              store: _store,
            ),
          ),
        );
        if (played == true && mounted) _leave(true);
      } else {
        _toast('Kadro kaydedildi.');
      }
      return true;
    } catch (e) {
      if (mounted) _toast(e);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _leave(bool played) {
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop(played);
    });
  }

  Future<void> _back() async {
    if (_busy || _asking) return;
    _asking = true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kadro değişiklikleri kaydedilsin mi?'),
        content: const Text('Yeni alımlar kaydettiğinde kasandan düşer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Devam et'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Değişiklikleri bırak'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: const Text('Kaydet ve çık'),
          ),
        ],
      ),
    );
    _asking = false;
    if (!mounted) return;
    if (choice == 'discard') _leave(false);
    if (choice == 'save' && await _save() && mounted) _leave(false);
  }

  Future<void> _pick(String slot) async {
    if (_busy) return;
    final group = ManagerFormation.groupOf(slot);
    final current = _draft!.assignments[slot];
    final candidates = _pool.where((p) => p.positionGroup == group).toList()
      ..sort((a, b) {
        final owned = (_draft!.isOwned(b.playerId) ? 1 : 0).compareTo(
          _draft!.isOwned(a.playerId) ? 1 : 0,
        );
        return owned != 0 ? owned : b.overall.compareTo(a.overall);
      });
    final selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        return FractionallySizedBox(
          heightFactor: 0.85,
          child: MatchdaySheetFrame(
            accentColor: p.accent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Row(
                    children: [
                      ManagerTag(ManagerFormation.labelOf(slot), active: true),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Oyuncunu seç',
                          style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      if (current != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: PitchAction(
                            label: _draft!.isOwned(current.playerId)
                                ? 'Yedeğe al'
                                : 'Seçimi geri al',
                            secondary: true,
                            neutral: true,
                            onPressed: () => Navigator.pop(ctx, -1),
                          ),
                        ),
                      for (final cand in candidates)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _candidateRow(ctx, cand),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || selected == null) return;
    try {
      setState(() {
        if (selected == -1) {
          _draft!.remove(slot);
        } else {
          _draft!.place(slot, _roster!.byId[selected]!);
        }
      });
    } catch (e) {
      _toast(e);
    }
  }

  Widget _candidateRow(BuildContext ctx, ManagerPoolPlayer cand) {
    final p = PitchColors.of(ctx);
    final isOwned = _draft!.isOwned(cand.playerId);
    final inXi = _draft!.selectedIds.contains(cand.playerId);
    return MatchdayVipPanel(
      accentColor: inXi ? p.accent : (isOwned ? p.success : null),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () => Navigator.pop(ctx, cand.playerId),
      child: Row(
        children: [
          ManagerOvrBadge(rating: cand.overall.round(), size: 42),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cand.name,
                  style: Theme.of(
                    ctx,
                  ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ManagerTag(
                      isOwned ? 'Kadronda · Ücretsiz' : '${cand.costLink} LINK',
                      active: true,
                      color: isOwned ? p.success : PitchColors.goldBright,
                    ),
                    if (inXi) ManagerTag('İlk 11’de', color: p.accent),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            inXi ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
            color: inXi ? p.accent : p.muted,
          ),
        ],
      ),
    );
  }

  Future<void> _placeReserve(ManagerPoolPlayer player) async {
    if (_busy) return;
    final slot = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        return FractionallySizedBox(
          heightFactor: 0.62,
          child: MatchdaySheetFrame(
            accentColor: p.accent,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Row(
                  children: [
                    ManagerOvrBadge(rating: player.overall.round(), size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player.name,
                            style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Yerleştireceğin mevkiyi seç.',
                            style: Theme.of(
                              ctx,
                            ).textTheme.bodySmall?.copyWith(color: p.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                for (final s in widget.formation.slots.where(
                  (s) => ManagerFormation.groupOf(s) == player.positionGroup,
                ))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MatchdayVipPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: () => Navigator.pop(ctx, s),
                      child: Row(
                        children: [
                          ManagerTag(ManagerFormation.labelOf(s), active: true),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _draft!.assignments[s]?.name ?? 'Boş mevki',
                              style: Theme.of(ctx).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: p.muted),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (slot != null && mounted) {
      try {
        setState(() => _draft!.place(slot, player));
      } catch (e) {
        _toast(e);
      }
    }
  }

  void _autoFill() {
    try {
      setState(() => _draft!.autoFill(_pool));
    } catch (e) {
      _toast(e);
    }
  }

  Future<void> _connections() async {
    final connections = _roster!.connections(_draft!.assignments.values);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final p = PitchColors.of(ctx);
        return FractionallySizedBox(
          heightFactor: 0.72,
          child: MatchdaySheetFrame(
            accentColor: p.accent,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Row(
                  children: [
                    HubIconBox(Icons.hub_outlined, color: p.accent, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Takım bağları',
                        style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Ortak kulüp ve ülke en güçlü bağdır. Ardından ortak kulüp, '
                  'ülke ve lig gelir. Bağlar takım gücüne katkı verir.',
                  style: Theme.of(
                    ctx,
                  ).textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 16),
                if (connections.isEmpty)
                  MatchdayVipPanel(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Henüz ortak bağlantı yok.',
                      style: Theme.of(
                        ctx,
                      ).textTheme.bodyMedium?.copyWith(color: p.muted),
                    ),
                  ),
                for (final text in connections)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MatchdayVipPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.link_rounded,
                            size: 18,
                            color: p.accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(text)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final draft = _draft;
    return PopScope(
      canPop: _allowExit || (!_busy && draft?.changed != true),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: ManagerVipScaffold(
        variant: StadiumBackdropVariant.match,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text('Kadro · ${widget.formation.label}'),
          bottom: const ManagerAppBarHairline(),
        ),
        body: SafeArea(
          top: false,
          child: _loading || _error != null
              ? ManagerMessage(
                  title: _error == null
                      ? 'Oyuncular hazırlanıyor'
                      : 'Kadro açılamadı',
                  message:
                      _error ??
                      'Mevkiler, oyuncu güçleri ve takım bağları yükleniyor.',
                  loading: _error == null,
                  onRetry: _error == null ? null : _load,
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Text(
                      'İlk 11’ini yerleştir.',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bir mevkiye dokun ve oyuncunu seç. '
                      'Mevcut oyuncularını yedekler arasında ücretsiz taşıyabilirsin.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 14),
                    ManagerMetrics(
                      values: [
                        (
                          label: 'İlk 11',
                          value: '${draft!.assignments.length}/11',
                        ),
                        (label: 'Kalan kasa', value: '${draft.cash} LINK'),
                        (
                          label: 'Yeni alımlar',
                          value: '${draft.purchaseCost} LINK',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _pitch(),
                    const SizedBox(height: 14),
                    PitchAction(
                      label: 'Uygun 11’i tamamla',
                      icon: Icons.auto_fix_high_rounded,
                      secondary: true,
                      neutral: true,
                      onPressed: _busy || draft.complete ? null : _autoFill,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Önce sahip olduğun oyuncular, sonra en uygun fiyatlı seçenekler kullanılır.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 14),
                    MatchdayVipPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      onTap: _busy ? null : _connections,
                      child: Row(
                        children: [
                          HubIconBox(
                            Icons.hub_outlined,
                            color: p.accent,
                            size: 42,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Takım bağları',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Bağ puanı ${_roster!.linkFor(draft.assignments.values).toStringAsFixed(1)}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: p.muted),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: p.muted),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    PitchAction(
                      label: 'Kadroyu kaydet',
                      icon: Icons.save_outlined,
                      secondary: true,
                      neutral: true,
                      onPressed: _busy || !draft.changed ? null : () => _save(),
                    ),
                    const PitchSectionTitle('Yedeklerin'),
                    if (draft.career.ownedIds
                        .difference(draft.selectedIds)
                        .isEmpty)
                      Text(
                        'İlk 11’den çıkardığın oyuncular burada görünür.',
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: p.muted),
                      ),
                    for (final id in draft.career.ownedIds.difference(
                      draft.selectedIds,
                    ))
                      if (_roster!.byId[id] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _reserveTile(_roster!.byId[id]!),
                        ),
                  ],
                ),
        ),
        bottomNavigationBar: draft == null || _error != null
            ? null
            : ManagerBottomBar(
                child: PitchAction(
                  label: draft.complete
                      ? 'Kaydet ve maç planına geç'
                      : 'İlk 11’i tamamla · ${draft.assignments.length}/11',
                  busy: _busy,
                  onPressed: draft.complete ? () => _save(play: true) : null,
                ),
              ),
      ),
    );
  }

  Widget _reserveTile(ManagerPoolPlayer player) {
    final p = PitchColors.of(context);
    return MatchdayVipPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: _busy ? null : () => _placeReserve(player),
      child: Row(
        children: [
          ManagerOvrBadge(rating: player.overall.round(), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${ManagerFormation.groupLabel(player.positionGroup)} · Güç ${player.overall.round()} · Kadronda',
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

  Widget _pitch() => LayoutBuilder(
    builder: (context, box) {
      final p = PitchColors.of(context);
      final dark = Theme.of(context).brightness == Brightness.dark;
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final maxRow = widget.formation.rows.map((r) => r.length).reduce(max);
      final innerWidth = max(box.maxWidth - 24, maxRow * 78.0 * scale);
      final slotWidth = (innerWidth / maxRow - 8).clamp(64.0, 180.0);
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: innerWidth + 24,
          child: TacticalPitchCanvas(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            child: Column(
              children: [
                for (final row in widget.formation.rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final slot in row)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: SizedBox(
                              width: slotWidth,
                              child: _slotCard(context, slot, p, dark),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _slotCard(
    BuildContext context,
    String slot,
    PitchColors p,
    bool dark,
  ) {
    final player = _draft!.assignments[slot];
    final filled = player != null;
    final rating = player?.overall.round() ?? 0;
    final borderTone = !filled
        ? p.accent.withValues(alpha: dark ? 0.36 : 0.34)
        : rating >= 85
        ? PitchColors.goldBright.withValues(alpha: dark ? 0.78 : 0.65)
        : p.accent.withValues(alpha: dark ? 0.72 : 0.58);
    final bg = !filled
        ? (dark
              ? const Color(0xFF0A1A1E).withValues(alpha: 0.78)
              : p.surface.withValues(alpha: 0.88))
        : (dark
              ? const Color(0xFF0E212A).withValues(alpha: 0.92)
              : p.surface.withValues(alpha: 0.97));
    return Semantics(
      button: true,
      label: '${ManagerFormation.labelOf(slot)}: ${player?.name ?? 'Boş'}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderTone, width: filled ? 1.3 : 1.0),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : () => _pick(slot),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (filled ? p.accent : p.muted).withValues(
                      alpha: dark ? 0.18 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    ManagerFormation.labelOf(slot),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: filled ? p.accent : p.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (!filled) ...[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.accent.withValues(alpha: dark ? 0.16 : 0.10),
                      border: Border.all(
                        color: p.accent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(Icons.add_rounded, size: 17, color: p.accent),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Oyuncu seç',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: p.muted),
                  ),
                ] else ...[
                  Text(
                    player.name.split(' ').last,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ManagerOvrBadge(rating: rating, compact: true),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
