import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/models/progression_models.dart';
import 'package:shared_xi/models/ranked_tier.dart';
import 'package:shared_xi/models/solo_profile_summary.dart';
import 'package:shared_xi/screens/player_profile_page.dart';
import 'package:shared_xi/screens/profile_hub_page.dart';
import 'package:shared_xi/services/profile_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

class _FakeProfileHubGateway extends ProfileHubGateway {
  const _FakeProfileHubGateway({
    required this.persistent,
    required this.guestSnapshot,
  });

  final bool persistent;
  final GuestProgressSnapshot guestSnapshot;

  @override
  bool get hasPersistentAccount => persistent;

  @override
  Future<GuestProgressSnapshot> loadGuestProgress() async => guestSnapshot;
}

Widget _wrap(
  Widget child, {
  Size size = const Size(400, 900),
  double textScale = 1.0,
}) => MaterialApp(
  theme: OrtakSahaTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(
      size: size,
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets(
    'ProfileHubPage shows guest risk warning card with real metrics and Google CTA',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var linkedTapped = false;
      const gw = _FakeProfileHubGateway(
        persistent: false,
        guestSnapshot: GuestProgressSnapshot(
          solo: SoloProfileSummary(
            completedJourneys: 7,
            totalJourneys: 40,
            completedSquadThemes: 4,
            managerWins: 11,
          ),
        ),
      );

      await tester.pumpWidget(
        _wrap(
          ProfileHubPage(
            gateway: gw,
            onLinkGoogle: () => linkedTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('guest-progress-risk-card')),
        findsOneWidget,
      );
      expect(find.text('KONUK PROFİL · YEREL ÖZET'), findsOneWidget);
      expect(find.text('İlerlemen risk altında'), findsOneWidget);
      expect(find.textContaining('cihaz değiştirdiğinde'), findsOneWidget);

      // 3 concrete local solo metrics (no synthetic level/XP).
      expect(find.text('7 / 40'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('11'), findsOneWidget);
      expect(find.text('Seviye 4'), findsNothing);
      expect(find.text('820 XP'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('guest-protect-account-cta')));
      await tester.pump();
      expect(linkedTapped, isTrue);
    },
  );

  testWidgets(
    'PlayerProfileBody shows level progress, Solo Rekorlarım, Active Season card, past badges, SeasonRulesSheet and Match History shortcut',
    (tester) async {
      tester.view.physicalSize = const Size(400, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final profile = UserProfile(
        uid: 'alice',
        displayName: 'KaptanBerat',
        normalizedName: 'kaptanberat',
        accountType: 'google',
        elo: 1340,
        wins: 14,
        losses: 5,
        draws: 2,
        seasonId: '2026-12',
        seasonBadges: const [
          SeasonBadge(
            seasonId: '2026-11',
            tier: RankedTier.gold,
            finalElo: 1230,
            peakElo: 1280,
          ),
        ],
        recentMatches: const [
          MatchHistoryEntry(
            matchId: 'm1',
            result: RankedResult.win,
            opponentName: 'RakipAli',
            myScore: 3,
            opponentScore: 1,
            eloDelta: 18,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          PlayerProfileBody(
            profile: profile,
            level: const ProgressionLevel(
              level: 12,
              currentXp: 1840,
              nextLevelXp: 2500,
              cap: 50,
            ),
            soloSummary: const SoloProfileSummary(
              bestDailyStreak: 9,
              dailyPlayedToday: 4,
              completedJourneys: 7,
              totalJourneys: 40,
              solvedJourneyStages: 31,
              completedSquadThemes: 6,
              bestSquadScore: 94,
              managerWins: 12,
              managerSeasons: 2,
              managerTrophies: 1,
            ),
            now: DateTime.utc(2026, 12, 14, 12, 0),
            onEditNickname: () {},
            onEditAvatar: () {},
            onLinkAccount: () {},
            onOpen: (_) {},
          ),
          size: const Size(400, 960),
        ),
      );
      await tester.pumpAndSettle();

      // Level card shows remaining XP cleanly.
      expect(
        find.byKey(const ValueKey('profile-level-progress-card')),
        findsOneWidget,
      );
      expect(find.text('Seviye atlamaya 660 XP'), findsOneWidget);

      // Active Season card shows season title, countdown, and past season badge.
      final seasonCard = find.byKey(const ValueKey('profile-active-season-card'));
      await tester.ensureVisible(seasonCard);
      expect(seasonCard, findsOneWidget);
      expect(find.text('Sezon · Aralık'), findsOneWidget);
      expect(find.text('18 gün kaldı'), findsOneWidget);
      expect(
        find.text('Sezonu bitirdiğin lig buraya rozet olarak işlenir.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('profile-past-season-badges')),
        findsOneWidget,
      );
      expect(find.text('Kasım 2026 · Altın'), findsOneWidget);

      // Tapping Active Season card opens SeasonRulesSheet with Platin highlighted.
      await tester.tap(find.byKey(const ValueKey('profile-season-rules-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('season-rules-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('season-rules-current-tier')),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();

      // Solo Rekorlarım card displays real records across Linkball solo modes.
      final soloCard = find.byKey(const ValueKey('profile-solo-records-card'));
      await tester.scrollUntilVisible(soloCard, 200);
      expect(soloCard, findsOneWidget);
      expect(find.text('Solo Rekorlarım'), findsOneWidget);
      expect(find.text('9 gün'), findsOneWidget);
      expect(find.text('7 / 40'), findsOneWidget);
      expect(find.text('94'), findsOneWidget);
      expect(find.text('1 kupa'), findsOneWidget);

      // Match History shortcut opens match history bottom sheet in one tap.
      final historyBtn = find.byKey(
        const ValueKey('profile-match-history-shortcut'),
      );
      await tester.scrollUntilVisible(
        historyBtn,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(historyBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('profile-match-history-sheet')),
        findsOneWidget,
      );
      expect(find.text('RakipAli'), findsOneWidget);
    },
  );

  testWidgets(
    'Guest ProfileHubPage fits 320px width and 2.0x text scale with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const gw = _FakeProfileHubGateway(
        persistent: false,
        guestSnapshot: GuestProgressSnapshot(
          elo: 1020,
          level: 2,
          totalXp: 310,
          completedSoloCount: 5,
        ),
      );
      await tester.pumpWidget(
        _wrap(
          const ProfileHubPage(gateway: gw),
          size: const Size(320, 640),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
