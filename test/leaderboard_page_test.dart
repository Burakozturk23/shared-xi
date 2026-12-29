import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/models/leaderboard_models.dart';
import 'package:shared_xi/models/ranked_tier.dart';
import 'package:shared_xi/screens/leaderboard_page.dart';
import 'package:shared_xi/services/social/social_gateways.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

class _TestLeaderboardGateway extends LeaderboardGateway {
  _TestLeaderboardGateway({
    this.userId = 'me',
    this.guest = false,
    required this.entries,
    this.ownOutsideEntry,
  });

  final String? userId;
  final bool guest;
  final List<LeaderboardEntry> entries;
  final LeaderboardEntry? ownOutsideEntry;

  @override
  String? get uid => userId;

  @override
  bool get isGuest => guest;

  @override
  Future<void> prepare() async {}

  @override
  Future<LeaderboardEntry?> fetchOwnEntry(
    LeaderboardScope scope,
    DateTime date,
  ) async => ownOutsideEntry;

  @override
  Stream<LeaderboardSnapshot> watch(LeaderboardScope scope, DateTime date) =>
      Stream.value(
        LeaderboardSnapshot(
          scope: scope,
          periodKey: scope == LeaderboardScope.global ? 'all-time' : '2026-12-14',
          availability: LeaderboardAvailability.available,
          serverValidated: true,
          entries: entries,
        ),
      );
}

class _FetchCountingGateway extends LeaderboardGateway {
  _FetchCountingGateway(this.entries);
  final List<LeaderboardEntry> entries;
  int fetchCalls = 0;
  int watchCalls = 0;

  @override
  String? get uid => 'me';

  @override
  bool get isGuest => false;

  @override
  Future<void> prepare() async {}

  @override
  Future<LeaderboardEntry?> fetchOwnEntry(
    LeaderboardScope scope,
    DateTime date,
  ) async => null;

  @override
  Future<LeaderboardSnapshot> fetch(
    LeaderboardScope scope,
    DateTime date, {
    bool forceRefresh = false,
  }) async {
    fetchCalls++;
    return LeaderboardSnapshot(
      scope: scope,
      periodKey: scope == LeaderboardScope.global ? 'all-time' : '2026-12-14',
      availability: LeaderboardAvailability.available,
      serverValidated: true,
      entries: entries,
    );
  }

  @override
  Stream<LeaderboardSnapshot> watch(LeaderboardScope scope, DateTime date) {
    watchCalls++;
    return const Stream.empty();
  }
}

Widget _wrap(Widget child, {Size size = const Size(400, 860)}) => MaterialApp(
  theme: OrtakSahaTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: true),
    child: child,
  ),
);

void main() {
  final sampleGlobalEntries = <LeaderboardEntry>[
    const LeaderboardEntry(
      rank: 1,
      uid: 'p1',
      displayName: 'EfsaneKaptan',
      value: 1860,
    ),
    const LeaderboardEntry(
      rank: 2,
      uid: 'p2',
      displayName: 'UstaTaktisyen',
      value: 1640,
    ),
    const LeaderboardEntry(
      rank: 3,
      uid: 'p3',
      displayName: 'ElmasForvet',
      value: 1490,
    ),
    const LeaderboardEntry(
      rank: 4,
      uid: 'me',
      displayName: 'BeratKaptan',
      value: 1210,
    ),
    const LeaderboardEntry(
      rank: 5,
      uid: 'p5',
      displayName: 'GumusKaleci',
      value: 1050,
    ),
  ];

  testWidgets(
    'LeaderboardPage filters by tier, shows empty state, keeps pinned My Rank bar and opens SeasonRulesSheet',
    (tester) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final gw = _TestLeaderboardGateway(
        userId: 'me',
        entries: sampleGlobalEntries,
      );

      await tester.pumpWidget(
        _wrap(
          LeaderboardPage(
            initialScope: LeaderboardScope.global,
            gateway: gw,
            now: () => DateTime.utc(2026, 12, 14, 12, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tier filter strip renders Tümü + all 7 tiers.
      expect(
        find.byKey(const ValueKey('leaderboard-tier-filter-strip')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('leaderboard-tier-chip-all')), findsOneWidget);
      for (final tier in RankedTier.values) {
        expect(
          find.byKey(ValueKey('leaderboard-tier-chip-${tier.id}')),
          findsOneWidget,
        );
      }

      // Pinned bottom bar shows current player's rank, name, tier and Elo.
      final pinned = find.byKey(const ValueKey('leaderboard-pinned-my-rank'));
      expect(pinned, findsOneWidget);
      expect(
        find.descendant(of: pinned, matching: find.text('#4')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinned, matching: find.text('BeratKaptan')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinned, matching: find.text('Altın')),
        findsOneWidget,
      );

      // Filtering by Altın shows only BeratKaptan (Elo 1210).
      final goldChip = find.byKey(const ValueKey('leaderboard-tier-chip-gold'));
      await tester.ensureVisible(goldChip);
      await tester.tap(goldChip);
      await tester.pumpAndSettle();
      expect(find.text('Altın Kümesi'), findsOneWidget);
      expect(find.text('EfsaneKaptan'), findsNothing);

      // Filtering by Bronz (no players <1000) shows empty tier message.
      final bronzeChip = find.byKey(
        const ValueKey('leaderboard-tier-chip-bronze'),
      );
      await tester.ensureVisible(bronzeChip);
      await tester.tap(bronzeChip);
      await tester.pumpAndSettle();
      expect(find.text('Bu kümede henüz oyuncu yok'), findsOneWidget);

      // Tapping (i) opens SeasonRulesSheet with player's current tier highlighted.
      await tester.tap(
        find.byKey(const ValueKey('leaderboard-season-rules-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('season-rules-sheet')), findsOneWidget);
      expect(find.text('Sezon Nasıl İşler?'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('season-rules-current-tier')),
        findsOneWidget,
      );
      expect(find.text('18 gün kaldı'), findsOneWidget);
    },
  );

  testWidgets(
    'Pinned bar shows server rank/Elo when outside top 100 and sign-in prompt for guests',
    (tester) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // Outside top 100 with server own entry.
      final outsideGw = _TestLeaderboardGateway(
        userId: 'outside-user',
        entries: sampleGlobalEntries,
        ownOutsideEntry: const LeaderboardEntry(
          rank: 0,
          uid: 'outside-user',
          displayName: 'DisaridakiOyuncu',
          value: 1120,
        ),
      );
      await tester.pumpWidget(
        _wrap(
          LeaderboardPage(
            initialScope: LeaderboardScope.global,
            gateway: outsideGw,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pinned = find.byKey(const ValueKey('leaderboard-pinned-my-rank'));
      expect(
        find.descendant(of: pinned, matching: find.text('100+')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinned, matching: find.text('DisaridakiOyuncu')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: pinned, matching: find.text('Gümüş')),
        findsOneWidget,
      );

      // Guest sees sign-in prompt in pinned bar.
      var signInTapped = false;
      final guestGw = _TestLeaderboardGateway(
        userId: null,
        guest: true,
        entries: sampleGlobalEntries,
      );
      await tester.pumpWidget(
        _wrap(
          LeaderboardPage(
            initialScope: LeaderboardScope.global,
            gateway: guestGw,
            onOpenSignIn: () => signInTapped = true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Sıralamaya girmek için giriş yap'),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('leaderboard-guest-signin-btn')),
      );
      await tester.pump();
      expect(signInTapped, isTrue);
    },
  );

  testWidgets(
    'Daily high score does not leak fake Elo tier into SeasonRulesSheet',
    (tester) async {
      tester.view.physicalSize = const Size(400, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final dailyGw = _TestLeaderboardGateway(
        userId: 'me',
        entries: const [
          LeaderboardEntry(
            rank: 1,
            uid: 'me',
            displayName: 'GunlukLider',
            value: 950,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          LeaderboardPage(
            initialScope: LeaderboardScope.daily,
            gateway: dailyGw,
            now: () => DateTime.utc(2026, 12, 14, 12, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('leaderboard-season-rules-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('season-rules-sheet')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('season-rules-current-tier')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'LeaderboardPage uses one-shot fetch and refresh button triggers fresh fetch',
    (tester) async {
      final gw = _FetchCountingGateway(sampleGlobalEntries);
      await tester.pumpWidget(
        _wrap(
          LeaderboardPage(
            initialScope: LeaderboardScope.daily,
            gateway: gw,
            now: () => DateTime.utc(2026, 12, 14, 12, 0),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(gw.watchCalls, 0);
      expect(gw.fetchCalls, 3);

      await tester.tap(
        find.byKey(const ValueKey('leaderboard-refresh-button')),
      );
      await tester.pumpAndSettle();

      expect(gw.watchCalls, 0);
      expect(gw.fetchCalls, 4);
    },
  );
}
