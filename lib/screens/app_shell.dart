import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_copy.dart';
import '../app/app_feedback.dart';
import '../app/game_catalog.dart';
import '../app/game_launcher.dart';
import '../app/route_appearance.dart';
import '../controllers/home_resources_controller.dart';
import '../services/auth_service.dart';
import '../services/cloud_bootstrap.dart';
import '../services/profile_service.dart';
import '../services/rtdb_client.dart';
import '../theme/ortak_saha_theme.dart';
import '../widgets/brand_mark.dart';
import '../widgets/daily_rewards_sheet.dart';
import '../widgets/free_rewards_hub_dialog.dart';
import '../widgets/hub_ui.dart';
import '../widgets/matchday_bottom_nav.dart';
import '../widgets/matchday_top_hud.dart';
import '../widgets/stadium_backdrop.dart';
import '../widgets/whats_new_carousel_dialog.dart';
import 'app_settings_page.dart';
import 'arena_lobby_page.dart';
import 'daily_hub_page.dart';
import 'games_catalog_page.dart';
import 'profile_hub_page.dart';
import 'progression_center_page.dart';
import 'store_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.observeAuth = true,
    this.initialIndex = arenaTabIndex,
    this.backgroundOfflineDelay = const Duration(seconds: 30),
  });

  static const int storeTabIndex = 0;
  static const int modesTabIndex = 1;
  static const int arenaTabIndex = 2;
  static const int dailyTabIndex = 3;
  static const int profileTabIndex = 4;

  final bool observeAuth;
  final int initialIndex;
  final Duration backgroundOfflineDelay;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late int _index = widget.initialIndex;
  late final Set<int> _visited = <int>{widget.initialIndex};
  StreamSubscription<dynamic>? _auth;
  StreamSubscription<UserProfile?>? _profileSub;
  UserProfile? _profile;
  Timer? _offlineTimer;

  List<String> get _labels => [
    appCopy(context, 'Mağaza', 'Store'),
    appCopy(context, 'Modlar', 'Modes'),
    'ARENA',
    appCopy(context, 'Günlük', 'Daily'),
    appCopy(context, 'Profil', 'Profile'),
  ];

  List<String> get _subtitles => [
    appCopy(context, 'MAĞAZA', 'STORE'),
    appCopy(context, 'MODLAR', 'MODES'),
    'ARENA',
    appCopy(context, 'GÜNLÜK', 'DAILY'),
    appCopy(context, 'PROFİL', 'PROFILE'),
  ];

  /// One coin/energy/streak/missions source shared across shell tabs.
  late final HomeResourcesController _resources =
      HomeResourcesController.live();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.observeAuth) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await CloudBootstrap.ensureInitialized();
          if (!mounted) return;
          _bindProfile();
          _auth = AuthService.userChanges.listen((_) {
            if (!mounted) return;
            _bindProfile();
            setState(() {});
          });
          setState(() {});
          unawaited(_startupModals());
        } catch (_) {
          /* Offline home/catalog remain usable; entry gates own errors. */
        }
      });
    }
  }

  void _bindProfile() {
    _profileSub?.cancel();
    _profileSub = null;
    if (!widget.observeAuth || !AuthService.hasPersistentAccount) {
      _profile = null;
      return;
    }
    _profileSub = ProfileService.watchMyProfile().listen(
      (profile) {
        if (mounted) setState(() => _profile = profile);
      },
      onError: (_) {},
    );
  }

  /// Feature intro carousel on first launch of a new version, falling back to
  /// daily check-in/missions when skipped or already seen.
  Future<void> _startupModals() async {
    if (!mounted || !widget.observeAuth) return;
    final openedRewards = await WhatsNewCarouselDialog.maybeShow(
      context,
      onOpenFreeRewards: () {
        if (!mounted) return;
        unawaited(
          showFreeRewardsHubDialog(
            context,
            onChanged: () => unawaited(_resources.refresh(force: true)),
          ),
        );
      },
    );
    if (openedRewards || !mounted) return;
    await _dailyRewards();
  }

  /// Daily rewards sheet: once a day, on start and on return to the app.
  Future<void> _dailyRewards() async {
    if (!mounted || !widget.observeAuth) return;
    final claimed = await DailyRewardsSheet.maybeShow(context);
    if (mounted && claimed) unawaited(_resources.refresh(force: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _offlineTimer?.cancel();
      _offlineTimer = Timer(widget.backgroundOfflineDelay, () {
        if (!mounted || RtdbLifecycleGuard.hasActiveOnlineMatch) return;
        unawaited(RtdbLifecycleGuard.goOffline());
      });
    } else if (state == AppLifecycleState.resumed) {
      _offlineTimer?.cancel();
      _offlineTimer = null;
      unawaited(RtdbLifecycleGuard.goOnline());
      unawaited(_dailyRewards());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _offlineTimer?.cancel();
    _offlineTimer = null;
    _auth?.cancel();
    _profileSub?.cancel();
    _resources.dispose();
    super.dispose();
  }

  void _select(int index) {
    AppFeedback.selection();
    setState(() {
      _index = index;
      _visited.add(index);
    });
    // Arena refreshes itself when it becomes active; tab switches respect cooldown.
    if (index != AppShell.arenaTabIndex && widget.observeAuth) {
      unawaited(_resources.refresh());
    }
  }

  Future<void> _openGame(GameEntry game) async {
    await GameLauncher.open(context, game);
    if (mounted && widget.observeAuth) await _resources.refresh(force: true);
  }

  Future<void> _openPage(Widget page) async {
    await Navigator.of(context).push(LinkballRoute(builder: (_) => page));
    if (mounted && widget.observeAuth) await _resources.refresh(force: true);
  }

  Widget _buildTab(int index) {
    switch (index) {
      case AppShell.storeTabIndex:
        return StorePage(
          key: ValueKey(
            'store-${AuthService.uid}:${AuthService.hasPersistentAccount}',
          ),
          embedded: true,
          active: _index == AppShell.storeTabIndex,
          onWalletChanged: () => unawaited(_resources.refresh(force: true)),
        );
      case AppShell.modesTabIndex:
        return GamesCatalogPage(resources: _resources);
      case AppShell.arenaTabIndex:
        return ArenaLobbyPage(
          active: _index == AppShell.arenaTabIndex,
          loadResources: widget.observeAuth,
          resources: _resources,
          avatarId: _profile?.avatarId ?? 'starter_ball',
          onOpenDailyTab: () => _select(AppShell.dailyTabIndex),
          onOpenModesTab: () => _select(AppShell.modesTabIndex),
        );
      case AppShell.dailyTabIndex:
        return DailyHubPage(
          resources: _resources,
          onOpen: _openGame,
          onOpenPage: _openPage,
          onRefresh: widget.observeAuth
              ? () => _resources.refresh(force: true)
              : null,
        );
      case AppShell.profileTabIndex:
      default:
        return ProfileHubPage(
          key: ValueKey(
            '${AuthService.uid}:${AuthService.hasPersistentAccount}',
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);

    return PopScope(
      canPop: _index == AppShell.arenaTabIndex,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index != AppShell.arenaTabIndex) {
          _select(AppShell.arenaTabIndex);
        }
      },
      child: StadiumBackdrop(
        imageOpacity: 0.44,
        showPitchLines: _index == AppShell.arenaTabIndex,
        tunnelVignette: _index == AppShell.arenaTabIndex,
        variant: _index == AppShell.arenaTabIndex
            ? StadiumBackdropVariant.arena
            : StadiumBackdropVariant.hub,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            titleSpacing: 14,
            toolbarHeight: math.max(
              72,
              scaler.scale(20) * 1.35 + scaler.scale(14) * 1.35 + 32,
            ),
            title: MatchdayTopHud(
              profile: _profile,
              tabSubtitle: _subtitles[_index],
              onProfileTap: () => _select(AppShell.profileTabIndex),
              economy: HubEconomyPills.live(
                context,
                _resources,
                stacked: false,
                onStore: () => _select(AppShell.storeTabIndex),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _index == AppShell.arenaTabIndex
                    ? ListenableBuilder(
                        listenable: _resources,
                        builder: (context, _) => MatchdayGiftAction(
                          hasBadge:
                              (_resources.missions?.readyDailyCoins ?? 0) > 0,
                          onPressed: () =>
                              _openPage(const ProgressionCenterPage()),
                        ),
                      )
                    : IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: p.glass,
                          side: BorderSide(color: p.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        tooltip: appCopy(context, 'Ayarlar', 'Settings'),
                        icon: Icon(Icons.settings_outlined, color: p.muted),
                        onPressed: () => _openPage(const AppSettingsPage()),
                      ),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: IndexedStack(
              index: _index,
              children: [
                for (var i = 0; i < 5; i++)
                  _visited.contains(i)
                      ? _buildTab(i)
                      : const SizedBox.shrink(),
              ],
            ),
          ),
          bottomNavigationBar: ListenableBuilder(
            listenable: _resources,
            builder: (context, _) {
              final s = _resources.streak;
              final dailyBadgeCount = s == null
                  ? 1
                  : (s.total - s.played.length).clamp(0, s.total);
              return MatchdayBottomNav(
                selectedIndex: _index,
                onSelected: _select,
                labels: _labels,
                dailyBadgeCount: dailyBadgeCount,
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Logo tile, wordmark and the active tab's caps subtitle.
class ShellTitle extends StatelessWidget {
  const ShellTitle({super.key, required this.subtitle, required this.economy});
  final String subtitle;

  /// Compact coin and energy capsules beside the brand title.
  final Widget economy;
  @override
  Widget build(BuildContext context) {
    final p = PitchColors.of(context);
    return Row(
      children: [
        const BrandMark(size: 36),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'LINKBALL',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Satoshi',
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  height: 1.25,
                  letterSpacing: .4,
                  color: p.text,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hubCaps(context, color: p.accent),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 170),
          child: FittedBox(fit: BoxFit.scaleDown, child: economy),
        ),
      ],
    );
  }
}
