import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_preferences.dart';
import '../app/bot_game_catalog.dart';
import '../app/game_audio.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../models/daily_streak.dart';
import '../models/match_crate_models.dart';
import '../models/mission_models.dart';
import '../online/online_mode_catalog.dart';
import '../online/online_mode_route.dart';
import '../services/daily_reminders.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../services/rewarded_ads_gateway.dart';
import '../services/rewarded_ads_player.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/free_rewards_hub_dialog.dart';
import '../widgets/hub_ui.dart';
import '../widgets/match_crate_shelf.dart';
import '../widgets/match_crate_sheet.dart';
import '../widgets/stadium_backdrop.dart';
import 'app_home_page.dart';
import 'bot_game_detail_page.dart';
import 'daily_hub_page.dart';
import 'friends_page.dart';
import 'leaderboard_page.dart';
import 'meta_boosts_page.dart';
import 'progression_center_page.dart';

/// Play pillar selected in the Matchday Arena lobby.
enum ArenaPillar { online, bot, friends }

@immutable
class _ArenaModeSpec {
  const _ArenaModeSpec({
    required this.id,
    required this.chip,
    required this.onlineTitle,
    required this.botTitle,
    required this.ribbon,
    required this.onlineSub,
    required this.botSub,
    required this.friendSub,
    required this.icon,
    required this.onlineMode,
    this.botDef,
  });

  final String id;
  final String chip;
  final String onlineTitle;
  final String botTitle;
  final String ribbon;
  final String onlineSub;
  final String botSub;
  final String friendSub;
  final IconData icon;
  final OnlinePlayMode onlineMode;
  final BotGameDefinition? botDef;
}

const _arenaModes = <_ArenaModeSpec>[
  _ArenaModeSpec(
    id: 'grid',
    chip: 'Grid',
    onlineTitle: 'GRİD DÜELLOSU',
    botTitle: 'KLASİK GRİD',
    ribbon: '50 TEKNİK DİREKTÖR',
    onlineSub: '3×3 ortak oyuncu bul · 1v1 canlı maç',
    botSub: '3×3 tahta · 3 bot seviyesi',
    friendSub: 'Özel oda aç · 3×3 arkadaş düellosu',
    icon: Icons.grid_3x3_rounded,
    onlineMode: OnlinePlayMode.gridClassic,
    botDef: BotGameCatalog.classicGrid,
  ),
  _ArenaModeSpec(
    id: 'cinko',
    chip: 'Çinko 5×5',
    onlineTitle: 'ÇİNKO 5×5',
    botTitle: 'ÇİNKO 5×5',
    ribbon: '5×5 SATIR & SÜTUN',
    onlineSub: '25 kutu · rakibinden önce çinko yap',
    botSub: '5×5 tahta · bota karşı çinko yarışı',
    friendSub: 'Arkadaşınla 5×5 çinko kapışması',
    icon: Icons.grid_on_rounded,
    onlineMode: OnlinePlayMode.cinko,
    botDef: BotGameCatalog.cinko,
  ),
  _ArenaModeSpec(
    id: 'loto',
    chip: 'Loto 4×4',
    onlineTitle: 'FOOTBALL LOTO',
    botTitle: 'FOOTBALL LOTO',
    ribbon: '4×4 · 16 OYUNCU',
    onlineSub: '16 oyuncuyu yerleştir · 3 dk canlı maç',
    botSub: '16 oyuncu · süreli bot yarışı',
    friendSub: 'Arkadaşınla aynı 16 oyuncuyla yarış',
    icon: Icons.grid_view_rounded,
    onlineMode: OnlinePlayMode.loto,
    botDef: BotGameCatalog.loto,
  ),
  _ArenaModeSpec(
    id: 'duel',
    chip: 'Düello',
    onlineTitle: 'ORTAK OYUNCU DÜELLOSU',
    botTitle: 'TAKIM YARIŞI',
    ribbon: 'KULÜP × KULÜP',
    onlineSub: 'İki kulübün ortak isimlerini yakala',
    botSub: '3 tur galibiyeti · bottan hızlı bul',
    friendSub: 'Kulüp seç · arkadaşınla ortak oyuncu bul',
    icon: Icons.sports_kabaddi_rounded,
    onlineMode: OnlinePlayMode.sharedXi,
    botDef: BotGameCatalog.teamRace,
  ),
  _ArenaModeSpec(
    id: 'manager',
    chip: 'Menajer',
    onlineTitle: 'CLUB MANAGER',
    botTitle: 'CLUB MANAGER',
    ribbon: 'DRAFT · 11 KUR',
    onlineSub: 'Draft yap · 11 kur · 1v1 canlı simülasyon',
    botSub: 'Kulübünü seç · sezon boyu kupa kovala',
    friendSub: 'Arkadaşınla kadro draftı ve canlı maç',
    icon: Icons.emoji_events_rounded,
    onlineMode: OnlinePlayMode.clubManager,
  ),
  _ArenaModeSpec(
    id: 'letter_duel',
    chip: 'Harf Düellosu',
    onlineTitle: 'HARF DÜELLOSU',
    botTitle: 'HARF DÜELLOSU',
    ribbon: 'BAŞ HARF KESİŞİMİ',
    onlineSub: 'Gizli harfini seç · kesişen baş harflerle ilk sen bul',
    botSub: '1v1 online · 20 sn sonra Linkball Botu devreye girer',
    friendSub: 'Özel oda aç · arkadaşınla gizli harf düellosu',
    icon: Icons.spellcheck_rounded,
    onlineMode: OnlinePlayMode.letterDuel,
  ),
  _ArenaModeSpec(
    id: 'player_auction',
    chip: 'Açık Artırma',
    onlineTitle: 'AÇIK ARTIRMA',
    botTitle: 'AÇIK ARTIRMA',
    ribbon: 'TRANSFER MASASI · 5’Lİ KUR',
    onlineSub: '20 bütçeyle 14 futbolcudan en değerli 5’liyi kur',
    botSub: '1v1 online · 20 sn sonra Linkball Botu devreye girer',
    friendSub: 'Özel oda aç · arkadaşınla transfer masası düellosu',
    icon: Icons.sell_outlined,
    onlineMode: OnlinePlayMode.playerAuction,
  ),
];

/// Main Matchday Arena Lobby ("Ortak Saha: Maç Günü Edition").
class ArenaLobbyPage extends StatefulWidget {
  const ArenaLobbyPage({
    super.key,
    required this.resources,
    this.loadResources = true,
    this.active = true,
    this.onOpen,
    this.onOpenPage,
    this.onOpenDailyTab,
    this.onOpenModesTab,
    this.onOpenFreeRewards,
    this.matchCrateGateway,
    this.metaBoostGateway,
    this.adsGateway,
    this.adsPlayer,
    this.now = DateTime.now,
  });

  final HomeResourcesController resources;
  final bool loadResources;
  final bool active;
  final ValueChanged<GameEntry>? onOpen;
  final ValueChanged<Widget>? onOpenPage;
  final VoidCallback? onOpenDailyTab;
  final VoidCallback? onOpenModesTab;
  final VoidCallback? onOpenFreeRewards;
  final MatchCrateGateway? matchCrateGateway;
  final MetaBoostGateway? metaBoostGateway;
  final RewardedAdsGateway? adsGateway;
  final RewardedAdsPlayer? adsPlayer;
  final DateTime Function() now;

  @override
  State<ArenaLobbyPage> createState() => _ArenaLobbyPageState();
}

class _ArenaLobbyPageState extends State<ArenaLobbyPage>
    with WidgetsBindingObserver {
  ArenaPillar _pillar = ArenaPillar.online;
  int _modeIndex = 0;
  late final PageController _pageController = PageController();
  AppPreferences? _prefs;
  DailyStreak? _seenStreak;
  bool _offering = false;
  bool _shieldNoticeShown = false;
  MatchCratesSnapshot? _crateSnapshot;
  bool _loadingCrates = false;

  MatchCrateGateway get _effectiveCrateGateway =>
      widget.matchCrateGateway ?? const FirebaseMatchCrateGateway();

  MetaBoostGateway get _effectiveMetaBoostGateway =>
      widget.metaBoostGateway ?? const FirebaseMetaBoostGateway();

  static const _leaderboardEntry = GameEntry(
    title: 'Liderlik Tablosu',
    subtitle: '',
    icon: Icons.emoji_events_outlined,
    page: LeaderboardPage(),
    modern: true,
    requiresRepository: false,
    requiresAuth: true,
  );

  static const _friendsEntry = GameEntry(
    title: 'Arkadaşlar',
    subtitle: '',
    icon: Icons.people_outline_rounded,
    page: FriendsPage(),
    modern: true,
    requiresRepository: false,
    requiresPersistentAccount: true,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.resources.addListener(_onResources);
    MatchCrateService.instance.addListener(_onSharedServicesChanged);
    MetaBoostService.instance.addListener(_onSharedServicesChanged);
    _crateSnapshot = MatchCrateService.instance.snapshot;
    if (widget.loadResources) unawaited(widget.resources.start());
    unawaited(_refreshCratesAndBoosts());
  }

  void _onSharedServicesChanged() {
    if (!mounted) return;
    setState(() {
      if (MatchCrateService.instance.snapshot != null) {
        _crateSnapshot = MatchCrateService.instance.snapshot;
      }
    });
  }

  Future<void> _refreshCratesAndBoosts() async {
    final shouldFetchCrates =
        widget.matchCrateGateway != null ||
        (widget.loadResources && _effectiveCrateGateway.connected);
    if (shouldFetchCrates && _effectiveCrateGateway.connected) {
      if (mounted) setState(() => _loadingCrates = true);
      try {
        final fresh = await _effectiveCrateGateway.fetch();
        MatchCrateService.instance.applySnapshot(fresh);
        if (mounted) {
          setState(() {
            _crateSnapshot = fresh;
            _loadingCrates = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _loadingCrates = false);
      }
    }
    final shouldFetchBoosts =
        widget.metaBoostGateway != null ||
        (widget.loadResources && _effectiveMetaBoostGateway.connected);
    if (shouldFetchBoosts && _effectiveMetaBoostGateway.connected) {
      try {
        final fresh = await _effectiveMetaBoostGateway.fetch();
        MetaBoostService.instance.applySnapshot(fresh);
      } catch (_) {}
    }
  }

  Future<void> _handleCrateSlotTap(MatchCrateSlot slot) async {
    if (slot.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            '1v1 Online galibiyetleri ve günlük görev bonuslarıyla yeni maç kasası kazanabilirsin.',
          ),
        ),
      );
      return;
    }
    final snap = _crateSnapshot ?? MatchCratesSnapshot.empty(now: widget.now());
    await showMatchCrateDetailSheet(
      context,
      initialSnapshot: snap,
      slotIndex: slot.slotIndex,
      gateway: _effectiveCrateGateway,
      metaBoostGateway: _effectiveMetaBoostGateway,
      adsGateway: widget.adsGateway,
      adsPlayer: widget.adsPlayer,
      clock: widget.now,
      onSnapshotChanged: (next) {
        if (mounted) setState(() => _crateSnapshot = next);
      },
      onRewardsClaimed: () {
        if (widget.loadResources) unawaited(widget.resources.refresh());
        unawaited(_refreshCratesAndBoosts());
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _prefs == null;
    _prefs = PreferencesScope.maybeOf(context);
    if (first && _prefs != null && widget.loadResources) {
      unawaited(DailyReminders.sync(_prefs!));
    }
  }

  void _onResources() {
    final streak = widget.resources.streak;
    if (mounted &&
        streak != null &&
        streak.shieldConsumed &&
        !_shieldNoticeShown) {
      _shieldNoticeShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Seri Kalkanı devreye girdi, serin korundu!'),
          ),
        );
      });
    }
    final prefs = _prefs;
    if (!mounted || prefs == null || streak == null) return;
    if (identical(streak, _seenStreak)) return;
    _seenStreak = streak;
    unawaited(DailyReminders.sync(prefs, streak: streak));
    if (streak.playedToday &&
        !_offering &&
        !prefs.reminderOffered &&
        !prefs.notification('daily')) {
      unawaited(_offerReminders(prefs));
    }
  }

  Future<void> _offerReminders(AppPreferences prefs) async {
    _offering = true;
    await prefs.markReminderOffered();
    if (!mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Serini hatırlatalım mı?'),
        content: const Text(
          'Akşam 20:00’de tek bir hatırlatma; pazartesi ve pazar haftalık '
          'Passa duyurusu. Günde en fazla bir bildirim, 22:00–09:00 arası '
          'hiç yok. Ayarlardan istediğin an kapatabilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Şimdi değil'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hatırlat'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    final granted = await DailyReminders.enable(prefs);
    if (!granted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Bildirim izni verilmedi. Telefon ayarlarından açabilirsin.',
          ),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(covariant ArenaLobbyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loadResources && widget.active && !oldWidget.active) {
      unawaited(widget.resources.refresh());
      unawaited(_refreshCratesAndBoosts());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.active &&
        widget.loadResources) {
      unawaited(widget.resources.refresh());
      unawaited(_refreshCratesAndBoosts());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.resources.removeListener(_onResources);
    MatchCrateService.instance.removeListener(_onSharedServicesChanged);
    MetaBoostService.instance.removeListener(_onSharedServicesChanged);
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _open(GameEntry game) async {
    if (widget.onOpen != null) {
      widget.onOpen!(game);
      return;
    }
    await GameLauncher.open(context, game);
    if (mounted && widget.loadResources) await widget.resources.refresh();
  }

  Future<void> _page(Widget page) async {
    if (widget.onOpenPage != null) {
      widget.onOpenPage!(page);
      return;
    }
    await Navigator.of(context).push(LinkballRoute(builder: (_) => page));
    if (mounted && widget.loadResources) await widget.resources.refresh();
  }

  void _selectMode(int index) {
    if (_modeIndex == index) return;
    setState(() => _modeIndex = index);
    if (_pageController.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _pageController.jumpToPage(index);
      } else {
        _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  Future<void> _launchSelectedMode() async {
    final mode = _arenaModes[_modeIndex];
    switch (_pillar) {
      case ArenaPillar.online:
        await _open(
          GameEntry(
            title: mode.onlineMode.title,
            subtitle: mode.onlineMode.subtitle,
            icon: mode.icon,
            page: onlineModePage(mode.onlineMode, playKind: 'ranked'),
            requiresPersistentAccount: true,
            requiresRepository: false,
            modern: true,
            music: MusicTrack.competitive,
          ),
        );
      case ArenaPillar.friends:
        await _open(
          GameEntry(
            title: mode.onlineMode.title,
            subtitle: mode.onlineMode.subtitle,
            icon: mode.icon,
            page: onlineModePage(mode.onlineMode, playKind: 'friend'),
            requiresPersistentAccount: true,
            requiresRepository: false,
            modern: true,
            music: MusicTrack.competitive,
          ),
        );
      case ArenaPillar.bot:
        final def = mode.botDef;
        if (def != null) {
          await _open(
            GameEntry(
              title: def.entry.title,
              subtitle: def.entry.subtitle,
              icon: mode.icon,
              page: BotGameDetailPage(game: def),
              requiresRepository: false,
              modern: true,
              music: MusicTrack.menu,
              quietMusic: true,
            ),
          );
        } else if (mode.onlineMode == OnlinePlayMode.letterDuel) {
          await _open(GameCatalog.letterDuel);
        } else if (mode.onlineMode == OnlinePlayMode.playerAuction) {
          await _open(GameCatalog.playerAuction);
        } else {
          final manager = GameCatalog.games.firstWhere(
            (g) => g.title == 'Club Manager',
          );
          await _open(manager);
        }
    }
  }

  Future<void> _handleStreakTap(DailyStreak? streak) async {
    if (widget.onOpenDailyTab != null) {
      widget.onOpenDailyTab!();
      return;
    }
    if (streak == null) return;
    final game = await showDailyStreakSheet(context, streak);
    if (game != null && mounted) await _open(game);
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeMode = _arenaModes[_modeIndex];
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final heroStageHeight =
        176.0 + (textScale - 1.0).clamp(0.0, 1.5) * 112.0;

    return RefreshIndicator(
      onRefresh: () async {
        if (widget.loadResources) await widget.resources.refresh();
        await _refreshCratesAndBoosts();
      },
      child: ListView(
        key: const PageStorageKey('arena'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          ActiveMetaBoostStrip(
            snapshot: MetaBoostService.instance.snapshot,
            clock: widget.now,
            onTap: () => unawaited(
              _page(
                MetaBoostsPage(
                  gateway: _effectiveMetaBoostGateway,
                  crateGateway: _effectiveCrateGateway,
                ),
              ),
            ),
          ),
          _PillarSwitcher(
            key: const ValueKey('arena-pillar-switcher'),
            value: _pillar,
            onChanged: (next) => setState(() => _pillar = next),
          ),
          const SizedBox(height: 12),
          // Gold-rimmed swipeable hero stage + bottom SAHAYA ÇIK action button.
          Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 26),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: dark
                          ? [
                              p.stadiumTop.withValues(alpha: 0.94),
                              p.glass.withValues(alpha: 0.90),
                              p.pitchTurf.withValues(alpha: 0.92),
                            ]
                          : [
                              p.surface,
                              p.glass,
                              p.pitchTurf,
                            ],
                    ),
                    border: Border.all(
                      color: p.gold.withValues(alpha: dark ? 0.72 : 0.62),
                      width: 1.6,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.gold.withValues(alpha: dark ? 0.16 : 0.08),
                        blurRadius: 22,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22.5),
                    child: Stack(
                      children: [
                        // Subtle top stadium spotlight glow inside the hero stage.
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: const Alignment(0, -0.75),
                                  radius: 1.15,
                                  colors: [
                                    p.accent.withValues(
                                      alpha: dark ? 0.14 : 0.06,
                                    ),
                                    PitchColors.lime.withValues(
                                      alpha: dark ? 0.06 : 0.02,
                                    ),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 22, 12, 38),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                height: heroStageHeight,
                                child: PageView.builder(
                                  controller: _pageController,
                                  itemCount: _arenaModes.length,
                                  onPageChanged: (index) {
                                    if (mounted && _modeIndex != index) {
                                      setState(() => _modeIndex = index);
                                    }
                                  },
                                  itemBuilder: (context, index) => _ModeHeroSlide(
                                    spec: _arenaModes[index],
                                    pillar: _pillar,
                                    p: p,
                                    dark: dark,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (var i = 0; i < _arenaModes.length; i++)
                                    _ModeChip(
                                      label: _arenaModes[i].chip,
                                      selected: i == _modeIndex,
                                      onTap: () => _selectMode(i),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                left: 20,
                right: 20,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      gradient: LinearGradient(
                        colors: [
                          p.gold,
                          PitchColors.goldBright,
                          p.gold,
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        activeMode.ribbon,
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: 'Satoshi',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.4,
                          color: PitchColors.onAction,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 22,
                right: 22,
                bottom: 0,
                child: MatchdayActionButton(
                  key: const ValueKey('arena-play-cta'),
                  label: 'SAHAYA ÇIK',
                  trailingIcon: Icons.sports_rounded,
                  onPressed: _launchSelectedMode,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _QuickShortcutStrip(
            pillar: _pillar,
            onAllOnline: () => _open(GameCatalog.onlineRanked),
            onOpenRoom: () => _open(GameCatalog.onlineFriends),
            onJoinRoom: () => _open(GameCatalog.onlineFriends),
            onAllBot: () => _open(GameCatalog.vsBot),
            onDiscovery: () => _open(GameCatalog.discovery),
            onLeaderboard: () => _open(_leaderboardEntry),
            onFriends: () => _open(_friendsEntry),
            onAllModes: widget.onOpenModesTab,
          ),
          const SizedBox(height: 14),
          MatchCrateShelf(
            snapshot:
                _crateSnapshot ?? MatchCratesSnapshot.empty(now: widget.now()),
            loading: _loadingCrates,
            clock: widget.now,
            onSlotTap: (slot) => unawaited(_handleCrateSlotTap(slot)),
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: widget.resources,
            builder: (context, _) => _ArenaBottomCards(
              streak: widget.resources.streak,
              missions: widget.resources.missions,
              now: widget.now,
              onStreakTap: () => _handleStreakTap(widget.resources.streak),
              onMissionsTap: () => _page(const ProgressionCenterPage()),
            ),
          ),
          const SizedBox(height: 14),
          FreeRewardsEntryBanner(
            key: const ValueKey('arena-free-rewards-card'),
            subtitle: 'Günlük hediye, Maç Kumbarası ve Çark',
            onTap:
                widget.onOpenFreeRewards ??
                () => unawaited(
                  showFreeRewardsHubDialog(
                    context,
                    onChanged: () => unawaited(widget.resources.refresh()),
                  ),
                ),
          ),
          const SizedBox(height: 12),
          FreeRewardsEntryBanner(
            key: const ValueKey('arena-meta-boosts-card'),
            title: 'Meta Takviyeler',
            subtitle: 'Çifte Coin, Kasa Hızlandırıcı, Seri Kalkanı ve dahası',
            ctaLabel: 'Aç',
            onTap: () => unawaited(
              _page(
                MetaBoostsPage(
                  gateway: _effectiveMetaBoostGateway,
                  crateGateway: _effectiveCrateGateway,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const AccountLinkCard(),
        ],
      ),
    );
  }
}

class _PillarSwitcher extends StatelessWidget {
  const _PillarSwitcher({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final ArenaPillar value;
  final ValueChanged<ArenaPillar> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.glass,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: p.border),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PillarSegment(
              label: '1v1 Online',
              selected: value == ArenaPillar.online,
              liveDot: true,
              dark: dark,
              onTap: () => onChanged(ArenaPillar.online),
            ),
            const SizedBox(width: 4),
            _PillarSegment(
              label: 'Botla Kapış',
              selected: value == ArenaPillar.bot,
              dark: dark,
              onTap: () => onChanged(ArenaPillar.bot),
            ),
            const SizedBox(width: 4),
            _PillarSegment(
              label: 'Arkadaşla',
              selected: value == ArenaPillar.friends,
              dark: dark,
              onTap: () => onChanged(ArenaPillar.friends),
            ),
          ],
        ),
      ),
    );
  }
}

class _PillarSegment extends StatelessWidget {
  const _PillarSegment({
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
    this.liveDot = false,
  });

  final String label;
  final bool selected;
  final bool dark;
  final bool liveDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        inMutuallyExclusiveGroup: true,
        label: label,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: selected
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [PitchColors.lime, PitchColors.limeDeep],
                      )
                    : null,
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: PitchColors.lime.withValues(
                            alpha: dark ? 0.28 : 0.16,
                          ),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected ? PitchColors.onAction : p.muted,
                      ),
                    ),
                    if (liveDot) ...[
                      const SizedBox(width: 5),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? PitchColors.onAction : p.success,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeHeroSlide extends StatelessWidget {
  const _ModeHeroSlide({
    required this.spec,
    required this.pillar,
    required this.p,
    required this.dark,
  });

  final _ArenaModeSpec spec;
  final ArenaPillar pillar;
  final PitchColors p;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final title = switch (pillar) {
      ArenaPillar.bot => spec.botTitle,
      ArenaPillar.online || ArenaPillar.friends => spec.onlineTitle,
    };
    final subtitle = switch (pillar) {
      ArenaPillar.online => spec.onlineSub,
      ArenaPillar.bot => spec.botSub,
      ArenaPillar.friends => spec.friendSub,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Glowing central crest flanked by subtle cyan/lime jersey accents.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Transform.rotate(
                angle: -0.14,
                child: Icon(
                  Icons.checkroom_rounded,
                  size: 32,
                  color: p.accent.withValues(alpha: dark ? 0.55 : 0.42),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      PitchColors.lime.withValues(alpha: dark ? 0.24 : 0.14),
                      p.accent.withValues(alpha: dark ? 0.16 : 0.08),
                      p.surface,
                    ],
                  ),
                  border: Border.all(
                    color: p.accent.withValues(alpha: 0.65),
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: PitchColors.lime.withValues(
                        alpha: dark ? 0.22 : 0.10,
                      ),
                      blurRadius: 18,
                    ),
                    BoxShadow(
                      color: p.accent.withValues(alpha: dark ? 0.18 : 0.08),
                      blurRadius: 14,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(
                  spec.icon,
                  size: 38,
                  color: dark ? PitchColors.lime : p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Transform.rotate(
                angle: 0.14,
                child: Icon(
                  Icons.checkroom_rounded,
                  size: 32,
                  color: PitchColors.lime.withValues(
                    alpha: dark ? 0.55 : 0.42,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Flexible(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 21,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
                height: 1.12,
                color: p.text,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Flexible(
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                height: 1.3,
                color: p.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? PitchColors.lime : p.glass,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? PitchColors.lime : p.border,
              ),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? PitchColors.onAction : p.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickShortcutStrip extends StatelessWidget {
  const _QuickShortcutStrip({
    required this.pillar,
    required this.onAllOnline,
    required this.onOpenRoom,
    required this.onJoinRoom,
    required this.onAllBot,
    required this.onDiscovery,
    required this.onLeaderboard,
    required this.onFriends,
    this.onAllModes,
  });

  final ArenaPillar pillar;
  final VoidCallback onAllOnline;
  final VoidCallback onOpenRoom;
  final VoidCallback onJoinRoom;
  final VoidCallback onAllBot;
  final VoidCallback onDiscovery;
  final VoidCallback onLeaderboard;
  final VoidCallback onFriends;
  final VoidCallback? onAllModes;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final items = switch (pillar) {
      ArenaPillar.online => <(String, IconData, VoidCallback)>[
        ('Tüm ${OnlinePlayMode.values.length} Online Mod', Icons.public_rounded, onAllOnline),
        ('Ortak Oyuncu Keşfi', Icons.link_rounded, onDiscovery),
        ('Liderlik Tablosu', Icons.emoji_events_outlined, onLeaderboard),
        ('Arkadaşlar', Icons.people_outline_rounded, onFriends),
      ],
      ArenaPillar.bot => <(String, IconData, VoidCallback)>[
        ('Tüm Bot Modları', Icons.smart_toy_outlined, onAllBot),
        ('Ortak Oyuncu Keşfi', Icons.link_rounded, onDiscovery),
        if (onAllModes != null) ('Tüm Modlar', Icons.grid_view_rounded, onAllModes!),
      ],
      ArenaPillar.friends => <(String, IconData, VoidCallback)>[
        ('Oda Aç', Icons.add_circle_outline_rounded, onOpenRoom),
        ('Kodu Gir', Icons.pin_outlined, onJoinRoom),
        ('Arkadaşlar', Icons.people_outline_rounded, onFriends),
        ('Ortak Oyuncu Keşfi', Icons.link_rounded, onDiscovery),
      ],
    };

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Semantics(
              button: true,
              child: Material(
                color: p.glass,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: items[i].$3,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(items[i].$2, size: 16, color: p.accent),
                        const SizedBox(width: 6),
                        Text(
                          items[i].$1,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: p.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ArenaBottomCards extends StatelessWidget {
  const _ArenaBottomCards({
    required this.streak,
    required this.missions,
    required this.now,
    required this.onStreakTap,
    required this.onMissionsTap,
  });

  final DailyStreak? streak;
  final MissionProfile? missions;
  final DateTime Function() now;
  final VoidCallback onStreakTap;
  final VoidCallback onMissionsTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;

    final played = streak?.played.length ?? 0;
    final rawTotal = streak?.total ?? 6;
    final total = rawTotal <= 0 ? 6 : rawTotal;
    final progress = (played / total).clamp(0.0, 1.0);
    final flameText = streak == null
        ? 'Seri Başlat'
        : streak!.repairStreak > 0
        ? 'Kurtar · ${streak!.repairStreak}g'
        : streak!.streak > 0
        ? '${streak!.streak} Gün'
        : 'Seri Başlat';

    final readyCount =
        missions?.daily
            .where(
              (m) => m.enabled && m.claimable && !m.claimed && !m.limitReached,
            )
            .length ??
        0;
    final readyCoins = missions?.readyDailyCoins ?? 0;
    final crateBadge = readyCount > 0
        ? '$readyCount ÖDÜL HAZIR'
        : readyCoins > 0
        ? '${groupedNumber(readyCoins)} COİN HAZIR'
        : 'ÖDÜLLERİ AÇ';
    final crateHighlighted = readyCount > 0 || readyCoins > 0;
    final crateFooter = missions != null
        ? '${missions!.dailyCompletedCount}/${missions!.dailyClaimLimit} görev tamam'
        : 'Görevlerini tamamla, ödül kazan';

    final dailyCard = Semantics(
      key: const ValueKey('arena-daily-streak-card'),
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onStreakTap,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 20,
            borderColor: p.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'GÜNÜN SERİSİ',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Satoshi',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      size: 16,
                      color: hubAmber(context),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        flameText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: p.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: 68,
                  height: 68,
                  child: CustomPaint(
                    painter: _StreakRingPainter(
                      progress: progress,
                      trackColor: p.border,
                      fillColor: PitchColors.lime,
                    ),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$played / $total',
                          style: TextStyle(
                            fontFamily: 'Satoshi',
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: p.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Günün Maçları & Futbolcusu · 0 Enerji',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    height: 1.25,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 6),
                DailyResetCountdown(now: now),
              ],
            ),
          ),
        ),
      ),
    );

    final crateCard = Semantics(
      key: const ValueKey('arena-missions-crate-card'),
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onMissionsTap,
          child: MatchdayGlassCard(
            padding: const EdgeInsets.all(14),
            borderRadius: 20,
            borderColor: p.gold.withValues(alpha: dark ? 0.50 : 0.40),
            glowColor: crateHighlighted ? p.gold : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'GÖREV & SANDIK',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Satoshi',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                    color: p.text,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        PitchColors.goldBright,
                        p.gold,
                        const Color(0xFF936A1B),
                      ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: p.gold.withValues(alpha: dark ? 0.34 : 0.18),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.inventory_2_rounded,
                    size: 30,
                    color: PitchColors.onAction,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: crateHighlighted
                        ? const LinearGradient(
                            colors: [PitchColors.lime, PitchColors.limeDeep],
                          )
                        : null,
                    color: crateHighlighted ? null : p.goldSoft,
                    border: crateHighlighted
                        ? null
                        : Border.all(color: p.gold.withValues(alpha: 0.45)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      crateBadge,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: crateHighlighted ? PitchColors.onAction : p.gold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  crateFooter,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11.5,
                    height: 1.25,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 310 * scale ? 2 : 1;
        if (columns == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [dailyCard, const SizedBox(height: 12), crateCard],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: dailyCard),
              const SizedBox(width: 12),
              Expanded(child: crateCard),
            ],
          ),
        );
      },
    );
  }
}

class _StreakRingPainter extends CustomPainter {
  const _StreakRingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
  });

  final double progress;
  final Color trackColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - 7) / 2;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;
    final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    final arcPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _StreakRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.fillColor != fillColor;
}
