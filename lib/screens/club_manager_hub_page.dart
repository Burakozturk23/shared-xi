import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../models/manager_rating.dart';
import '../online/online_mode_catalog.dart';
import '../services/manager_career_store.dart';
import '../services/manager_roster_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/friend_room_section.dart';
import '../widgets/hub_ui.dart';
import '../widgets/manager_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'club_manager_season_page.dart';

class ClubManagerHubPage extends StatefulWidget {
  const ClubManagerHubPage({super.key, this.store, this.loadRoster});
  final ManagerCareerStore? store;
  final ManagerRosterLoader? loadRoster;
  @override
  State<ClubManagerHubPage> createState() => _ClubManagerHubPageState();
}

class _ClubManagerHubPageState extends State<ClubManagerHubPage> {
  ManagerCareerStore get _store => widget.store ?? ManagerCareerStore.instance;
  final Map<ManagerDifficulty, ManagerCareerState> _careers = {};
  bool _loading = true, _busy = false;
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
      for (final d in ManagerDifficulty.values) {
        _careers[d] = await _store.load(d);
      }
    } catch (e) {
      _error = managerError(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _open(ManagerDifficulty d) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _store.startIfNeeded(d);
      if (!mounted) return;
      await Navigator.of(context).push(
        LinkballRoute<void>(
          builder: (_) => ClubManagerSeasonPage(
            difficulty: d,
            store: _store,
            loadRoster: widget.loadRoster,
          ),
        ),
      );
      if (mounted) await _load();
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

  Future<void> _reset(ManagerDifficulty d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${d.label} kariyer sıfırlansın mı?'),
        content: const Text(
          'Bu zorluktaki kadro, kasa, sezon ve arşiv silinir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sıfırla'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _store.reset(d);
      if (mounted) await _load();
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

  Color _difficultyAccent(ManagerDifficulty d, PitchColors p) => switch (d) {
    ManagerDifficulty.easy => p.success,
    ManagerDifficulty.medium => p.accent,
    ManagerDifficulty.hard => PitchColors.goldBright,
  };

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
        title: const Text('Club Manager'),
        bottom: const ManagerAppBarHairline(),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const ManagerMessage(
                title: 'Kariyerlerin hazırlanıyor',
                message: 'Kadro, kasa ve sezon kayıtların yükleniyor.',
                loading: true,
              )
            : _error != null
            ? ManagerMessage(
                title: 'Kayıt açılamadı',
                message: _error!,
                onRetry: _load,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  HubHeroCard(
                    accent: p.gold,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ArenaJeEmblemBadge(
                              assetPath: kArenaJeModeManagerAsset,
                              size: 56,
                              accent: p.gold,
                              fallback: HubIconBox(
                                Icons.groups_rounded,
                                size: 52,
                                color: p.gold,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '38 HAFTA · 20 TAKIM',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: p.accent,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Kulübün.\nSenin kararların.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '19 rakip, iki devre. Kadronu kur, taktiğini belirle ve zirveye oyna.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final d in ManagerDifficulty.values) ...[
                    _career(d),
                    const SizedBox(height: 14),
                  ],
                  const SizedBox(height: 6),
                  const FriendRoomSection(
                    modes: [
                      (
                        OnlinePlayMode.clubManager,
                        'Kafa kafaya kadro',
                        'Aynı 25 kişilik havuz ve 120 bütçe · 3 dk · '
                            'sunucu maçı oynatır',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  MatchdayVipPanel(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: p.accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sezon nasıl işler?',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _howRow(
                          Icons.calendar_month_rounded,
                          p.accent,
                          'Her rakiple iç saha ve deplasman maçı oynarsın. Galibiyet 3, beraberlik 1 puan; eşitlikte averaj ve atılan gol geçerlidir.',
                        ),
                        const SizedBox(height: 10),
                        _howRow(
                          Icons.swap_horiz_rounded,
                          PitchColors.goldBright,
                          'Transfer listesi her hafta yenilenir. Sahip olduğun oyuncuyu ilk 11 ile yedekler arasında ücretsiz taşıyabilirsin (en fazla 25 oyuncu).',
                        ),
                        const SizedBox(height: 10),
                        _howRow(
                          Icons.emoji_events_outlined,
                          p.success,
                          'Galibiyet primi kulüp kasana eklenir; sezon sonunda mevcut kadronla yeni sezona geçersin.',
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'LINK bu kariyerin oyun içi bütçesidir.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _howRow(IconData icon, Color tone, String text) {
    final p = PitchColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 17, color: tone),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: p.text, height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _career(ManagerDifficulty d) {
    final p = PitchColors.of(context);
    final c = _careers[d]!;
    final accent = _difficultyAccent(d, p);
    return MatchdayVipPanel(
      accentColor: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  d.label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 8),
              ManagerTag(
                c.started ? 'Devam ediyor' : 'Yeni kariyer',
                color: c.started ? accent : null,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            d.description,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: p.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ManagerTag('${c.budgetLink} LINK', active: true, color: accent),
              ManagerTag('Galibiyet +${d.winBonusLink} LINK'),
              if (c.season != null)
                ManagerTag(
                  c.season!.isComplete
                      ? 'Sezon tamamlandı'
                      : 'Hafta ${c.season!.nextFixture!.week}/38',
                ),
            ],
          ),
          if (c.started) ...[
            const SizedBox(height: 12),
            Text(
              'Kariyer: ${c.matchesPlayed} maç · ${c.wins}G ${c.draws}B ${c.losses}M',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: p.muted),
            ),
          ],
          const SizedBox(height: 14),
          PitchAction(
            label: c.started
                ? '${d.label} kariyere devam'
                : '${d.label} kariyer başlat',
            onPressed: _busy ? null : () => _open(d),
          ),
          if (c.started)
            TextButton(
              onPressed: _busy ? null : () => _reset(d),
              child: const Text('Kariyeri sıfırla'),
            ),
        ],
      ),
    );
  }
}
