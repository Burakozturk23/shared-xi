import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/controllers/home_resources_controller.dart';
import 'package:shared_xi/models/daily_streak.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/match_crate_models.dart';
import 'package:shared_xi/models/meta_boost_models.dart';
import 'package:shared_xi/models/season_pass.dart';
import 'package:shared_xi/services/home_bootstrap_service.dart';
import 'package:shared_xi/services/match_crate_service.dart';
import 'package:shared_xi/services/meta_boost_service.dart';

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test(
    'account changes clear balances and reject old energy responses',
    () async {
      final accounts = StreamController<ResourceAccount>();
      final wallets = StreamController<EconomyWallet>();
      ResourceAccount account = (uid: 'alice', linked: true);
      final pending = <Completer<Map<String, dynamic>>>[];
      var cancelled = false;
      wallets.onCancel = () => cancelled = true;
      final c = HomeResourcesController(
        prepare: () async {},
        accounts: () => accounts.stream,
        currentAccount: () => account,
        watchWallet: () => wallets.stream,
        readEnergy: () {
          final request = Completer<Map<String, dynamic>>();
          pending.add(request);
          return request.future;
        },
      );
      await c.start();
      wallets.add(
        const EconomyWallet(coins: 125, lifetimeEarned: 125, lifetimeSpent: 0),
      );
      await flush();
      expect(c.wallet!.coins, 125);
      account = (uid: 'guest', linked: false);
      accounts.add(account);
      await flush();
      expect(cancelled, true);
      expect(c.wallet, null);
      expect(c.energy, null);
      pending[0].complete({'available': 1, 'capacity': 6});
      await flush();
      expect(c.energy, null);
      pending[1].complete({'available': 5, 'capacity': 6});
      await flush();
      expect(c.energy!['available'], 5);
      c.dispose();
      await accounts.close();
      await wallets.close();
    },
  );
  test(
    'errors preserve last data but flag it as stale; retry restores the numbers',
    () async {
      final wallets = StreamController<EconomyWallet>();
      var fail = false;
      final c = HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'alice', linked: true),
        watchWallet: () => wallets.stream,
        readEnergy: () async {
          if (fail) throw StateError('offline');
          return {'available': 4, 'capacity': 6};
        },
      );
      await c.start();
      await flush();
      expect(c.energy!['available'], 4);
      fail = true;
      await c.refreshEnergy();
      expect(c.energyFailed, true);
      expect(c.energy!['available'], 4);
      fail = false;
      await c.refreshEnergy();
      expect(c.energyFailed, false);
      c.dispose();
      await wallets.close();
    },
  );
  test(
    'late completion after disposal does not notify or start a refill timer',
    () async {
      final pending = Completer<Map<String, dynamic>>();
      final c = HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'guest', linked: false),
        watchWallet: () => const Stream.empty(),
        readEnergy: () => pending.future,
      );
      await c.start();
      c.dispose();
      pending.complete({
        'available': 4,
        'capacity': 6,
        'nextRefillAt': 1000,
        'serverNow': 0,
      });
      await flush();
      expect(c.energy, null);
    },
  );
  test(
    'same-UID guest to Google upgrade binds wallet, streak and missions via stream and refresh',
    () async {
      final accounts = StreamController<ResourceAccount>();
      final wallets = StreamController<EconomyWallet>();
      ResourceAccount account = (uid: 'same-uid', linked: false);
      var streakCalls = 0;
      var missionCalls = 0;

      final c = HomeResourcesController(
        prepare: () async {},
        accounts: () => accounts.stream,
        currentAccount: () => account,
        watchWallet: () => wallets.stream,
        readEnergy: () async => {'available': 5, 'capacity': 6},
        readStreak: () async {
          streakCalls++;
          throw StateError('not needed');
        },
        readMissions: () async {
          missionCalls++;
          throw StateError('not needed');
        },
      );
      await c.start();
      await flush();
      expect(streakCalls, 0);
      expect(missionCalls, 0);

      // Upgrade via userChanges stream on the same UID.
      account = (uid: 'same-uid', linked: true);
      accounts.add(account);
      await flush();
      wallets.add(
        const EconomyWallet(coins: 250, lifetimeEarned: 250, lifetimeSpent: 0),
      );
      await flush();
      expect(c.wallet?.coins, 250);
      expect(streakCalls, 1);
      expect(missionCalls, 1);

      // Reset to guest and verify refresh() also catches same-UID upgrade.
      account = (uid: 'same-uid', linked: false);
      accounts.add(account);
      await flush();
      expect(c.wallet, isNull);

      account = (uid: 'same-uid', linked: true);
      await c.refresh();
      await flush();
      expect(streakCalls, 2);
      expect(missionCalls, 2);

      c.dispose();
      await accounts.close();
      await wallets.close();
    },
  );

  test('refresh enforces 60s cooldown unless force is true', () async {
    var now = DateTime.utc(2026, 12, 29, 12, 0);
    var energyCalls = 0;
    final c = HomeResourcesController(
      prepare: () async {},
      accounts: () => const Stream.empty(),
      currentAccount: () => (uid: 'alice', linked: true),
      watchWallet: () => const Stream.empty(),
      readEnergy: () async {
        energyCalls++;
        return {'available': 5, 'capacity': 6};
      },
      clock: () => now,
    );
    await c.start();
    await flush();
    expect(energyCalls, 1);

    // Within 60s cooldown: skipped.
    now = now.add(const Duration(seconds: 30));
    await c.refresh();
    expect(energyCalls, 1);

    // Explicit force bypasses cooldown.
    await c.refresh(force: true);
    expect(energyCalls, 2);

    // Past 60s cooldown: runs again.
    now = now.add(const Duration(seconds: 61));
    await c.refresh();
    expect(energyCalls, 3);
    c.dispose();
  });

  test(
    'readBootstrap hydrates energy, streak, crates, boosts and seasonPass in one call',
    () async {
      MatchCrateService.instance.clear();
      MetaBoostService.instance.clear();
      var bootstrapCalls = 0;
      var legacyEnergyCalls = 0;
      final now = DateTime.utc(2026, 12, 29, 12, 0);
      final crates = MatchCratesSnapshot.empty(now: now);
      final boosts = MetaBoostsSnapshot.fromMap(
        {'serverNow': now.millisecondsSinceEpoch},
        fetchedAt: now,
      );
      final season = SeasonPass.fromMap({
        'id': '2026-12',
        'endsOn': '2026-12-31',
        'sp': 250,
        'todaySp': 50,
        'level': 2,
        'daysLeft': 2,
        'maxLevel': 20,
        'stepSp': 100,
        'dailyCap': 150,
        'pro': false,
        'tiers': const [],
      });

      final c = HomeResourcesController(
        prepare: () async {},
        accounts: () => const Stream.empty(),
        currentAccount: () => (uid: 'alice', linked: true),
        watchWallet: () => const Stream.empty(),
        readEnergy: () async {
          legacyEnergyCalls++;
          return {'available': 1, 'capacity': 6};
        },
        readBootstrap: () async {
          bootstrapCalls++;
          return HomeBootstrapPayload(
            linked: true,
            energy: {'ok': true, 'available': 6, 'capacity': 6},
            dailyStreak: const DailyStreak(streak: 4, playedToday: true),
            matchCrates: crates,
            metaBoosts: boosts,
            seasonPass: season,
          );
        },
        clock: () => now,
      );
      await c.start();
      await flush();

      expect(bootstrapCalls, 1);
      expect(legacyEnergyCalls, 0);
      expect(c.energy?['available'], 6);
      expect(c.streak?.streak, 4);
      expect(c.seasonPass?.level, 2);
      expect(MatchCrateService.instance.isFresh(const Duration(seconds: 60), now: now), isTrue);
      expect(MetaBoostService.instance.isFresh(const Duration(seconds: 60), now: now), isTrue);

      c.dispose();
      MatchCrateService.instance.clear();
      MetaBoostService.instance.clear();
    },
  );
}
