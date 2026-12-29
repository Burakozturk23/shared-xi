import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_feedback.dart';
import '../app/route_appearance.dart';
import '../controllers/vs_bot_controller.dart';
import '../models/club.dart';
import '../models/rewarded_ad_models.dart';
import '../services/auth_service.dart';
import '../services/runtime_v4/game_data_v4_query_service.dart';
import '../services/story_support_service.dart';
import '../services/search_service.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/club_badge.dart';
import '../widgets/hub_ui.dart';
import '../widgets/pitch_ui.dart';
import '../widgets/stadium_backdrop.dart';
import 'supported_bot_page.dart';
import 'team_race_page.dart';

/// V4-backed setup for Botla Oyna > Takım Yarışı.
class VsBotClubSelectionPage extends StatefulWidget {
  const VsBotClubSelectionPage({
    super.key,
    this.loadRaceClubIds,
    this.loadClubs,
    this.loadTeamRaceStatus,
    this.supportService,
  });

  /// The clubs a match can start with (server list); null keeps every club.
  final Future<Set<String>?> Function()? loadRaceClubIds;

  /// Optional override for loading the club catalog (used in tests).
  final Future<List<Club>> Function()? loadClubs;

  /// Optional override for loading full `bot_team_race` status (active match + club IDs).
  final Future<Map<String, dynamic>?> Function()? loadTeamRaceStatus;

  /// Optional support service passed through when resuming an active Team Race.
  final StorySupportService? supportService;

  @override
  State<VsBotClubSelectionPage> createState() => _VsBotClubSelectionPageState();
}

class _VsBotClubSelectionPageState extends State<VsBotClubSelectionPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchText = '';
  List<Club> _clubs = const <Club>[];
  Club? _selected;
  VsBotDifficulty _difficulty = VsBotDifficulty.medium;
  Map<String, dynamic>? _activeSession;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_loadClubs());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadClubs() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final Future<Map<String, dynamic>?> statusFuture;
      if (widget.loadTeamRaceStatus != null) {
        statusFuture = widget.loadTeamRaceStatus!();
      } else if (widget.loadRaceClubIds != null) {
        statusFuture = widget.loadRaceClubIds!().then(
          (ids) => ids == null ? null : {'raceClubIds': ids.toList()},
        );
      } else {
        statusFuture = _serverTeamRaceStatus(widget.supportService);
      }
      final (clubs, status) = await (
        (widget.loadClubs ??
            GameDataV4QueryService.instance.sharedXiClubCatalog)(),
        statusFuture,
      ).wait;
      if (!mounted) return;
      final idsRaw = status?['raceClubIds'];
      final playable = idsRaw is List ? {for (final id in idsRaw) '$id'} : null;
      final session = rewardMap(status?['session']);
      final activeSession =
          session.isNotEmpty && session['finished'] != true ? session : null;
      setState(() {
        // A club with no rival sharing enough players cannot start a match: leave it out.
        _clubs = playable == null || playable.isEmpty
            ? clubs
            : clubs
                  .where((c) => playable.contains('club:${c.id}'))
                  .toList(growable: false);
        _activeSession = activeSession;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Takım listesi yüklenemedi.';
      });
      debugPrint('[TeamRaceSetup] $error');
    }
  }

  // The server returns playable clubs and any unfinished match; any failure keeps the full list
  // (the server still refuses a club without a rival).
  static Future<Map<String, dynamic>?> _serverTeamRaceStatus(
    StorySupportService? customService,
  ) async {
    try {
      if (customService == null) await AuthService.ensureGuestSignedIn();
      final service =
          customService ??
          StorySupportService(
            useCallable: 'actBotSupport',
            loadCallable: 'getBotSupport',
            watchPlacement: 'bot_support_hint',
          );
      return await service.load('bot_team_race', 'bot_team_race');
    } catch (_) {
      return null;
    }
  }

  void _resumeActiveMatch() {
    AppFeedback.selection();
    Navigator.of(context)
        .push(
          LinkballRoute(
            modern: true,
            builder: (_) => SupportedBotPage(
              mode: 'bot_team_race',
              legacy: const SizedBox.shrink(),
              service: widget.supportService,
            ),
          ),
        )
        .then((_) {
          if (mounted) unawaited(_loadClubs());
        });
  }

  void _start() {
    final club = _selected;
    if (club == null) return;
    AppFeedback.selection();
    Navigator.of(context)
        .push(
          LinkballRoute(
            modern: true,
            builder: (_) =>
                TeamRacePage(userClub: club, difficulty: _difficulty),
          ),
        )
        .then((_) {
          if (mounted) unawaited(_loadClubs());
        });
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final query = _searchText.trim();
    final filtered = query.isEmpty
        ? _clubs
        : _clubs
              .where((club) => SearchService.contains(club.name, query))
              .toList(growable: false);

    return StadiumBackdrop(
      variant: StadiumBackdropVariant.hub,
      showPitchLines: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const Text('Takım Yarışı'),
          bottom: const MatchdayAppBarHairline.edgeToEdge(),
        ),
        body: SafeArea(
          bottom: false,
          child: _loading
              ? _message(
                  icon: Icons.shield_outlined,
                  title: 'Takımlar hazırlanıyor',
                  text:
                      'Ortak oyuncu havuzu yükleniyor. Bu işlem yalnızca ilk açılışta biraz sürebilir.',
                  loading: true,
                )
              : _error != null
              ? _message(
                  icon: Icons.cloud_off_outlined,
                  title: 'Takımlar yüklenemedi',
                  text:
                      'Bağlantıyı veya oyun veri paketini kontrol edip yeniden deneyebilirsin.',
                  actions: [
                    PitchAction(label: 'Yeniden dene', onPressed: _loadClubs),
                  ],
                )
              : CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      sliver: SliverToBoxAdapter(child: _header()),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      sliver: SliverGrid(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _clubCard(filtered[index]),
                          childCount: filtered.length,
                        ),
                        gridDelegate:
                            SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 190,
                              mainAxisExtent:
                                  (150 *
                                          (MediaQuery.textScalerOf(
                                                    context,
                                                  ).scale(14) /
                                                  14)
                                              .clamp(1.0, 1.6))
                                      .ceilToDouble(),
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                      ),
                    ),
                    if (filtered.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: MatchdayVipPanel(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              child: const Text('Takım bulunamadı.'),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        bottomNavigationBar: Material(
          color: dark
              ? const Color(0xFF0B161E).withValues(alpha: 0.94)
              : p.surface.withValues(alpha: 0.96),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 1.2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      PitchColors.goldBright.withValues(
                        alpha: dark ? 0.52 : 0.30,
                      ),
                      p.accent.withValues(alpha: dark ? 0.60 : 0.38),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: PitchAction(
                  label: _selected == null
                      ? 'Önce takımını seç'
                      : '${_selected!.name} ile devam et',
                  onPressed: _selected == null ? null : _start,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final text = Theme.of(context).textTheme;
    final activeTone = dark ? PitchColors.lime : p.limeInk;
    final activeSession = _activeSession;
    final activeClub = rewardMap(activeSession?['club'])['label']?.toString();
    final activeOpp = rewardMap(
      activeSession?['opponent'],
    )['label']?.toString();
    final activeRound = ((activeSession?['round'] as num?)?.toInt() ?? 0) + 1;
    final activeUserScore = (activeSession?['userScore'] as num?)?.toInt() ?? 0;
    final activeBotScore = (activeSession?['botScore'] as num?)?.toInt() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (activeSession != null) ...[
          MatchdayVipPanel(
            key: const ValueKey('race-active-match-banner'),
            accentColor: activeTone,
            borderRadius: 18,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sports_soccer_rounded,
                      color: activeTone,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Devam eden maçın var',
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  activeClub != null && activeOpp != null
                      ? '$activeClub × $activeOpp · Tur $activeRound ($activeUserScore–$activeBotScore)'
                      : 'Açık Takım Yarışı oturumuna kaldığın yerden devam edebilirsin.',
                  style: text.bodySmall?.copyWith(color: p.muted),
                ),
                const SizedBox(height: 10),
                PitchAction(
                  key: const ValueKey('race-resume-match-btn'),
                  label: 'Maça dön',
                  icon: Icons.play_arrow_rounded,
                  onPressed: _resumeActiveMatch,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text('Takımını seç', style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Seçtiğin kulübün ortak oyuncularını bottan önce bul.',
          style: text.bodyMedium?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchText = value),
          decoration: InputDecoration(
            hintText: 'Kulüp ara',
            filled: true,
            fillColor: dark
                ? const Color(0xFF101E28).withValues(alpha: 0.92)
                : p.surface.withValues(alpha: 0.96),
            prefixIcon: Icon(Icons.search_rounded, color: p.accent),
            suffixIcon: _searchText.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Temizle',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchText = '');
                    },
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: p.accent.withValues(alpha: dark ? 0.42 : 0.34),
                width: 1.1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: p.accent, width: 1.7),
            ),
          ),
        ),
        const SizedBox(height: 14),
        MatchdayVipPanel(
          accentColor: p.accent,
          borderRadius: 18,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.tune_rounded, size: 18, color: p.accent),
                  const SizedBox(width: 8),
                  Text(
                    'Zorluk',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final difficulty in VsBotDifficulty.values)
                    ChoiceChip(
                      label: Text(_difficultyLabel(difficulty)),
                      selected: _difficulty == difficulty,
                      backgroundColor: dark
                          ? PitchColors.vipGlassRaised.withValues(alpha: 0.90)
                          : p.surface,
                      selectedColor: dark
                          ? Color.lerp(
                              PitchColors.vipGlassRaised,
                              PitchColors.lime,
                              0.22,
                            )!.withValues(alpha: 0.94)
                          : p.limeTint,
                      side: BorderSide(
                        color: _difficulty == difficulty
                            ? activeTone.withValues(alpha: 0.85)
                            : (dark
                                  ? Colors.white.withValues(alpha: 0.14)
                                  : p.border),
                        width: _difficulty == difficulty ? 1.4 : 1.0,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      onSelected: (_) {
                        AppFeedback.selection();
                        setState(() => _difficulty = difficulty);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                switch (_difficulty) {
                  VsBotDifficulty.easy =>
                    'En tanınmış ortak futbolcular gelir; bot yalnız çok bilinenleri, yavaş bulur.',
                  VsBotDifficulty.medium =>
                    'Tanınmış ortak futbolcular gelir; bot bilinenleri orta hızda bulur.',
                  VsBotDifficulty.hard =>
                    'Daha az bilinen ortak futbolcular da gelir; bot herkesi bilir ve hızlı bulur.',
                },
                key: const ValueKey('race-level-about'),
                style: text.bodySmall?.copyWith(color: p.muted),
              ),
            ],
          ),
        ),
        if (_selected != null) ...[
          const SizedBox(height: 14),
          MatchdayVipPanel(
            accentColor: activeTone,
            borderRadius: 18,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                ClubBadge(club: _selected!, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Seçilen takım',
                        style: text.labelMedium?.copyWith(
                          color: activeTone,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selected!.name,
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.check_circle_rounded, color: activeTone),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _clubCard(Club club) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final selected = club.id == _selected?.id;
    final activeTone = dark ? PitchColors.lime : p.accent;
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: true,
      selected: selected,
      label: '${club.name}, ${club.country}',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected
              ? (dark
                    ? Color.lerp(
                        PitchColors.vipGlass,
                        activeTone,
                        0.18,
                      )!.withValues(alpha: 0.94)
                    : p.tint)
              : (dark
                    ? PitchColors.vipGlass.withValues(alpha: 0.88)
                    : p.surface.withValues(alpha: 0.96)),
          border: Border.all(
            color: selected
                ? activeTone
                : (dark ? Colors.white.withValues(alpha: 0.13) : p.border),
            width: selected ? 1.8 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? activeTone.withValues(alpha: dark ? 0.28 : 0.14)
                  : Colors.black.withValues(alpha: dark ? 0.26 : 0.05),
              blurRadius: selected ? 16 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              AppFeedback.selection();
              setState(() => _selected = club);
            },
            child: Stack(
              children: [
                if (selected)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: activeTone,
                    ),
                  ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ClubBadge(club: club, size: 48),
                        const SizedBox(height: 8),
                        Text(
                          club.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          club.country,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: selected ? activeTone : p.muted,
                                fontWeight: selected ? FontWeight.w700 : null,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _message({
    required IconData icon,
    required String title,
    required String text,
    bool loading = false,
    List<Widget> actions = const <Widget>[],
  }) {
    final p = PitchColors.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 28),
        MatchdayVipPanel(
          accentColor: p.accent,
          borderRadius: 20,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: HubIconBox(icon, size: 52, color: p.accent),
              ),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: p.muted),
              ),
              if (loading) ...[
                const SizedBox(height: 20),
                const LinearProgressIndicator(minHeight: 4),
              ],
              if (actions.isNotEmpty) ...[const SizedBox(height: 20), ...actions],
            ],
          ),
        ),
      ],
    );
  }

  String _difficultyLabel(VsBotDifficulty difficulty) => switch (difficulty) {
    VsBotDifficulty.easy => 'Kolay',
    VsBotDifficulty.medium => 'Orta',
    VsBotDifficulty.hard => 'Zor',
  };
}
