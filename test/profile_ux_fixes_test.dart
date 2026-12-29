import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/app/app_preferences.dart';
import 'package:shared_xi/models/achievement_models.dart';
import 'package:shared_xi/models/economy_models.dart';
import 'package:shared_xi/models/mission_models.dart';
import 'package:shared_xi/models/premium_models.dart';
import 'package:shared_xi/models/progression_models.dart';
import 'package:shared_xi/models/season_pass.dart';
import 'package:shared_xi/screens/achievements_page.dart';
import 'package:shared_xi/screens/app_settings_page.dart';
import 'package:shared_xi/screens/player_profile_page.dart';
import 'package:shared_xi/screens/privacy_account_page.dart';
import 'package:shared_xi/screens/progression_center_page.dart';
import 'package:shared_xi/services/account_deletion_service.dart';
import 'package:shared_xi/services/experience/account_gateway.dart';
import 'package:shared_xi/services/experience/badges_gateway.dart';
import 'package:shared_xi/services/experience/progress_gateway.dart';
import 'package:shared_xi/services/profile_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/achievement_profile_preview_card.dart';

Widget _wrap(Widget child, {Size size = const Size(400, 960)}) => MaterialApp(
  theme: OrtakSahaTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: true),
    child: child,
  ),
);

class _SingleUnlockedBadgesFake extends BadgesGateway {
  _SingleUnlockedBadgesFake({this.claimCompleter});

  final Completer<EconomyClaimResult>? claimCompleter;
  int claimCalls = 0;

  @override
  bool get connected => true;

  @override
  Future<BadgeSnapshot> load() async => BadgeSnapshot(
    const {
      'first_whistle': AchievementProgress(
        id: 'first_whistle',
        value: 1,
        rawValue: 1,
        target: 1,
        unlocked: true,
      ),
      'first_victory': AchievementProgress(
        id: 'first_victory',
        value: 1,
        rawValue: 1,
        target: 1,
        unlocked: true,
      ),
    },
    const {},
    const {'first_whistle': 25, 'first_victory': 25},
  );

  @override
  Future<EconomyClaimResult> claim(String id) async {
    claimCalls++;
    if (claimCompleter != null) return claimCompleter!.future;
    return const EconomyClaimResult(
      granted: true,
      alreadyClaimed: false,
      amount: 25,
      coins: 125,
    );
  }
}

class _MutableProgressFake extends ProgressGateway {
  _MutableProgressFake({this.seasonPassValue});

  final SeasonPass? seasonPassValue;
  int progressionCalls = 0;
  bool claimed = false;

  ProgressionProfile _buildProgression() => ProgressionProfile.fromMap({
    'lifetimeXp': claimed ? 540 : 490,
    'level': claimed
        ? {'level': 5, 'currentXp': 40, 'nextLevelXp': 250}
        : {'level': 4, 'currentXp': 190, 'nextLevelXp': 200},
    'season': {
      'id': 'season',
      'title': 'Yıllık XP Sezonu',
      'level': 3,
      'xp': 240,
      'currentXp': 40,
      'nextLevelXp': 100,
      'endsOn': '2026-12-31',
    },
    'dailyReward': {
      'enabled': true,
      'canClaim': false,
      'dateKey': '2026-12-29',
      'currentStreak': 2,
      'bestStreak': 5,
      'nextDayIndex': 3,
      'scheduleCoins': [10, 15, 20, 25, 30, 35, 50],
      'rewardCoins': 20,
      'xpReward': 10,
      'multiplier': 1,
    },
  });

  MissionProfile _buildMissions() => MissionProfile.fromMap({
    'dateKey': '2026-12-29',
    'dailyClaimLimit': 3,
    'daily': [
      {
        'id': 'play_1',
        'kind': 'daily',
        'title': 'Bir maç oyna',
        'description': 'Bugün bir maç tamamla.',
        'progress': 1,
        'target': 1,
        'claimable': !claimed,
        'claimed': claimed,
        'rewardCoins': 20,
        'rewardXp': 50,
      },
    ],
    'general': [],
  });

  @override
  bool get connected => true;

  @override
  Future<ProgressionProfile> progression() async {
    progressionCalls++;
    return _buildProgression();
  }

  @override
  Future<MissionProfile> missions() async => _buildMissions();

  @override
  Future<SeasonPass?> seasonPass() async => seasonPassValue;

  @override
  Future<MissionClaimResult> claimMission(
    String id, {
    String periodKey = '',
  }) async {
    claimed = true;
    return MissionClaimResult(
      granted: true,
      alreadyClaimed: false,
      amount: 20,
      walletCoins: 120,
      missionId: id,
      periodKey: periodKey,
      profile: _buildMissions(),
    );
  }
}

class _StaleAuthUser implements User {
  @override
  String get uid => 'u1';

  @override
  String get displayName => 'EskiAuthAdi';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NicknameAccountFake extends AccountGateway {
  @override
  User get user => _StaleAuthUser();

  @override
  bool get connected => true;

  @override
  Future<String?> loadProfileNickname() async => 'GuncelTakmaAd';
}

SeasonPass _monthlyPass() => SeasonPass(
  id: '2026-12',
  endsOn: '2026-12-31',
  sp: 540,
  todaySp: 40,
  level: 5,
  daysLeft: 3,
  pro: false,
  tiers: const [],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'AchievementProfilePreviewCard clears YENİ badge after AchievementsPage marks unlocked seen',
    (tester) async {
      final stream = Stream<Map<String, AchievementProgress>>.value(const {
        'first_whistle': AchievementProgress(
          id: 'first_whistle',
          value: 1,
          rawValue: 1,
          target: 1,
          unlocked: true,
        ),
        'first_victory': AchievementProgress(
          id: 'first_victory',
          value: 1,
          rawValue: 1,
          target: 1,
          unlocked: true,
        ),
      });

      final fake = _SingleUnlockedBadgesFake();
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: AchievementProfilePreviewCard(
              progressStream: stream,
              syncOnInit: false,
              achievementsPageBuilder: (_) => AchievementsPage(gateway: fake),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YENİ 2'), findsOneWidget);

      await tester.tap(find.text('Rozetler'));
      await tester.pumpAndSettle();
      expect(find.byType(AchievementsPage), findsOneWidget);

      // Return to preview card: markAllSeen ran during _load.
      Navigator.of(tester.element(find.byType(AchievementsPage))).pop();
      await tester.pumpAndSettle();

      expect(find.textContaining('YENİ'), findsNothing);
    },
  );

  testWidgets(
    'AchievementProfilePreviewCard renders safely when disconnected without StateError',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Scaffold(
            body: AchievementProfilePreviewCard(syncOnInit: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rozetler'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AchievementsPage blocks single claim during claim-all and shows friendly message when total is 0',
    (tester) async {
      final completer = Completer<EconomyClaimResult>();
      final fake = _SingleUnlockedBadgesFake(claimCompleter: completer);

      await tester.pumpWidget(_wrap(AchievementsPage(gateway: fake)));
      await tester.pumpAndSettle();

      // Trigger claim-all while completer is pending.
      await tester.tap(find.textContaining('2 ödülü al'));
      await tester.pump();
      expect(fake.claimCalls, 1);

      // Attempting a single claim button while _claimingAll is active must not fire.
      final claimButtons = find.widgetWithText(FilledButton, 'Ödülü al');
      if (claimButtons.evaluate().isNotEmpty) {
        await tester.tap(claimButtons.first, warnIfMissed: false);
        await tester.pump();
      }
      expect(fake.claimCalls, 1);

      // Complete both claims with alreadyClaimed so total == 0 && !failed.
      completer.complete(
        const EconomyClaimResult(
          granted: false,
          alreadyClaimed: true,
          amount: 0,
          coins: 100,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tüm hazır ödüller zaten alınmış.'), findsOneWidget);
      expect(find.text('+0 Link Coin'), findsNothing);
    },
  );

  testWidgets(
    'ProgressionCenterPage refreshes progression after mission claim and displays monthly SP pass',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fake = _MutableProgressFake(seasonPassValue: _monthlyPass());
      await tester.pumpWidget(_wrap(ProgressionCenterPage(gateway: fake)));
      await tester.pumpAndSettle();

      expect(find.text('Seviye 4'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('progression-season-monthly-sp')),
        findsOneWidget,
      );
      expect(find.text('Kademe 5 / 20 · 540 SP'), findsOneWidget);
      expect(find.text('3 GÜN KALDI'), findsOneWidget);
      expect(fake.progressionCalls, 1);

      final claimBtn = find.widgetWithText(FilledButton, 'Ödülü al');
      await tester.ensureVisible(claimBtn);
      await tester.tap(claimBtn);
      await tester.pumpAndSettle();

      expect(fake.progressionCalls, 2);
      await tester.scrollUntilVisible(
        find.text('Seviye 5'),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Seviye 5'), findsOneWidget);
    },
  );

  testWidgets(
    'ProgressionCenterPage fallback season card uses XP units without SP confusion',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fake = _MutableProgressFake(seasonPassValue: null);
      await tester.pumpWidget(_wrap(ProgressionCenterPage(gateway: fake)));
      await tester.pumpAndSettle();

      final fallback = find.byKey(
        const ValueKey('progression-season-xp-fallback'),
      );
      expect(fallback, findsOneWidget);
      expect(
        find.descendant(of: fallback, matching: find.textContaining('XP')),
        findsWidgets,
      );
      expect(
        find.descendant(of: fallback, matching: find.textContaining('SP')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'NotificationPreferencesPage marks social and rewards switches as disabled Yakında',
    (tester) async {
      final prefs = await AppPreferences.load();
      await tester.pumpWidget(
        PreferencesScope(
          preferences: prefs,
          child: _wrap(const NotificationPreferencesPage()),
        ),
      );
      await tester.pumpAndSettle();

      final social = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('notify-switch-social')),
      );
      final rewards = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('notify-switch-rewards')),
      );
      expect(social.onChanged, isNull);
      expect(rewards.onChanged, isNull);
      expect(social.value, isFalse);
      expect(rewards.value, isFalse);
      expect(find.text('Yakında'), findsNWidgets(2));
    },
  );

  testWidgets(
    'PlayerProfileBody uses corrected Turkish labels, single match history entry, and hides Dolabım for guests',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const guest = UserProfile(
        uid: 'guest-1',
        displayName: 'Oyuncu_guest',
        normalizedName: 'oyuncu_guest',
        accountType: 'guest',
        elo: 1100,
        wins: 2,
        losses: 1,
        recentMatches: [
          MatchHistoryEntry(
            matchId: 'm1',
            result: RankedResult.win,
            opponentName: 'Rakip',
            myScore: 3,
            opponentScore: 2,
            eloDelta: 15,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: PlayerProfileBody(
              profile: guest,
              premium: const PremiumEntitlement(
                active: true,
                plan: PremiumPlan.monthly,
                provider: 'google_play',
                productId: 'linkball_pro_monthly',
                startedAt: 1,
                expiresAt: 2,
                autoRenewing: true,
                subscriptionState: 'active',
                benefits: PremiumBenefits.inactive(),
                updatedAt: 1,
              ),
              onEditNickname: () {},
              onEditAvatar: () {},
              onLinkAccount: () {},
              onOpen: (_) {},
            ),
          ),
          size: const Size(400, 1800),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Piramit rekorları'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Piramit rekorları'), findsOneWidget);
      expect(find.text('Eşleştirme rekorları'), findsOneWidget);
      expect(find.text('Pyramid rekorları'), findsNothing);
      expect(find.text('Matching rekorları'), findsNothing);
      expect(find.text('Maç geçmişim'), findsNothing);
      expect(find.text('Dolabım (Koleksiyon)'), findsNothing);

      // Match history sheet shows Skor farkı instead of Gol farkı.
      final historyBtn = find.byKey(
        const ValueKey('profile-match-history-shortcut'),
      );
      await tester.scrollUntilVisible(
        historyBtn,
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(historyBtn);
      await tester.pumpAndSettle();
      expect(find.text('Skor farkı'), findsOneWidget);
      expect(find.text('Gol farkı'), findsNothing);
    },
  );

  testWidgets(
    'showGuestAvatarPickerSheet lists 4 starter avatars and selects chosen id',
    (tester) async {
      String? picked;
      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showGuestAvatarPickerSheet(
                  context,
                  selectedAvatarId: 'starter_ball',
                  onSelect: (id) async => picked = id,
                ),
                child: const Text('Avatar seç'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Avatar seç'));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('guest-avatar-starter_ball')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('guest-avatar-captain_shield')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('guest-avatar-keeper_glove')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('guest-avatar-playmaker_star')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('guest-avatar-captain_shield')));
      await tester.pumpAndSettle();
      expect(picked, 'captain_shield');
    },
  );

  testWidgets(
    'PrivacyAccountPage displays Linkball profile nickname over stale Auth displayName',
    (tester) async {
      await tester.pumpWidget(
        _wrap(PrivacyAccountPage(gateway: _NicknameAccountFake())),
      );
      await tester.pumpAndSettle();

      expect(find.text('GuncelTakmaAd'), findsOneWidget);
      expect(find.text('EskiAuthAdi'), findsNothing);
    },
  );

  test(
    'AccountDeletionService.clearLocalAccountCaches removes account/solo keys and preserves device prefs',
    () async {
      SharedPreferences.setMockInitialValues({
        'achievement_seen_unlocks_v1': ['first_whistle'],
        'club_manager_career_v8_easy': '{}',
        'player_journey_completed_ids': ['messi'],
        'sc_practice_records_v2': '{}',
        'pvp.v1.alice.club_club.pending': '{}',
        'custom_cache_alice_flag': true,
        'linkball.theme_mode': 'dark',
        'linkball.language': 'tr',
      });

      await AccountDeletionService.clearLocalAccountCaches(uid: 'alice');
      final prefs = await SharedPreferences.getInstance();

      expect(prefs.containsKey('achievement_seen_unlocks_v1'), isFalse);
      expect(prefs.containsKey('club_manager_career_v8_easy'), isFalse);
      expect(prefs.containsKey('player_journey_completed_ids'), isFalse);
      expect(prefs.containsKey('sc_practice_records_v2'), isFalse);
      expect(prefs.containsKey('pvp.v1.alice.club_club.pending'), isFalse);
      expect(prefs.containsKey('custom_cache_alice_flag'), isFalse);
      expect(prefs.getString('linkball.theme_mode'), 'dark');
      expect(prefs.getString('linkball.language'), 'tr');
    },
  );
}
