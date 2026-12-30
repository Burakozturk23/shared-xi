import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/daily_streak.dart';
import '../models/economy_models.dart';
import '../models/mission_models.dart';
import '../models/season_pass.dart';
import '../services/auth_service.dart';
import '../services/daily_streak_service.dart';
import '../services/economy_service.dart';
import '../services/energy_service.dart';
import '../services/home_bootstrap_service.dart';
import '../services/match_crate_service.dart';
import '../services/meta_boost_service.dart';
import '../services/mission_service.dart';

typedef ResourceAccount = ({String? uid, bool linked});

/// Server values only. A failed request is never presented as a zero balance.
class HomeResourcesController extends ChangeNotifier {
  HomeResourcesController({
    required this.prepare,
    required this.accounts,
    required this.currentAccount,
    required this.readEnergy,
    required this.watchWallet,
    this.readStreak,
    this.readMissions,
    this.readBootstrap,
    this.refreshCooldown = defaultRefreshCooldown,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const Duration defaultRefreshCooldown = Duration(seconds: 60);

  factory HomeResourcesController.live() => HomeResourcesController(
    prepare: () async {
      await AuthService.ensureGuestSignedIn();
    },
    accounts: () => AuthService.userChanges.map(
      (_) => (uid: AuthService.uid, linked: AuthService.isGoogleAccount),
    ),
    currentAccount: () =>
        (uid: AuthService.uid, linked: AuthService.isGoogleAccount),
    readEnergy: () => EnergyService().status(),
    watchWallet: EconomyService.watchWallet,
    readStreak: DailyStreakService.fetch,
    readMissions: MissionService.fetch,
    readBootstrap: HomeBootstrapService.fetch,
  );

  final Future<void> Function() prepare;
  final Stream<ResourceAccount> Function() accounts;
  final ResourceAccount Function() currentAccount;
  final Future<Map<String, dynamic>> Function() readEnergy;
  final Stream<EconomyWallet> Function() watchWallet;

  /// Shared play streak of the six daily games; read for linked accounts.
  final Future<DailyStreak> Function()? readStreak;

  /// Today's missions; only linked accounts have them.
  final Future<MissionProfile> Function()? readMissions;

  /// Unified Arena bootstrap callable; replaces individual startup reads.
  final Future<HomeBootstrapPayload?> Function()? readBootstrap;

  final Duration refreshCooldown;
  final DateTime Function() _clock;

  bool get usesBootstrap => readBootstrap != null;

  StreamSubscription<ResourceAccount>? _auth;
  StreamSubscription<EconomyWallet>? _wallet;
  ResourceAccount? account;
  EconomyWallet? wallet;
  Map<String, dynamic>? energy;

  /// Null hides the badge: no streak, guest account or a failed read.
  DailyStreak? streak;

  /// Null hides the mission summary: guest account or a failed read.
  MissionProfile? missions;

  /// Season Pass summary hydrated by `getHomeBootstrap`.
  SeasonPass? seasonPass;

  bool walletFailed = false, energyFailed = false, loading = false;
  bool _disposed = false, _started = false;
  int _generation = 0, _request = 0;
  DateTime? _lastRefreshedAt;
  Timer? _refill;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    try {
      await prepare();
      if (_disposed) return;
      _bind(currentAccount());
      _auth = accounts().listen(
        _bind,
        onError: (Object _) {
          walletFailed = energyFailed = true;
          _emit();
        },
      );
    } catch (_) {
      if (_disposed) return;
      _started = false;
      walletFailed = energyFailed = true;
      _emit();
    }
  }

  void _bind(ResourceAccount next) {
    if (_disposed || account == next) return;
    account = next;
    final generation = ++_generation;
    _request++;
    _wallet?.cancel();
    _wallet = null;
    _refill?.cancel();
    _lastRefreshedAt = null;
    wallet = null;
    energy = null;
    streak = null;
    missions = null;
    seasonPass = null;
    walletFailed = energyFailed = false;
    loading = false;
    if (next.linked && next.uid != null) {
      try {
        _wallet = watchWallet().listen(
          (value) {
            if (_disposed || generation != _generation) return;
            wallet = value;
            walletFailed = false;
            _emit();
          },
          onError: (Object _) {
            if (_disposed || generation != _generation) return;
            walletFailed = true;
            _emit();
          },
        );
      } catch (_) {
        walletFailed = true;
      }
    }
    _emit();
    if (next.uid != null) {
      _lastRefreshedAt = _clock();
      if (readBootstrap != null) {
        unawaited(_refreshViaBootstrap());
      } else {
        if (next.linked) {
          unawaited(refreshStreak());
          unawaited(refreshMissions());
        }
        unawaited(refreshEnergy());
      }
    }
  }

  Future<void> refresh({bool force = false}) async {
    if (!_started) {
      await start();
      return;
    }
    final next = currentAccount();
    if (account != next) {
      _bind(next);
      return;
    }
    if (walletFailed) {
      account = null;
      _bind(next);
      return;
    }
    final now = _clock();
    if (!force &&
        !energyFailed &&
        _lastRefreshedAt != null &&
        now.difference(_lastRefreshedAt!) < refreshCooldown) {
      return;
    }
    _lastRefreshedAt = now;
    await _refreshAll();
  }

  Future<void> _refreshAll() async {
    if (readBootstrap != null) {
      await _refreshViaBootstrap();
      return;
    }
    unawaited(refreshStreak());
    unawaited(refreshMissions());
    await refreshEnergy();
  }

  void _scheduleEnergyRefill(Map<String, dynamic> result) {
    final next = result['nextRefillAt'], server = result['serverNow'];
    if (next is num && server is num) {
      // Refresh at the server's refill boundary; never mint energy locally.
      _refill = Timer(
        Duration(milliseconds: (next - server).clamp(1000, 3600000).toInt()),
        () => unawaited(refreshEnergy()),
      );
    }
  }

  Future<void> _refreshViaBootstrap() async {
    final read = readBootstrap;
    if (_disposed || read == null || account?.uid == null) return;
    final generation = _generation, request = ++_request;
    _refill?.cancel();
    loading = true;
    _emit();
    try {
      final payload = await read();
      if (_disposed || generation != _generation || request != _request) return;
      if (payload == null) {
        // Endpoint not available during rollout: fall back to individual reads.
        loading = false;
        _emit();
        if (account?.linked == true) {
          unawaited(refreshStreak());
          unawaited(refreshMissions());
        }
        await refreshEnergy();
        return;
      }
      final now = _clock();
      if (payload.energy != null) {
        energy = payload.energy;
        energyFailed = false;
        _scheduleEnergyRefill(payload.energy!);
      } else {
        energyFailed = true;
      }
      if (account?.linked == true) {
        streak = payload.dailyStreak;
        missions = payload.missions;
        if (payload.seasonPass != null) seasonPass = payload.seasonPass;
        if (payload.matchCrates != null) {
          MatchCrateService.instance.applySnapshot(
            payload.matchCrates!,
            at: now,
          );
        }
        if (payload.metaBoosts != null) {
          MetaBoostService.instance.applySnapshot(
            payload.metaBoosts!,
            at: now,
          );
        }
      }
    } catch (_) {
      if (_disposed || generation != _generation || request != _request) return;
      energyFailed = true;
    } finally {
      if (!_disposed && generation == _generation && request == _request) {
        loading = false;
        _emit();
      }
    }
  }

  Future<void> refreshStreak() async {
    final read = readStreak;
    if (_disposed || read == null || account?.linked != true) return;
    final generation = _generation;
    DailyStreak? value;
    try {
      value = await read();
    } catch (_) {
      value = null;
    }
    if (_disposed || generation != _generation) return;
    streak = value;
    _emit();
  }

  Future<void> refreshMissions() async {
    final read = readMissions;
    if (_disposed || read == null || account?.linked != true) return;
    final generation = _generation;
    MissionProfile? value;
    try {
      value = await read();
    } catch (_) {
      value = null;
    }
    if (_disposed || generation != _generation) return;
    missions = value;
    _emit();
  }

  Future<void> refreshEnergy() async {
    if (_disposed || account?.uid == null) return;
    final generation = _generation, request = ++_request;
    _refill?.cancel();
    loading = true;
    _emit();
    try {
      final result = await readEnergy();
      if (_disposed || generation != _generation || request != _request) return;
      energy = result;
      energyFailed = false;
      _scheduleEnergyRefill(result);
    } catch (_) {
      if (_disposed || generation != _generation || request != _request) return;
      energyFailed = true;
    } finally {
      if (!_disposed && generation == _generation && request == _request) {
        loading = false;
        _emit();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _auth?.cancel();
    _wallet?.cancel();
    _refill?.cancel();
    super.dispose();
  }
}
