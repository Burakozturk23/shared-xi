import 'dart:async';

import 'package:flutter/material.dart';

import '../app/route_appearance.dart';
import '../models/leaderboard_models.dart';
import '../models/ranked_tier.dart';
import '../services/social/social_gateways.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/cosmetic_frame.dart';
import '../widgets/hub_ui.dart';
import '../widgets/season_rules_sheet.dart';
import '../widgets/social_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'sign_in_page.dart';

class LeaderboardPage extends StatefulWidget {
  const LeaderboardPage({
    super.key,
    this.initialScope = LeaderboardScope.daily,
    this.dailyDate,
    this.gateway = const LeaderboardGateway(),
    this.onOpenSignIn,
    this.now,
  });

  final LeaderboardScope initialScope;
  final DateTime? dailyDate;
  final LeaderboardGateway gateway;
  final VoidCallback? onOpenSignIn;
  final DateTime Function()? now;

  @override
  State<LeaderboardPage> createState() => _LeaderboardPageState();
}

class _LeaderboardPageState extends State<LeaderboardPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabs;
  late Future<void> _ready;
  late DateTime _day;
  int _prepareEpoch = 0;
  final Map<LeaderboardScope, Future<LeaderboardSnapshot>> _futures = {};
  int? _knownElo;
  RankedTier? _knownTier;

  DateTime get _now => (widget.now ?? LeaderboardPeriodKeys.istanbulNow)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabs = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialScope.index,
    );
    _day = widget.dailyDate ?? _now;
    _ready = _prepare();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    final epoch = ++_prepareEpoch;
    await widget.gateway.prepare();
    if (!mounted || epoch != _prepareEpoch) return;
    for (final scope in LeaderboardScope.values) {
      final f = widget.gateway.fetch(scope, _day);
      f.ignore();
      _futures[scope] = f;
    }
  }

  void _retry() => setState(() => _ready = _prepare());

  Future<void> _refresh(LeaderboardScope scope) async {
    final current = _now;
    final changedDay =
        widget.dailyDate == null &&
        LeaderboardPeriodKeys.day(current) != LeaderboardPeriodKeys.day(_day);
    if (widget.dailyDate == null) _day = current;
    final futures = <Future<LeaderboardSnapshot>>[];
    setState(() {
      for (final target in changedDay ? LeaderboardScope.values : [scope]) {
        final f = widget.gateway.fetch(target, _day, forceRefresh: true);
        f.ignore();
        _futures[target] = f;
        futures.add(f);
      }
    });
    for (final f in futures) {
      try {
        await f;
      } catch (_) {
        // Error state is rendered by FutureBuilder.
      }
    }
  }

  Future<void> _refreshActive() {
    final idx = _tabs.index;
    final scope = idx >= 0 && idx < LeaderboardScope.values.length
        ? LeaderboardScope.values[idx]
        : LeaderboardScope.daily;
    return _refresh(scope);
  }

  Future<void> _openSignIn() async {
    if (widget.onOpenSignIn != null) {
      widget.onOpenSignIn!.call();
      return;
    }
    await Navigator.of(context).push<bool>(
      LinkballRoute(
        builder: (_) => const LinkballSignInPage(allowSkip: false),
      ),
    );
    if (mounted) _retry();
  }

  void _reportMyEntry(LeaderboardScope scope, LeaderboardEntry entry) {
    if (scope == LeaderboardScope.global) {
      _knownElo = entry.value;
      _knownTier = RankedTier.fromElo(entry.value);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.dailyDate == null &&
        _futures.isNotEmpty) {
      final current = _now;
      if (LeaderboardPeriodKeys.day(current) !=
          LeaderboardPeriodKeys.day(_day)) {
        _day = current;
        _retry();
      }
    }
  }

  @override
  Widget build(BuildContext context) => StadiumBackdrop(
    variant: StadiumBackdropVariant.hub,
    showPitchLines: false,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Liderlik Tablosu'),
        actions: [
          IconButton(
            key: const ValueKey('leaderboard-refresh-button'),
            tooltip: 'Yenile',
            onPressed: _refreshActive,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            key: const ValueKey('leaderboard-season-rules-btn'),
            tooltip: 'Sezon nasıl işler?',
            onPressed: () => showSeasonRulesSheet(
              context,
              currentElo: _knownElo,
              currentTier: _knownTier,
              now: _now,
            ),
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
        bottom: TabBar(
          isScrollable: MediaQuery.textScalerOf(context).scale(14) > 18,
          controller: _tabs,
          tabs: const [
            Tab(text: 'Günlük'),
            Tab(text: 'Haftalık'),
            Tab(text: 'Genel · Elo'),
          ],
        ),
      ),
      body: SafeArea(
        child: FutureBuilder<void>(
          future: _ready,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  SocialNotice(
                    title: 'Sıralamaya bağlanılamadı',
                    message: 'Bağlantını kontrol edip yeniden dene.',
                    icon: Icons.cloud_off_outlined,
                    onAction: _retry,
                  ),
                ],
              );
            }
            return TabBarView(
              controller: _tabs,
              children: [
                for (final scope in LeaderboardScope.values)
                  _Board(
                    key: ValueKey(scope),
                    scope: scope,
                    day: _day,
                    future: _futures[scope]!,
                    gateway: widget.gateway,
                    onRetry: () => _refresh(scope),
                    onOpenSignIn: _openSignIn,
                    onMyEntrySeen: (e) => _reportMyEntry(scope, e),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Board extends StatefulWidget {
  const _Board({
    super.key,
    required this.scope,
    required this.day,
    required this.future,
    required this.gateway,
    required this.onRetry,
    required this.onOpenSignIn,
    required this.onMyEntrySeen,
  });

  final LeaderboardScope scope;
  final DateTime day;
  final Future<LeaderboardSnapshot> future;
  final LeaderboardGateway gateway;
  final Future<void> Function() onRetry;
  final VoidCallback onOpenSignIn;
  final ValueChanged<LeaderboardEntry> onMyEntrySeen;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  RankedTier? _selectedTier;
  LeaderboardEntry? _ownOutsideEntry;
  bool _fetchedOwn = false;

  @override
  void initState() {
    super.initState();
    _loadOwnEntry();
  }

  @override
  void didUpdateWidget(covariant _Board oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.future != widget.future || oldWidget.day != widget.day) {
      _fetchedOwn = false;
      _loadOwnEntry();
    }
  }

  Future<void> _loadOwnEntry() async {
    if (_fetchedOwn || widget.gateway.isGuest || widget.gateway.uid == null) {
      return;
    }
    _fetchedOwn = true;
    try {
      final entry = await widget.gateway.fetchOwnEntry(
        widget.scope,
        widget.day,
      );
      if (!mounted) return;
      if (entry != null) {
        widget.onMyEntrySeen(entry);
        setState(() => _ownOutsideEntry = entry);
      }
    } catch (_) {
      // Optional outside-top-100 lookup never blocks the board.
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = widget.gateway.uid;
    final isGuest = widget.gateway.isGuest;
    return FutureBuilder<LeaderboardSnapshot>(
      future: widget.future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done &&
            !snapshot.hasData &&
            !snapshot.hasError) {
          return const Center(child: CircularProgressIndicator());
        }
        final board = snapshot.data;
        if (snapshot.hasError) {
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SocialNotice(
                title: 'Sıralama yenilenemedi',
                message:
                    'Bağlantın kesilmiş olabilir. Yeniden bağlanarak güncel sıralamayı görebilirsin.',
                icon: Icons.cloud_off_outlined,
                onAction: widget.onRetry,
              ),
            ],
          );
        }
        if (board == null || !board.isAvailable) {
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              SocialNotice(
                title: 'Bu sıralama henüz hazır değil',
                message: 'Skorlar hazır olduğunda burada görünecek.',
                icon: Icons.schedule_rounded,
                onAction: widget.onRetry,
              ),
            ],
          );
        }

        final entries = board.entries;
        LeaderboardEntry? mine;
        for (final entry in entries) {
          if (myUid != null && entry.uid == myUid) {
            mine = entry;
            widget.onMyEntrySeen(entry);
            break;
          }
        }
        final effectiveMine = mine ?? _ownOutsideEntry;

        final filtered = _selectedTier == null
            ? entries
            : entries
                  .where(
                    (e) =>
                        RankedTier.forLeaderboardValue(e.value, widget.scope) ==
                        _selectedTier,
                  )
                  .toList(growable: false);

        return Column(
          children: [
            _TierFilterStrip(
              selected: _selectedTier,
              onSelect: (tier) => setState(() => _selectedTier = tier),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: widget.onRetry,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                children: [
                  SocialHero(
                    icon: Icons.emoji_events_outlined,
                    eyebrow: _period(board),
                    title: switch (widget.scope) {
                      LeaderboardScope.daily => 'Bugünün en iyileri.',
                      LeaderboardScope.weekly => 'İstikrar kazandırır.',
                      LeaderboardScope.global => 'Rekabetin zirvesi.',
                    },
                    message: switch (widget.scope) {
                      LeaderboardScope.daily =>
                        'Günlük mücadeledeki en iyi skorlar.',
                      LeaderboardScope.weekly =>
                        'Her günün en iyi skorunun haftalık toplamı.',
                      LeaderboardScope.global =>
                        'Dereceli online maçlardaki Elo puanına göre sıralama.',
                    },
                    footer: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const SocialStatus('İlk 100'),
                        if (board.serverValidated)
                          const SocialStatus('Doğrulanmış skorlar'),
                        IconButton(
                          tooltip: 'Sıralamayı yenile',
                          onPressed: widget.onRetry,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (entries.isEmpty)
                    const SocialNotice(
                      title: 'İlk skor henüz gelmedi',
                      message:
                          'Bir maç tamamla; skorun doğrulandığında sıralamada yer alabilir.',
                      icon: Icons.flag_outlined,
                    )
                  else if (filtered.isEmpty)
                    SocialNotice(
                      title: 'Bu kümede henüz oyuncu yok',
                      message:
                          '${_selectedTier!.label} kümesinde gösterilen ilk 100 içinde kayıt bulunmuyor.',
                      icon: Icons.filter_list_off_rounded,
                      actionLabel: 'Tümünü Göster',
                      onAction: () => setState(() => _selectedTier = null),
                    )
                  else if (_selectedTier == null) ...[
                    HubSectionHeader(
                      'Zirvedeki oyuncular',
                      icon: Icons.military_tech_outlined,
                      iconColor: hubAmber(context),
                      trailing: Text('CANLI SIRALAMA', style: hubCaps(context)),
                    ),
                    LayoutBuilder(
                      builder: (context, box) {
                        final compact =
                            box.maxWidth < 340 ||
                            MediaQuery.textScalerOf(context).scale(14) > 19;
                        final first = filtered.take(3).toList();
                        if (compact) {
                          return Column(
                            children: [
                              for (final entry in first)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _RankRow(
                                    entry: entry,
                                    scope: widget.scope,
                                    isMe: entry.uid == myUid,
                                  ),
                                ),
                            ],
                          );
                        }
                        // Runner-up, champion, third: the winner stands in the middle.
                        final podium = first.length == 3
                            ? [first[1], first[0], first[2]]
                            : first;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < podium.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              Expanded(
                                child: _PodiumCard(
                                  entry: podium[i],
                                  scope: widget.scope,
                                  isMe: podium[i].uid == myUid,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                    if (filtered.length > 3) ...[
                      HubSectionHeader(
                        'Sıralama',
                        trailing: Text(
                          widget.scope == LeaderboardScope.global
                              ? 'ELO'
                              : 'PUAN DURUMU',
                          style: hubCaps(context),
                        ),
                      ),
                      for (final entry in filtered.skip(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _RankRow(
                            entry: entry,
                            scope: widget.scope,
                            isMe: entry.uid == myUid,
                          ),
                        ),
                    ],
                  ] else ...[
                    HubSectionHeader(
                      '${_selectedTier!.label} Kümesi',
                      trailing: Text(
                        '${filtered.length} OYUNCU',
                        style: hubCaps(context),
                      ),
                    ),
                    for (final entry in filtered)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _RankRow(
                          entry: entry,
                          scope: widget.scope,
                          isMe: entry.uid == myUid,
                        ),
                      ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Skorlar yenilendikçe liste otomatik güncellenir.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                ),
              ),
            ),
            _PinnedMyRankBar(
              scope: widget.scope,
              mine: effectiveMine,
              isGuest: isGuest,
              onOpenSignIn: widget.onOpenSignIn,
            ),
          ],
        );
      },
    );
  }

  String _period(LeaderboardSnapshot board) {
    if (widget.scope == LeaderboardScope.global) return 'GENEL · ELO';
    if (widget.scope == LeaderboardScope.weekly) {
      final parts = board.periodKey.split('-W');
      return parts.length == 2
          ? '${parts.first} · ${int.tryParse(parts.last) ?? parts.last}. HAFTA'
          : 'HAFTALIK';
    }
    final date = DateTime.tryParse(board.periodKey);
    return date == null
        ? 'GÜNLÜK'
        : '${date.day}.${date.month}.${date.year} · GÜNLÜK';
  }
}

class _TierFilterStrip extends StatelessWidget {
  const _TierFilterStrip({required this.selected, required this.onSelect});

  final RankedTier? selected;
  final ValueChanged<RankedTier?> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;

    Widget chip({
      required Key chipKey,
      required String label,
      required bool active,
      required VoidCallback onTap,
      RankedTier? tier,
    }) {
      final palette = tier == null
          ? null
          : RankedTierPalette.of(tier, p, dark: dark);
      final bg = active
          ? (palette?.surface ?? p.tint)
          : (dark
                ? PitchColors.vipGlassSurface.withValues(alpha: 0.84)
                : p.surface.withValues(alpha: 0.92));
      final border = active
          ? (palette?.primary ?? p.accent)
          : (dark ? Colors.white.withValues(alpha: 0.14) : p.border);
      final fg = active ? (palette?.foreground ?? p.accent) : p.muted;

      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: chipKey,
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: border, width: active ? 1.3 : 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tier != null) ...[
                  RankedTierEmblem(
                    tier: tier,
                    size: 13,
                    color: palette!.primary,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: text.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('leaderboard-tier-filter-strip'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0C151B).withValues(alpha: 0.72)
            : p.surface.withValues(alpha: 0.82),
        border: Border(
          bottom: BorderSide(
            color: dark ? Colors.white.withValues(alpha: 0.10) : p.border,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip(
              chipKey: const ValueKey('leaderboard-tier-chip-all'),
              label: 'Tümü',
              active: selected == null,
              onTap: () => onSelect(null),
            ),
            for (final tier in RankedTier.values) ...[
              const SizedBox(width: 8),
              chip(
                chipKey: ValueKey('leaderboard-tier-chip-${tier.id}'),
                label: tier.label,
                tier: tier,
                active: selected == tier,
                onTap: () => onSelect(tier),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pinned bottom Ortak Saha bar displaying the player's own live rank or guest CTA.
class _PinnedMyRankBar extends StatelessWidget {
  const _PinnedMyRankBar({
    required this.scope,
    required this.mine,
    required this.isGuest,
    required this.onOpenSignIn,
  });

  final LeaderboardScope scope;
  final LeaderboardEntry? mine;
  final bool isGuest;
  final VoidCallback onOpenSignIn;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final text = Theme.of(context).textTheme;
    final me = mine;
    final tight =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(10) > 13;

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      key: const ValueKey('leaderboard-pinned-my-rank'),
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(tight ? 12 : 16, 10, tight ? 12 : 16, 12),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0F1B22).withValues(alpha: 0.94)
            : p.surface.withValues(alpha: 0.96),
        border: Border(
          top: BorderSide(color: p.accent.withValues(alpha: 0.55), width: 1.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.42 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: isGuest
          ? Row(
              children: [
                Icon(Icons.person_outline_rounded, color: p.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Senin sıran',
                        style: text.labelSmall?.copyWith(
                          color: p.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Sıralamaya girmek için giriş yap',
                        style: text.bodySmall?.copyWith(color: p.text),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('leaderboard-guest-signin-btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: PitchColors.lime,
                    foregroundColor: PitchColors.onAction,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                  ),
                  onPressed: onOpenSignIn,
                  child: const Text('Giriş Yap'),
                ),
              ],
            )
          : me != null
          ? Builder(
              builder: (_) {
                final tier = RankedTier.forLeaderboardValue(me.value, scope);
                return Row(
                  children: [
                    Container(
                      constraints: BoxConstraints(minWidth: tight ? 36 : 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: p.tint,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: p.accent.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        me.rank > 0 ? '#${me.rank}' : '100+',
                        textAlign: TextAlign.center,
                        style: text.labelMedium?.copyWith(
                          color: p.accent,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    SizedBox(width: tight ? 8 : 10),
                    CosmeticAvatarFrame(
                      avatarId: me.avatarId ?? 'starter_ball',
                      frameId: me.frameId ?? '',
                      radius: tight ? 15 : 17,
                    ),
                    SizedBox(width: tight ? 8 : 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            me.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          RankedTierBadge(tier: tier, compact: true),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          groupedNumber(me.value),
                          style: text.titleSmall?.copyWith(
                            color: p.limeInk,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          _unit(scope),
                          style: text.labelSmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ],
                );
              },
            )
          : Row(
              children: [
                Container(
                  width: 3,
                  height: 32,
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Senin sıran',
                        style: text.labelSmall?.copyWith(
                          color: p.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Gösterilen ilk 100 içinde görünmüyorsun. Maç tamamladığında sıran burada sabitlenir.',
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _PodiumCard extends StatelessWidget {
  const _PodiumCard({
    required this.entry,
    required this.scope,
    required this.isMe,
  });

  final LeaderboardEntry entry;
  final LeaderboardScope scope;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final champion = entry.rank == 1;
    final medalColor = switch (entry.rank) {
      1 => dark ? PitchColors.goldBright : p.gold,
      2 => dark ? const Color(0xFFB7C5D3) : const Color(0xFF64748B),
      _ => dark ? const Color(0xFFD08C60) : const Color(0xFF9C5B33),
    };
    final tier = RankedTier.forLeaderboardValue(entry.value, scope);

    return Container(
      decoration: BoxDecoration(
        color: dark
            ? PitchColors.vipGlassSurface.withValues(alpha: 0.88)
            : p.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: medalColor.withValues(alpha: champion ? 0.78 : (dark ? 0.50 : 0.36)),
          width: champion ? 1.5 : 1.15,
        ),
        boxShadow: [
          BoxShadow(
            color: (champion ? medalColor : Colors.black).withValues(
              alpha: champion ? (dark ? 0.24 : 0.14) : (dark ? 0.30 : 0.06),
            ),
            blurRadius: champion ? 18 : 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.0, -1.0),
                      radius: 1.2,
                      colors: [
                        medalColor.withValues(
                          alpha: champion
                              ? (dark ? 0.22 : 0.12)
                              : (dark ? 0.14 : 0.07),
                        ),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Column(
              children: [
                // Thin Ortak Saha metallic top ribbon for top 3 (gold / silver / bronze).
                Container(
                  height: 3.5,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        medalColor.withValues(alpha: 0.65),
                        medalColor,
                        medalColor.withValues(alpha: 0.65),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: champion ? 16 : 12,
                  ),
                  child: Column(
                    children: [
                      Text(
                        '#${entry.rank}',
                        style: text.labelLarge?.copyWith(
                          color: medalColor,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (champion)
                        Text('ZİRVE', style: hubCaps(context, color: medalColor)),
                      const SizedBox(height: 8),
                      CosmeticAvatarFrame(
                        avatarId: entry.avatarId ?? 'starter_ball',
                        frameId: entry.frameId ?? '',
                        radius: champion ? 24 : 21,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        entry.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: text.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RankedTierBadge(tier: tier, compact: true),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          groupedNumber(entry.value),
                          style: (champion ? text.titleLarge : text.titleMedium)
                              ?.copyWith(
                                color: champion ? p.limeInk : p.accent,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                      ),
                      Text(
                        _unit(scope),
                        style: text.labelSmall?.copyWith(color: p.muted),
                      ),
                      if (isMe) ...[
                        const SizedBox(height: 6),
                        const SocialStatus('Sen'),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.entry,
    required this.scope,
    required this.isMe,
  });

  final LeaderboardEntry entry;
  final LeaderboardScope scope;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final tier = RankedTier.forLeaderboardValue(entry.value, scope);
    final tight =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(10) > 13;
    final rankAccent = switch (entry.rank) {
      1 => dark ? PitchColors.goldBright : p.gold,
      2 => dark ? const Color(0xFFB7C5D3) : const Color(0xFF64748B),
      3 => dark ? const Color(0xFFD08C60) : const Color(0xFF9C5B33),
      _ => p.limeInk,
    };

    return Container(
      padding: tight
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 10)
          : const EdgeInsets.fromLTRB(12, 11, 14, 11),
      decoration: BoxDecoration(
        color: isMe
            ? (dark
                  ? const Color(0xFF15292E).withValues(alpha: 0.90)
                  : p.tint)
            : (dark
                  ? PitchColors.vipGlassSurface.withValues(alpha: 0.85)
                  : p.surface.withValues(alpha: 0.95)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe
              ? p.accent.withValues(alpha: .65)
              : entry.rank <= 3
              ? rankAccent.withValues(alpha: .55)
              : (dark ? Colors.white.withValues(alpha: 0.12) : p.border),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.24 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            constraints: BoxConstraints(minWidth: tight ? 34 : 40),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: p.raised,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '#${entry.rank}',
              textAlign: TextAlign.center,
              style: text.labelLarge?.copyWith(color: rankAccent),
            ),
          ),
          SizedBox(width: tight ? 8 : 10),
          CosmeticAvatarFrame(
            avatarId: entry.avatarId ?? 'starter_ball',
            frameId: entry.frameId ?? '',
            radius: tight ? 16 : 18,
          ),
          SizedBox(width: tight ? 8 : 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleMedium,
                    ),
                    if (isMe) const SocialStatus('Sen'),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RankedTierBadge(tier: tier, compact: true),
                    if (scope == LeaderboardScope.weekly &&
                        entry.daysPlayed != null)
                      Text(
                        '${entry.daysPlayed} gün oynadı',
                        style: text.bodySmall?.copyWith(color: p.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(groupedNumber(entry.value), style: text.titleMedium),
              Text(
                _unit(scope),
                style: text.labelSmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _unit(LeaderboardScope scope) =>
    scope == LeaderboardScope.global ? 'Elo' : 'puan';
