import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../app/app_preferences.dart';
import '../app/bot_game_catalog.dart';
import '../app/game_audio.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../models/daily_streak.dart';
import '../models/friend_models.dart';
import '../models/match_crate_models.dart';
import '../models/meta_boost_models.dart';
import '../models/mission_models.dart';
import '../models/season_pass.dart';
import '../online/online_mode_catalog.dart';
import '../online/online_mode_route.dart';
import '../services/auth_service.dart';
import '../services/daily_reminders.dart';
import '../services/experience/season_gateway.dart';
import '../services/friends_service.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../services/rewarded_ads_gateway.dart';
import '../services/rewarded_ads_player.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/free_rewards_hub_dialog.dart';
import '../widgets/hub_ui.dart';
import '../widgets/join_friend_room_sheet.dart';
import '../widgets/match_crate_shelf.dart';
import '../widgets/match_crate_sheet.dart';
import '../widgets/stadium_backdrop.dart';
import 'app_home_page.dart';
import 'bot_game_detail_page.dart';
import 'daily_hub_page.dart';
import 'friend_match_invites_section.dart';
import 'meta_boosts_page.dart';
import 'progression_center_page.dart';
import 'season_pass_page.dart';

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
    botSub: 'İlk 3 el · 3 bot seviyesi · hesap gerekmez',
    friendSub: 'Özel oda aç · arkadaşınla gizli harf düellosu',
    icon: Icons.spellcheck_rounded,
    onlineMode: OnlinePlayMode.letterDuel,
    botDef: BotGameCatalog.letterDuel,
  ),
  _ArenaModeSpec(
    id: 'player_auction',
    chip: 'Açık Artırma',
    onlineTitle: 'AÇIK ARTIRMA',
    botTitle: 'AÇIK ARTIRMA',
    ribbon: 'TRANSFER MASASI · 5’Lİ KUR',
    onlineSub: '20 bütçeyle 14 futbolcudan en değerli 5’liyi kur',
    botSub: '20 bütçe · 5’li kadro · 3 bot seviyesi',
    friendSub: 'Özel oda aç · arkadaşınla transfer masası düellosu',
    icon: Icons.sell_outlined,
    onlineMode: OnlinePlayMode.playerAuction,
    botDef: BotGameCatalog.playerAuction,
  ),
];

/// Main Matchday Arena Lobby ("Ortak Saha: Maç Günü Edition") —
/// Hibrit J/E (VIP Stadyum Loca & Panoramik Köprü) layout.
class ArenaLobbyPage extends StatefulWidget {
  const ArenaLobbyPage({
    super.key,
    required this.resources,
    this.loadResources = true,
    this.active = true,
    this.avatarId = 'starter_ball',
    this.onOpen,
    this.onOpenPage,
    this.onOpenDailyTab,
    this.onOpenModesTab,
    this.onOpenFreeRewards,
    this.matchCrateGateway,
    this.metaBoostGateway,
    this.seasonGateway,
    this.adsGateway,
    this.adsPlayer,
    this.enableHeroFloat,
    this.matchInvitesStream,
    this.resolveRoomCode,
    this.now = DateTime.now,
  });

  final HomeResourcesController resources;
  final bool loadResources;
  final bool active;
  final String avatarId;
  final ValueChanged<GameEntry>? onOpen;
  final ValueChanged<Widget>? onOpenPage;
  final VoidCallback? onOpenDailyTab;
  final VoidCallback? onOpenModesTab;
  final VoidCallback? onOpenFreeRewards;
  final MatchCrateGateway? matchCrateGateway;
  final MetaBoostGateway? metaBoostGateway;
  final SeasonGateway? seasonGateway;
  final RewardedAdsGateway? adsGateway;
  final RewardedAdsPlayer? adsPlayer;
  final bool? enableHeroFloat;
  final Stream<List<FriendMatchInvite>>? matchInvitesStream;
  final Future<ResolvedFriendRoom> Function(String code)? resolveRoomCode;
  final DateTime Function() now;

  @override
  State<ArenaLobbyPage> createState() => _ArenaLobbyPageState();
}

class _ArenaLobbyPageState extends State<ArenaLobbyPage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  ArenaPillar _pillar = ArenaPillar.online;
  int _modeIndex = 0;
  late final PageController _pageController = PageController();
  late final AnimationController _floatController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
    value: 0.5,
  );
  late final Animation<double> _floatOffset = Tween<double>(
    begin: -4.0,
    end: 4.0,
  ).animate(
    CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
  );
  bool _assetsPrecached = false;
  AppPreferences? _prefs;
  DailyStreak? _seenStreak;
  bool _offering = false;
  bool _shieldNoticeShown = false;
  MatchCratesSnapshot? _crateSnapshot;
  bool _loadingCrates = false;
  SeasonPass? _seasonPass;
  DateTime? _lastTelemetryRefreshedAt;
  static const Duration telemetryCooldown = Duration(seconds: 60);

  bool get _isWidgetTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains(
        'TestWidgetsFlutterBinding',
      );

  void _syncFloatAnimation(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final allowFloat = widget.enableHeroFloat ?? !_isWidgetTestBinding;
    final shouldRun = allowFloat && widget.active && !disableAnimations;
    if (shouldRun) {
      if (!_floatController.isAnimating) {
        _floatController.repeat(reverse: true);
      }
    } else {
      if (_floatController.isAnimating) {
        _floatController.stop();
      }
      if (_floatController.value != 0.5) {
        _floatController.value = 0.5;
      }
    }
  }

  MatchCrateGateway get _effectiveCrateGateway =>
      widget.matchCrateGateway ?? const FirebaseMatchCrateGateway();

  MetaBoostGateway get _effectiveMetaBoostGateway =>
      widget.metaBoostGateway ?? const FirebaseMetaBoostGateway();

  SeasonGateway get _effectiveSeasonGateway =>
      widget.seasonGateway ?? const SeasonGateway();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.resources.addListener(_onResources);
    MatchCrateService.instance.addListener(_onSharedServicesChanged);
    MetaBoostService.instance.addListener(_onSharedServicesChanged);
    _crateSnapshot = MatchCrateService.instance.snapshot;
    if (widget.loadResources) unawaited(widget.resources.start());
    unawaited(_refreshLobbyTelemetry());
  }

  void _onSharedServicesChanged() {
    if (!mounted) return;
    setState(() {
      if (MatchCrateService.instance.snapshot != null) {
        _crateSnapshot = MatchCrateService.instance.snapshot;
      }
    });
  }

  Future<void> _refreshLobbyTelemetry({bool force = false}) async {
    final now = widget.now();
    final usesDefaultGateways =
        widget.matchCrateGateway == null &&
        widget.metaBoostGateway == null &&
        widget.seasonGateway == null;
    if (usesDefaultGateways &&
        widget.loadResources &&
        widget.resources.usesBootstrap) {
      if (mounted) {
        setState(() {
          if (widget.resources.seasonPass != null) {
            _seasonPass = widget.resources.seasonPass;
          }
          if (MatchCrateService.instance.snapshot != null) {
            _crateSnapshot = MatchCrateService.instance.snapshot;
          }
        });
      }
      return;
    }
    if (!force &&
        _lastTelemetryRefreshedAt != null &&
        now.difference(_lastTelemetryRefreshedAt!) < telemetryCooldown) {
      return;
    }
    _lastTelemetryRefreshedAt = now;
    final cratesFresh =
        !force &&
        widget.matchCrateGateway == null &&
        MatchCrateService.instance.isFresh(telemetryCooldown, now: now);
    final shouldFetchCrates =
        !cratesFresh &&
        (widget.matchCrateGateway != null ||
            (widget.loadResources && _effectiveCrateGateway.connected));
    if (shouldFetchCrates && _effectiveCrateGateway.connected) {
      if (mounted) setState(() => _loadingCrates = true);
      try {
        final fresh = await _effectiveCrateGateway.fetch();
        MatchCrateService.instance.applySnapshot(fresh, at: now);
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
    final boostsFresh =
        !force &&
        widget.metaBoostGateway == null &&
        MetaBoostService.instance.isFresh(telemetryCooldown, now: now);
    final shouldFetchBoosts =
        !boostsFresh &&
        (widget.metaBoostGateway != null ||
            (widget.loadResources && _effectiveMetaBoostGateway.connected));
    if (shouldFetchBoosts && _effectiveMetaBoostGateway.connected) {
      try {
        final fresh = await _effectiveMetaBoostGateway.fetch();
        MetaBoostService.instance.applySnapshot(fresh, at: now);
      } catch (_) {}
    }
    final shouldFetchSeason =
        widget.seasonGateway != null ||
        (widget.loadResources && _effectiveSeasonGateway.connected);
    if (shouldFetchSeason && _effectiveSeasonGateway.connected) {
      try {
        final fresh = await _effectiveSeasonGateway.load();
        if (mounted) setState(() => _seasonPass = fresh);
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
      avatarForFrame: widget.avatarId,
      clock: widget.now,
      onSnapshotChanged: (next) {
        if (mounted) setState(() => _crateSnapshot = next);
      },
      onRewardsClaimed: () {
        if (widget.loadResources) {
          unawaited(widget.resources.refresh(force: true));
        }
        unawaited(_refreshLobbyTelemetry(force: true));
      },
    );
  }

  List<_ArenaModeSpec> get _visibleModes => _arenaModes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _prefs == null;
    _prefs = PreferencesScope.maybeOf(context);
    if (first && _prefs != null && widget.loadResources) {
      unawaited(DailyReminders.sync(_prefs!));
    }
    if (!_assetsPrecached) {
      _assetsPrecached = true;
      final modes = _visibleModes;
      for (final (asset, width) in <(String, int)>[
        (kArenaJeTunnelBgAsset, 900),
        (arenaJeModeAsset(modes[_modeIndex.clamp(0, modes.length - 1)].id), 512),
        (kArenaJeHudCrestAsset, 128),
        (kArenaJeHudCoinAsset, 64),
        (kArenaJeHudEnergyAsset, 64),
        (kArenaJeHudGiftAsset, 128),
      ]) {
        unawaited(
          precacheImage(
            ResizeImage(AssetImage(asset), width: width),
            context,
            onError: (_, _) {},
          ),
        );
      }
    }
    _syncFloatAnimation(context);
  }

  void _onResources() {
    if (mounted && widget.resources.seasonPass != null &&
        !identical(_seasonPass, widget.resources.seasonPass)) {
      setState(() => _seasonPass = widget.resources.seasonPass);
    }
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
    if (widget.active != oldWidget.active ||
        widget.enableHeroFloat != oldWidget.enableHeroFloat) {
      _syncFloatAnimation(context);
    }
    if (widget.loadResources && widget.active && !oldWidget.active) {
      unawaited(widget.resources.refresh());
      unawaited(_refreshLobbyTelemetry());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.active &&
        widget.loadResources) {
      unawaited(widget.resources.refresh());
      unawaited(_refreshLobbyTelemetry());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.resources.removeListener(_onResources);
    MatchCrateService.instance.removeListener(_onSharedServicesChanged);
    MetaBoostService.instance.removeListener(_onSharedServicesChanged);
    _floatController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _open(GameEntry game) async {
    if (widget.onOpen != null) {
      widget.onOpen!(game);
      return;
    }
    await GameLauncher.open(context, game);
    if (mounted && widget.loadResources) {
      await widget.resources.refresh(force: true);
    }
  }

  Future<void> _page(Widget page) async {
    if (widget.onOpenPage != null) {
      widget.onOpenPage!(page);
      return;
    }
    await Navigator.of(context).push(LinkballRoute(builder: (_) => page));
    if (mounted && widget.loadResources) {
      await widget.resources.refresh(force: true);
    }
  }

  void _setPillar(ArenaPillar next) {
    if (_pillar == next) return;
    setState(() => _pillar = next);
  }

  void _selectMode(int index) {
    final modes = _visibleModes;
    final target = index.clamp(0, modes.length - 1);
    if (_modeIndex == target) return;
    setState(() => _modeIndex = target);
    if (_pageController.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _pageController.jumpToPage(target);
      } else {
        _pageController.animateToPage(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  void _stepMode(int delta) {
    final count = _visibleModes.length;
    final next = (_modeIndex + delta + count) % count;
    _selectMode(next);
  }

  Future<void> _launchSelectedMode() async {
    final modes = _visibleModes;
    final mode = modes[_modeIndex.clamp(0, modes.length - 1)];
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

  void _openFreeRewards() {
    if (widget.onOpenFreeRewards != null) {
      widget.onOpenFreeRewards!();
      return;
    }
    unawaited(
      showFreeRewardsHubDialog(
        context,
        onChanged: () => unawaited(widget.resources.refresh(force: true)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final modes = _visibleModes;
    final safeIndex = _modeIndex.clamp(0, modes.length - 1);
    final activeMode = modes[safeIndex];
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return RefreshIndicator(
      onRefresh: () async {
        if (widget.loadResources) await widget.resources.refresh(force: true);
        await _refreshLobbyTelemetry(force: true);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compactHeight =
              constraints.maxHeight.isFinite && constraints.maxHeight < 560;
          final heroHeight = (compactHeight ? 180.0 : 204.0) +
              (textScale - 1.0).clamp(0.0, 1.5) * 116.0;
          final emblemSize = compactHeight ? 108.0 : 144.0;

          return ListView(
            key: const PageStorageKey('arena'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            children: [
              // 1. Single-line VIP Canopy Telemetry Strip.
              ListenableBuilder(
                listenable: widget.resources,
                builder: (context, _) => _ArenaCanopyBar(
                  key: const ValueKey('arena-canopy-bar'),
                  seasonPass: _seasonPass,
                  metaBoosts: MetaBoostService.instance.snapshot,
                  streak: widget.resources.streak,
                  missions: widget.resources.missions,
                  now: widget.now,
                  onSeasonTap: () => unawaited(
                    _page(SeasonPassPage(gateway: _effectiveSeasonGateway)),
                  ),
                  onMetaBoostsTap: () => unawaited(
                    _page(
                      MetaBoostsPage(
                        gateway: _effectiveMetaBoostGateway,
                        crateGateway: _effectiveCrateGateway,
                      ),
                    ),
                  ),
                  onStreakTap: () =>
                      unawaited(_handleStreakTap(widget.resources.streak)),
                  onFreeRewardsTap: _openFreeRewards,
                  onMissionsTap: () =>
                      unawaited(_page(const ProgressionCenterPage())),
                ),
              ),
              SizedBox(height: compactHeight ? 4 : 6),

              // 2. Frameless Tunnel Hero Stage.
              _PanoramicHeroStage(
                modes: modes,
                activeMode: activeMode,
                activeIndex: safeIndex,
                floatOffset: _floatOffset,
                pillar: _pillar,
                controller: _pageController,
                heroHeight: heroHeight,
                emblemSize: emblemSize,
                p: p,
                dark: dark,
                onPageChanged: (index) {
                  final clamped = index.clamp(0, _visibleModes.length - 1);
                  if (mounted && _modeIndex != clamped) {
                    setState(() => _modeIndex = clamped);
                  }
                },
                onPrev: () => _stepMode(-1),
                onNext: () => _stepMode(1),
              ),
              SizedBox(height: compactHeight ? 4 : 6),

              // 3. Floating Metallic Control Console.
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    gradient: dark
                        ? const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF111C24), Color(0xFF1B2934)],
                          )
                        : null,
                    color: dark ? null : p.glass.withValues(alpha: 0.92),
                    border: Border.all(
                      color: dark
                          ? Colors.white.withValues(alpha: 0.12)
                          : p.border,
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: dark ? 0.36 : 0.08,
                        ),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.white.withValues(
                                alpha: dark ? 0.22 : 0.55,
                              ),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: SingleChildScrollView(
                          key: const ValueKey('arena-mode-rail'),
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0; i < modes.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                _ModeChip(
                                  label: modes[i].chip,
                                  selected: i == safeIndex,
                                  onTap: () => _selectMode(i),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (widget.matchInvitesStream != null ||
                  (Firebase.apps.isNotEmpty &&
                      AuthService.isGoogleAccount &&
                      (widget.resources.account?.linked ?? true)))
                FriendMatchInvitesSection(
                  stream: widget.matchInvitesStream,
                  compact: true,
                ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 328),
                  child: _PillarSwitcher(
                    key: const ValueKey('arena-pillar-switcher'),
                    value: _pillar,
                    onChanged: _setPillar,
                  ),
                ),
              ),
              if (_pillar != ArenaPillar.bot) ...[
                const SizedBox(height: 5),
                Center(
                  child: _AllOnlineModesPill(
                    key: const ValueKey('arena-all-online-modes'),
                    friendsMode: _pillar == ArenaPillar.friends,
                    onTap: () => unawaited(
                      _open(
                        _pillar == ArenaPillar.friends
                            ? GameCatalog.onlineFriends
                            : GameCatalog.onlineRanked,
                      ),
                    ),
                  ),
                ),
              ],
              if (_pillar == ArenaPillar.friends) ...[
                const SizedBox(height: 5),
                _FriendRoomQuickRow(
                  onOpenRoom: () => unawaited(_open(GameCatalog.onlineFriends)),
                  onJoinRoom: () => unawaited(
                    showJoinFriendRoomSheet(
                      context,
                      persistentAccount: widget.resources.account?.linked,
                      resolveCode: widget.resolveRoomCode,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 256),
                  child: MatchdayActionButton(
                    key: const ValueKey('arena-play-cta'),
                    label: 'SAHAYA ÇIK',
                    trailingIcon: Icons.sports_rounded,
                    topColor: const Color(0xFFD4FF52),
                    bottomColor: const Color(0xFF7DD612),
                    lipColor: const Color(0xFF4C9900),
                    lipHeight: 5.0,
                    onPressed: _launchSelectedMode,
                  ),
                ),
              ),
              SizedBox(height: compactHeight ? 6 : 8),

              // 4. 4-Slot Match Crate Shelf anchored above bottom navigation.
              MatchCrateShelf(
                snapshot:
                    _crateSnapshot ??
                    MatchCratesSnapshot.empty(now: widget.now()),
                loading: _loadingCrates,
                clock: widget.now,
                onSlotTap: (slot) => unawaited(_handleCrateSlotTap(slot)),
              ),
              const SizedBox(height: 10),

              // 5. Compact Guest Account Link Card (renders empty for linked accounts).
              AccountLinkCard(linked: widget.resources.account?.linked),
            ],
          );
        },
      ),
    );
  }
}

/// Top single-line VIP skybox telemetry strip.
class _AllOnlineModesPill extends StatelessWidget {
  const _AllOnlineModesPill({
    super.key,
    required this.friendsMode,
    required this.onTap,
  });

  final bool friendsMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = friendsMode
        ? (dark ? PitchColors.goldBright : p.gold)
        : p.accent;
    final label = friendsMode
        ? 'Tüm Oda Modları (15) ›'
        : 'Tüm Online Modlar (15) ›';

    return Material(
      color: dark
          ? const Color(0xFF0E1B24).withValues(alpha: 0.84)
          : p.surface.withValues(alpha: 0.92),
      shape: StadiumBorder(
        side: BorderSide(
          color: accent.withValues(alpha: dark ? 0.42 : 0.34),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                friendsMode ? Icons.groups_rounded : Icons.public_rounded,
                size: 13,
                color: accent,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: dark ? p.text : accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArenaCanopyBar extends StatelessWidget {
  const _ArenaCanopyBar({
    super.key,
    required this.seasonPass,
    required this.metaBoosts,
    required this.streak,
    required this.missions,
    required this.now,
    required this.onSeasonTap,
    required this.onMetaBoostsTap,
    required this.onStreakTap,
    required this.onFreeRewardsTap,
    required this.onMissionsTap,
  });

  final SeasonPass? seasonPass;
  final MetaBoostsSnapshot? metaBoosts;
  final DailyStreak? streak;
  final MissionProfile? missions;
  final DateTime Function() now;
  final VoidCallback onSeasonTap;
  final VoidCallback onMetaBoostsTap;
  final VoidCallback onStreakTap;
  final VoidCallback onFreeRewardsTap;
  final VoidCallback onMissionsTap;

  static String _shortBoostPrefix(String boostId) => switch (boostId) {
    'meta_double_coin' => '2x Coin',
    'meta_double_wheel' => '2x Çark',
    'meta_double_season_xp' => '2x Sezon',
    'meta_ad_free_day' => 'Reklamsız',
    _ => 'Aktif',
  };

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;

    final sp = seasonPass;
    final spProgress = sp == null
        ? 0.0
        : sp.level >= sp.maxLevel
        ? 1.0
        : ((sp.sp % sp.stepSp) / sp.stepSp).clamp(0.0, 1.0);

    final activeTimed = metaBoosts?.activeTimedBoosts(now()) ?? const [];
    final boostLabel = activeTimed.isNotEmpty
        ? '${_shortBoostPrefix(activeTimed.first.def.id)} · ${formatMetaBoostRemaining(activeTimed.first.remaining)}'
        : 'Takviyeler';
    final boostActive = activeTimed.isNotEmpty;

    final rawTotal = streak?.total ?? 6;
    final streakTotal = rawTotal <= 0 ? 6 : rawTotal;
    final streakPlayed = streak?.played.length ?? 0;
    final streakLabel = streak == null
        ? 'Seri'
        : '$streakPlayed/$streakTotal';

    final readyCount =
        missions?.daily
            .where(
              (m) => m.enabled && m.claimable && !m.claimed && !m.limitReached,
            )
            .length ??
        0;

    final seasonPill = _CanopyPill(
      pillKey: const ValueKey('arena-season-canopy-pill'),
      icon: Icons.military_tech_rounded,
      iconColor: dark ? PitchColors.goldBright : p.gold,
      accentColor: p.gold,
      highlighted: sp != null,
      onTap: onSeasonTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            sp != null ? 'SEZON · Sv. ${sp.level}' : 'Sezon Rotası',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Satoshi',
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: p.text,
            ),
          ),
          if (sp != null) ...[
            const SizedBox(height: 2.5),
            SizedBox(
              width: 72,
              height: 3.5,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: p.border.withValues(alpha: 0.7)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: spProgress,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [p.gold, PitchColors.lime],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );

    final boostsPill = _CanopyPill(
      pillKey: const ValueKey('arena-meta-boosts-card'),
      icon: Icons.bolt_rounded,
      iconColor: boostActive ? p.limeInk : p.accent,
      accentColor: boostActive ? PitchColors.lime : p.accent,
      highlighted: boostActive,
      onTap: onMetaBoostsTap,
      label: boostLabel,
    );

    final streakPill = _CanopyPill(
      pillKey: const ValueKey('arena-daily-streak-card'),
      icon: Icons.local_fire_department_rounded,
      iconColor: hubAmber(context),
      accentColor: hubAmber(context),
      highlighted: streak != null && streak!.streak > 0,
      onTap: onStreakTap,
      label: streakLabel,
    );

    final wheelPill = _CanopyPill(
      pillKey: const ValueKey('arena-free-rewards-card'),
      icon: Icons.casino_outlined,
      iconColor: dark ? PitchColors.goldBright : p.gold,
      accentColor: p.gold,
      onTap: onFreeRewardsTap,
      label: 'Çark',
    );

    final missionsPill = _CanopyPill(
      pillKey: const ValueKey('arena-missions-crate-card'),
      icon: Icons.inventory_2_outlined,
      iconColor: readyCount > 0 ? p.limeInk : p.muted,
      accentColor: readyCount > 0 ? PitchColors.lime : p.border,
      highlighted: readyCount > 0,
      onTap: onMissionsTap,
      label: readyCount > 0 ? '$readyCount' : 'Görev',
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: dark
              ? const Color(0xFF0C161C).withValues(alpha: 0.78)
              : p.glass.withValues(alpha: 0.90),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: 0.10)
                : p.border.withValues(alpha: 0.9),
            width: 0.9,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wrapLayout =
                      constraints.maxWidth < 280 || textScale > 1.35;
                  if (wrapLayout) {
                    return Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        seasonPill,
                        boostsPill,
                        streakPill,
                        wheelPill,
                        missionsPill,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      seasonPill,
                      const SizedBox(width: 6),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                boostsPill,
                                const SizedBox(width: 5),
                                streakPill,
                                const SizedBox(width: 5),
                                wheelPill,
                                const SizedBox(width: 5),
                                missionsPill,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    PitchColors.goldBright.withValues(
                      alpha: dark ? 0.35 : 0.22,
                    ),
                    Colors.white.withValues(alpha: dark ? 0.14 : 0.28),
                    p.accent.withValues(alpha: dark ? 0.35 : 0.22),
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

class _CanopyPill extends StatelessWidget {
  const _CanopyPill({
    required this.pillKey,
    required this.icon,
    required this.iconColor,
    required this.accentColor,
    required this.onTap,
    this.label,
    this.child,
    this.highlighted = false,
  });

  final Key pillKey;
  final IconData icon;
  final Color iconColor;
  final Color accentColor;
  final VoidCallback onTap;
  final String? label;
  final Widget? child;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: pillKey,
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 30),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: highlighted
                  ? accentColor.withValues(alpha: dark ? 0.16 : 0.14)
                  : p.surface.withValues(alpha: dark ? 0.72 : 0.92),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: highlighted
                    ? accentColor.withValues(alpha: dark ? 0.65 : 0.55)
                    : p.border,
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13.5, color: iconColor),
                const SizedBox(width: 4),
                Flexible(
                  child:
                      child ??
                      Text(
                        label ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Satoshi',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: p.text,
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
}

/// Frameless floating mode showcase sitting directly over the VIP skybox glass.
class _PanoramicHeroStage extends StatelessWidget {
  const _PanoramicHeroStage({
    required this.modes,
    required this.activeMode,
    required this.activeIndex,
    required this.floatOffset,
    required this.pillar,
    required this.controller,
    required this.heroHeight,
    required this.emblemSize,
    required this.p,
    required this.dark,
    required this.onPageChanged,
    required this.onPrev,
    required this.onNext,
  });

  final List<_ArenaModeSpec> modes;
  final _ArenaModeSpec activeMode;
  final int activeIndex;
  final Animation<double> floatOffset;
  final ArenaPillar pillar;
  final PageController controller;
  final double heroHeight;
  final double emblemSize;
  final PitchColors p;
  final bool dark;
  final ValueChanged<int> onPageChanged;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 3D folded metallic gold swallowtail ribbon above the active hologram.
        _GoldRibbonBanner(label: activeMode.ribbon, dark: dark),
        const SizedBox(height: 4),
        SizedBox(
          height: heroHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Subtle radial spotlight behind the floating hologram (no border box).
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        p.accent.withValues(alpha: dark ? 0.16 : 0.08),
                        PitchColors.lime.withValues(alpha: dark ? 0.08 : 0.03),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: const SizedBox(width: 240, height: 240),
                ),
              ),
              Row(
                children: [
                  _HeroNavArrow(
                    key: const ValueKey('arena-hero-prev'),
                    icon: Icons.chevron_left_rounded,
                    tooltip: 'Önceki mod',
                    onTap: onPrev,
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: controller,
                      itemCount: modes.length,
                      onPageChanged: onPageChanged,
                      itemBuilder: (context, index) => _ModeHeroSlide(
                        spec: modes[index],
                        pillar: pillar,
                        emblemSize: emblemSize,
                        floatOffset: floatOffset,
                        isActive: index == activeIndex,
                        p: p,
                        dark: dark,
                      ),
                    ),
                  ),
                  _HeroNavArrow(
                    key: const ValueKey('arena-hero-next'),
                    icon: Icons.chevron_right_rounded,
                    tooltip: 'Sonraki mod',
                    onTap: onNext,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 3D folded metallic gold swallowtail ribbon painted via [CustomPainter].
class _GoldRibbonBanner extends StatelessWidget {
  const _GoldRibbonBanner({required this.label, required this.dark});

  final String label;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _GoldRibbonPainter(dark: dark),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Satoshi',
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
              color: Color(0xFF1A1204),
            ),
          ),
        ),
      ),
    );
  }
}

class _GoldRibbonPainter extends CustomPainter {
  const _GoldRibbonPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final tail = (h * 0.62).clamp(12.0, 18.0);
    final notch = tail * 0.42;

    // Subtle ground drop shadow.
    final bodyPath = Path()
      ..moveTo(tail * 0.45, 0)
      ..lineTo(w - tail * 0.45, 0)
      ..lineTo(w - tail * 0.45, h)
      ..lineTo(tail * 0.45, h)
      ..close();

    // Left swallowtail wing (darker folded gold).
    final leftTail = Path()
      ..moveTo(0, 3)
      ..lineTo(tail * 0.65, 3)
      ..lineTo(tail * 0.65, h + 1)
      ..lineTo(0, h + 1)
      ..lineTo(notch, h * 0.5 + 2)
      ..close();

    // Right swallowtail wing.
    final rightTail = Path()
      ..moveTo(w, 3)
      ..lineTo(w - tail * 0.65, 3)
      ..lineTo(w - tail * 0.65, h + 1)
      ..lineTo(w, h + 1)
      ..lineTo(w - notch, h * 0.5 + 2)
      ..close();

    final tailPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFD6A134), Color(0xFF9E6E16)],
      ).createShader(Rect.fromLTWH(0, 0, w, h + 2));

    canvas.drawShadow(
      bodyPath,
      Colors.black.withValues(alpha: dark ? 0.55 : 0.25),
      6,
      true,
    );
    canvas.drawPath(leftTail, tailPaint);
    canvas.drawPath(rightTail, tailPaint);

    // Small dark fold triangles under main ribbon corners.
    final foldPaint = Paint()..color = const Color(0xFF6B470A);
    canvas.drawPath(
      Path()
        ..moveTo(tail * 0.45, h)
        ..lineTo(tail * 0.65, h)
        ..lineTo(tail * 0.65, h + 2.5)
        ..close(),
      foldPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w - tail * 0.45, h)
        ..lineTo(w - tail * 0.65, h)
        ..lineTo(w - tail * 0.65, h + 2.5)
        ..close(),
      foldPaint,
    );

    // Main center metallic ribbon bar.
    final mainRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(tail * 0.45, 0, w - tail * 0.9, h),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      mainRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE28A), Color(0xFFF3C34D), Color(0xFFC9932B)],
        ).createShader(mainRect.outerRect),
    );

    // Crisp metallic top highlight line.
    canvas.drawLine(
      Offset(tail * 0.65, 1),
      Offset(w - tail * 0.65, 1),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant _GoldRibbonPainter oldDelegate) =>
      oldDelegate.dark != dark;
}

class _HeroNavArrow extends StatelessWidget {
  const _HeroNavArrow({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      style: IconButton.styleFrom(
        backgroundColor: dark
            ? Colors.black.withValues(alpha: 0.24)
            : p.glass.withValues(alpha: 0.55),
        shape: const CircleBorder(),
      ),
      icon: Icon(
        icon,
        size: 24,
        color: dark
            ? Colors.white.withValues(alpha: 0.72)
            : p.text.withValues(alpha: 0.78),
      ),
    );
  }
}

class _ModeHeroSlide extends StatelessWidget {
  const _ModeHeroSlide({
    required this.spec,
    required this.pillar,
    required this.emblemSize,
    required this.floatOffset,
    required this.isActive,
    required this.p,
    required this.dark,
  });

  final _ArenaModeSpec spec;
  final ArenaPillar pillar;
  final double emblemSize;
  final Animation<double> floatOffset;
  final bool isActive;
  final PitchColors p;
  final bool dark;

  Widget _fallbackEmblem() {
    final ringSize = (emblemSize * 0.80).clamp(64.0, 92.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Transform.rotate(
            angle: -0.14,
            child: Icon(
              Icons.checkroom_rounded,
              size: 28,
              color: p.accent.withValues(alpha: dark ? 0.52 : 0.40),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          width: ringSize,
          height: ringSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                PitchColors.lime.withValues(alpha: dark ? 0.24 : 0.14),
                p.accent.withValues(alpha: dark ? 0.16 : 0.08),
                p.surface.withValues(alpha: dark ? 0.9 : 0.95),
              ],
            ),
            border: Border.all(
              color: p.accent.withValues(alpha: 0.65),
              width: 1.6,
            ),
            boxShadow: [
              BoxShadow(
                color: PitchColors.lime.withValues(alpha: dark ? 0.24 : 0.10),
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
            size: ringSize * 0.46,
            color: dark ? PitchColors.lime : p.accent,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Transform.rotate(
            angle: 0.14,
            child: Icon(
              Icons.checkroom_rounded,
              size: 28,
              color: PitchColors.lime.withValues(alpha: dark ? 0.52 : 0.40),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final singleLineTitle = textScale <= 1.25;
    final title = switch (pillar) {
      ArenaPillar.bot => spec.botTitle,
      ArenaPillar.online || ArenaPillar.friends => spec.onlineTitle,
    };
    final subtitle = switch (pillar) {
      ArenaPillar.online => spec.onlineSub,
      ArenaPillar.bot => spec.botSub,
      ArenaPillar.friends => spec.friendSub,
    };
    final titleStyle = TextStyle(
      fontFamily: 'Satoshi',
      fontSize: 22,
      fontWeight: FontWeight.w900,
      letterSpacing: 0.6,
      height: 1.12,
      color: dark ? Colors.white : p.text,
      shadows: dark
          ? [
              Shadow(
                color: Colors.black.withValues(alpha: 0.72),
                blurRadius: 12,
                offset: const Offset(0, 2),
              ),
            ]
          : null,
    );
    final titleWidget = singleLineTitle
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: titleStyle,
            ),
          )
        : Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: titleStyle,
          );
    final styledTitle = dark
        ? ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF9E6), Color(0xFFE6B84C)],
            ).createShader(bounds),
            child: titleWidget,
          )
        : titleWidget;

    final spotColor = switch (spec.id) {
      'cinko' || 'letter_duel' => PitchColors.lime,
      'loto' || 'player_auction' => PitchColors.goldBright,
      'duel' => const Color(0xFFFFA53D),
      _ => p.accent,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: emblemSize + 8,
            child: Stack(
              alignment: Alignment.center,
              children: [
                IgnorePointer(
                  child: Container(
                    width: emblemSize * 1.18,
                    height: emblemSize * 1.18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          spotColor.withValues(alpha: dark ? 0.24 : 0.14),
                          spotColor.withValues(alpha: dark ? 0.08 : 0.04),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: floatOffset,
                  builder: (context, child) => Transform.translate(
                    key: ValueKey('arena-hero-float-${spec.id}'),
                    offset: Offset(0, isActive ? floatOffset.value : 0.0),
                    child: child,
                  ),
                  child: Image.asset(
                    arenaJeModeAsset(spec.id),
                    width: emblemSize,
                    height: emblemSize,
                    cacheWidth: 512,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => _fallbackEmblem(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          if (singleLineTitle)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: styledTitle,
            )
          else
            Flexible(child: styledTitle),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                height: 1.24,
                color: dark
                    ? Colors.white.withValues(alpha: 0.82)
                    : p.text.withValues(alpha: 0.76),
                shadows: dark
                    ? [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.70),
                          blurRadius: 8,
                          offset: const Offset(0, 1),
                        ),
                      ]
                    : null,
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: selected
                  ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFD4FF52), Color(0xFF8BE21B)],
                    )
                  : null,
              color: selected
                  ? null
                  : (dark
                        ? const Color(0xFF0D171E).withValues(alpha: 0.82)
                        : p.surface.withValues(alpha: 0.90)),
              border: Border.all(
                color: selected
                    ? const Color(0xFFE6FF8A)
                    : (dark
                          ? Colors.white.withValues(alpha: 0.08)
                          : p.border),
                width: selected ? 1.1 : 0.9,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: PitchColors.lime.withValues(
                          alpha: dark ? 0.34 : 0.20,
                        ),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Satoshi',
                fontSize: 12,
                fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
                color: selected
                    ? PitchColors.onAction
                    : (dark ? Colors.white.withValues(alpha: 0.72) : p.muted),
              ),
            ),
          ),
        ),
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
    final divider = Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: dark
          ? Colors.white.withValues(alpha: 0.12)
          : p.border.withValues(alpha: 0.85),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark
            ? const Color(0xFF0E1820).withValues(alpha: 0.82)
            : p.glass.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: dark ? Colors.white.withValues(alpha: 0.12) : p.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.28 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PillarSegment(
              label: '1v1 Online',
              selected: value == ArenaPillar.online,
              dark: dark,
              onTap: () => onChanged(ArenaPillar.online),
            ),
            divider,
            _PillarSegment(
              label: 'Botla Kapış',
              selected: value == ArenaPillar.bot,
              dark: dark,
              onTap: () => onChanged(ArenaPillar.bot),
            ),
            divider,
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
  });

  final String label;
  final bool selected;
  final bool dark;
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
              constraints: const BoxConstraints(minHeight: 34),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: selected
                    ? (dark
                          ? Colors.white.withValues(alpha: 0.11)
                          : PitchColors.lime.withValues(alpha: 0.22))
                    : Colors.transparent,
                border: selected
                    ? Border.all(
                        color: PitchColors.lime.withValues(
                          alpha: dark ? 0.55 : 0.65,
                        ),
                        width: 0.9,
                      )
                    : null,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (selected) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dark ? PitchColors.lime : p.limeInk,
                          boxShadow: [
                            BoxShadow(
                              color: PitchColors.lime.withValues(
                                alpha: dark ? 0.85 : 0.45,
                              ),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 12.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected
                            ? (dark ? Colors.white : p.text)
                            : (dark
                                  ? Colors.white.withValues(alpha: 0.64)
                                  : p.muted),
                      ),
                    ),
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

class _FriendRoomQuickRow extends StatelessWidget {
  const _FriendRoomQuickRow({
    required this.onOpenRoom,
    required this.onJoinRoom,
  });

  final VoidCallback onOpenRoom;
  final VoidCallback onJoinRoom;

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    Widget action(String label, IconData icon, VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: p.glass,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 15, color: p.accent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Satoshi',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.text,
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

    return Row(
      children: [
        action('Oda Aç', Icons.add_circle_outline_rounded, onOpenRoom),
        const SizedBox(width: 8),
        action('Kodu Gir', Icons.pin_outlined, onJoinRoom),
      ],
    );
  }
}
