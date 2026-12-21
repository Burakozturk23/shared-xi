import 'dart:async';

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
import '../models/meta_boost_models.dart';
import '../models/mission_models.dart';
import '../models/season_pass.dart';
import '../online/online_mode_catalog.dart';
import '../online/online_mode_route.dart';
import '../services/daily_reminders.dart';
import '../services/experience/season_gateway.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../services/rewarded_ads_gateway.dart';
import '../services/rewarded_ads_player.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/arena_je_assets.dart';
import '../widgets/free_rewards_hub_dialog.dart';
import '../widgets/hub_ui.dart';
import '../widgets/match_crate_shelf.dart';
import '../widgets/match_crate_sheet.dart';
import '../widgets/stadium_backdrop.dart';
import 'app_home_page.dart';
import 'bot_game_detail_page.dart';
import 'daily_hub_page.dart';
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

/// Main Matchday Arena Lobby ("Ortak Saha: Maç Günü Edition") —
/// Hibrit J/E (VIP Stadyum Loca & Panoramik Köprü) layout.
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
    this.seasonGateway,
    this.adsGateway,
    this.adsPlayer,
    this.enableHeroFloat,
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
  final SeasonGateway? seasonGateway;
  final RewardedAdsGateway? adsGateway;
  final RewardedAdsPlayer? adsPlayer;
  final bool? enableHeroFloat;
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

  Future<void> _refreshLobbyTelemetry() async {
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
      clock: widget.now,
      onSnapshotChanged: (next) {
        if (mounted) setState(() => _crateSnapshot = next);
      },
      onRewardsClaimed: () {
        if (widget.loadResources) unawaited(widget.resources.refresh());
        unawaited(_refreshLobbyTelemetry());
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
    if (!_assetsPrecached) {
      _assetsPrecached = true;
      unawaited(
        precacheImage(
          ResizeImage(
            const AssetImage(kArenaJeSkyboxBgAsset),
            width: 900,
          ),
          context,
          onError: (_, _) {},
        ),
      );
      unawaited(
        precacheImage(
          ResizeImage(
            AssetImage(arenaJeModeAsset(_arenaModes[_modeIndex].id)),
            width: 512,
          ),
          context,
          onError: (_, _) {},
        ),
      );
    }
    _syncFloatAnimation(context);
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
    final target = index.clamp(0, _arenaModes.length - 1);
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
    final next = (_modeIndex + delta + _arenaModes.length) % _arenaModes.length;
    _selectMode(next);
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

  void _openFreeRewards() {
    if (widget.onOpenFreeRewards != null) {
      widget.onOpenFreeRewards!();
      return;
    }
    unawaited(
      showFreeRewardsHubDialog(
        context,
        onChanged: () => unawaited(widget.resources.refresh()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeMode = _arenaModes[_modeIndex];
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;

    return RefreshIndicator(
      onRefresh: () async {
        if (widget.loadResources) await widget.resources.refresh();
        await _refreshLobbyTelemetry();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compactHeight =
              constraints.maxHeight.isFinite && constraints.maxHeight < 560;
          final heroHeight = (compactHeight ? 176.0 : 206.0) +
              (textScale - 1.0).clamp(0.0, 1.5) * 96.0;
          final emblemSize = compactHeight ? 94.0 : 128.0;

          return ListView(
            key: const PageStorageKey('arena'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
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
              SizedBox(height: compactHeight ? 6 : 8),

              // 2. Frameless Panoramic Hero Stage floating over VIP skybox glass.
              _PanoramicHeroStage(
                activeMode: activeMode,
                activeIndex: _modeIndex,
                floatOffset: _floatOffset,
                pillar: _pillar,
                controller: _pageController,
                heroHeight: heroHeight,
                emblemSize: emblemSize,
                p: p,
                dark: dark,
                onPageChanged: (index) {
                  if (mounted && _modeIndex != index) {
                    setState(() => _modeIndex = index);
                  }
                },
                onPrev: () => _stepMode(-1),
                onNext: () => _stepMode(1),
              ),
              SizedBox(height: compactHeight ? 6 : 8),

              // 3. Flat Single-Column Control Stack.
              SingleChildScrollView(
                key: const ValueKey('arena-mode-rail'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < _arenaModes.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      _ModeChip(
                        label: _arenaModes[i].chip,
                        selected: i == _modeIndex,
                        onTap: () => _selectMode(i),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _PillarSwitcher(
                key: const ValueKey('arena-pillar-switcher'),
                value: _pillar,
                onChanged: (next) => setState(() => _pillar = next),
              ),
              if (_pillar == ArenaPillar.friends) ...[
                const SizedBox(height: 8),
                _FriendRoomQuickRow(
                  onOpenRoom: () => unawaited(_open(GameCatalog.onlineFriends)),
                  onJoinRoom: () => unawaited(_open(GameCatalog.onlineFriends)),
                ),
              ],
              const SizedBox(height: 8),
              MatchdayActionButton(
                key: const ValueKey('arena-play-cta'),
                label: 'SAHAYA ÇIK',
                trailingIcon: Icons.sports_rounded,
                onPressed: _launchSelectedMode,
              ),
              SizedBox(height: compactHeight ? 8 : 10),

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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: p.glass.withValues(alpha: dark ? 0.72 : 0.88),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: p.border.withValues(alpha: dark ? 0.85 : 0.9),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wrapLayout = constraints.maxWidth < 280 || textScale > 1.35;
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
        // Warm gold floating ribbon above the active hologram.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              colors: [p.gold, PitchColors.goldBright, p.gold],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.30 : 0.14),
                blurRadius: 10,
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
        const SizedBox(height: 6),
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
                        p.accent.withValues(alpha: dark ? 0.18 : 0.08),
                        PitchColors.lime.withValues(alpha: dark ? 0.08 : 0.03),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: const SizedBox(width: 220, height: 220),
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
                      itemCount: _arenaModes.length,
                      onPageChanged: onPageChanged,
                      itemBuilder: (context, index) => _ModeHeroSlide(
                        spec: _arenaModes[index],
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
        backgroundColor: p.glass.withValues(alpha: dark ? 0.52 : 0.72),
        side: BorderSide(color: p.border.withValues(alpha: 0.7)),
        shape: const CircleBorder(),
      ),
      icon: Icon(icon, size: 22, color: p.text.withValues(alpha: 0.88)),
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
    final title = switch (pillar) {
      ArenaPillar.bot => spec.botTitle,
      ArenaPillar.online || ArenaPillar.friends => spec.onlineTitle,
    };
    final subtitle = switch (pillar) {
      ArenaPillar.online => spec.onlineSub,
      ArenaPillar.bot => spec.botSub,
      ArenaPillar.friends => spec.friendSub,
    };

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
          const SizedBox(height: 6),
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
                letterSpacing: 0.5,
                height: 1.12,
                color: p.text,
                shadows: dark
                    ? [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.65),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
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
                fontSize: 12.5,
                height: 1.28,
                color: dark
                    ? p.text.withValues(alpha: 0.80)
                    : p.text.withValues(alpha: 0.74),
                shadows: dark
                    ? [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.55),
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
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
