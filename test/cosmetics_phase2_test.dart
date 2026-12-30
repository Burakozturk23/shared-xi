import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/cosmetics_models.dart';
import 'package:shared_xi/models/friend_models.dart';
import 'package:shared_xi/models/leaderboard_models.dart';
import 'package:shared_xi/online/online_mode_catalog.dart';
import 'package:shared_xi/online/pvp_page.dart';
import 'package:shared_xi/screens/friends_page.dart';
import 'package:shared_xi/screens/leaderboard_page.dart';
import 'package:shared_xi/services/pvp_service.dart';
import 'package:shared_xi/services/social/social_gateways.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/club_race_arena.dart';
import 'package:shared_xi/widgets/cosmetic_frame.dart';
import 'package:shared_xi/widgets/matchday_vs_banner.dart';
import 'package:shared_xi/widgets/matchday_vs_card.dart';

class _OfflineImageCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.error(StateError('No network images in widget tests'));
}

class _Phase2LeaderboardGateway extends LeaderboardGateway {
  @override
  String? get uid => 'outside-top-100';

  @override
  Future<void> prepare() async {}

  @override
  Stream<LeaderboardSnapshot> watch(LeaderboardScope scope, DateTime date) {
    return Stream.value(
      LeaderboardSnapshot(
        scope: scope,
        periodKey: scope == LeaderboardScope.daily ? '2026-12-07' : '2026-W50',
        availability: LeaderboardAvailability.available,
        serverValidated: true,
        entries: const [
          LeaderboardEntry(
            rank: 1,
            uid: 'p1',
            displayName: 'Aslan Kaptan',
            value: 1780,
            frameId: 'frame_gs_tribun',
            kitId: 'kit_galatasaray',
          ),
          LeaderboardEntry(
            rank: 2,
            uid: 'p2',
            displayName: 'Çubuklu Maestro',
            value: 1640,
            frameId: 'frame_fb_tribun',
            kitId: 'kit_fenerbahce',
          ),
          LeaderboardEntry(
            rank: 3,
            uid: 'p3',
            displayName: 'Kartal Şef',
            value: 1590,
            frameId: 'frame_bjk_tribun',
            kitId: 'kit_besiktas',
          ),
          LeaderboardEntry(
            rank: 4,
            uid: 'p4',
            displayName: 'Karadeniz On',
            value: 1470,
            frameId: 'frame_ts_tribun',
            kitId: 'kit_trabzonspor',
          ),
          LeaderboardEntry(
            rank: 5,
            uid: 'p5',
            displayName: 'Projektör Pro',
            value: 1390,
            frameId: 'frame_floodlight',
            kitId: 'kit_retro',
          ),
        ],
      ),
    );
  }
}

class _Phase2FriendsGateway extends FriendsGateway {
  final PublicFriendProfile friendProfile = PublicFriendProfile.fromMap(
    'friend-1',
    {
      'uid': 'friend-1',
      'displayName': 'Saha Kaptanı',
      'nickname': 'kaptan_burak',
      'nicknameLower': 'kaptan_burak',
      'handle': 'kaptan_burak',
      'avatarId': 'champion_cup',
      'frameId': 'frame_fb_tribun',
      'vsCardId': 'vs_fb_tribun',
      'kitId': 'kit_fenerbahce',
      'elo': 1420,
    },
  );

  @override
  bool get isGoogleAccount => true;

  @override
  Future<void> prepare() async {}

  @override
  Future<PublicFriendProfile?> profile(String uid) async =>
      uid == 'friend-1' ? friendProfile : null;

  @override
  Future<FriendSearchResult> search(String name) async => FriendSearchResult(
    found: true,
    profile: friendProfile,
    relationship: FriendRelationship.none,
  );

  @override
  Stream<List<FriendshipEdge>> friends() =>
      Stream.value(const [FriendshipEdge(uid: 'friend-1')]);

  @override
  Stream<List<FriendRequestEdge>> incoming() =>
      Stream.value(const <FriendRequestEdge>[]);

  @override
  Stream<List<FriendRequestEdge>> outgoing() =>
      Stream.value(const <FriendRequestEdge>[]);

  @override
  Stream<List<BlockedUserEdge>> blocks() =>
      Stream.value(const <BlockedUserEdge>[]);

  @override
  Stream<List<FriendMatchInvite>> invites() =>
      Stream.value(const <FriendMatchInvite>[]);
}

class _Phase2PvpService extends PvpService {
  _Phase2PvpService({required this.stage});

  String stage;

  Map<String, dynamic> _player(int i) => {
    'id': '${200000 + i}',
    'name': ['Lionel Messi', 'Kevin De Bruyne', 'Cristiano Ronaldo'][i % 3],
    'country': 'Argentina',
    'position': 'MID',
    'rating': 84,
    'cost': 10,
  };

  Map<String, dynamic> _criterion(int i) => {
    'id': 'club:$i',
    'label': [
      'Galatasaray',
      'Fenerbahçe',
      'Beşiktaş',
    ][i % 3],
  };

  Map<String, dynamic> roomSnapshot() => {
    'id': 'AABBCCDD',
    'mode': 'grid_classic',
    'playKind': 'friend',
    'myUid': 'alice',
    'revision': 4,
    'host': 'alice',
    'guest': 'bob',
    'names': {'alice': 'KaptanAlice', 'bob': 'RakipBob'},
    'cosmetics': {
      'alice': {
        'avatarId': 'champion_cup',
        'frameId': 'frame_gs_tribun',
        'vsCardId': 'vs_gs_tribun',
        'kitId': 'kit_galatasaray',
      },
      'bob': {
        'avatarId': 'speedster_bolt',
        'frameId': 'frame_fb_tribun',
        'vsCardId': 'vs_fb_tribun',
        'kitId': 'kit_fenerbahce',
      },
    },
    'status': stage,
    'ready': {'alice': true, 'bob': true},
    'choices': {'left': 'club:0', 'right': 'club:1'},
    'scores': {'alice': 3, 'bob': 2},
    'owners': {},
    'used': {},
    'gridRules': 2,
    'gridWrong': {'alice': 0, 'bob': 1},
    'wrongMoves': {'alice': 0, 'bob': 1},
    'serverNow': 10000,
    'startsAt': stage == 'countdown' ? 14000 : 5000,
    'endsAt': 95000,
    'turnDeadline': 45000,
    'turnUid': 'alice',
    'rows': List.generate(3, _criterion),
    'cols': List.generate(3, _criterion),
    'criteria': List.generate(2, _criterion),
    'players': List.generate(9, _player),
    'ruleVersion': 'PVP_RULES_V1',
    'dataRevision': 'pvp-phase2-test',
  };

  @override
  Future<Map<String, dynamic>> load(String mode) async => {
    'dataRevision': 'pvp-phase2-test',
    'linked': true,
    'availability': {'friendEnabled': true, 'rankedEnabled': true},
    'clubs': List.generate(3, _criterion),
    'countries': [
      {'id': 'country:turkey', 'label': 'Türkiye'},
    ],
  };

  @override
  Future<Map<String, dynamic>> enter(
    String mode,
    String kind,
    String action, {
    String? code,
    String profile = 'standard',
  }) async => {'room': roomSnapshot()};

  @override
  Future<Map<String, dynamic>> act(
    Map<String, dynamic> room,
    String action, [
    Map<String, dynamic> extra = const {},
  ]) async => {'room': roomSnapshot()};

  @override
  Future<List<Map<String, dynamic>>> search(
    String mode,
    String query, {
    String? roomId,
  }) async => [_player(0), _player(1)];
}

Future<void> _pumpFramedApp(
  WidgetTester tester,
  Widget child, {
  bool dark = true,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: OrtakSahaTheme.light,
      darkTheme: OrtakSahaTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: inner!,
      ),
      home: child,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  CachedNetworkImageProvider.defaultCacheManager = _OfflineImageCache();

  setUpAll(() async {
    for (final (family, path) in const [
      ('Satoshi', 'assets/fonts/Satoshi-Variable.ttf'),
      ('Inter', 'assets/fonts/Inter-Body-Variable.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(path))).load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Faz 2 Matchday & Cosmetic Polish Widget Tests', () {
    for (final (label, dark, size, scale) in const [
      ('dark 390px', true, Size(390, 844), 1.0),
      ('light 390px', false, Size(390, 844), 1.0),
      ('dark 320x640 1.8x', true, Size(320, 640), 1.8),
    ]) {
      testWidgets(
        'MatchdayVsBanner renders players and waiting state without overflow ($label)',
        (tester) async {
          const me = MatchdayPlayerIdentity(
            uid: 'alice',
            displayName: 'KaptanAlice',
            subtitle: '1420 Elo · Ev Sahibi',
            avatarId: 'champion_cup',
            frameId: 'frame_gs_tribun',
            vsCardId: 'vs_gs_tribun',
            kitId: 'kit_galatasaray',
            ready: true,
          );
          const opp = MatchdayPlayerIdentity(
            uid: 'bob',
            displayName: 'RakipBob',
            subtitle: '1380 Elo · Deplasman',
            avatarId: 'speedster_bolt',
            frameId: 'frame_fb_tribun',
            vsCardId: 'vs_fb_tribun',
            kitId: 'kit_fenerbahce',
            ready: false,
          );
          const waitingOpp = MatchdayPlayerIdentity(
            uid: 'wait',
            displayName: 'Rakip Bekleniyor',
            waiting: true,
          );

          await _pumpFramedApp(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    const MatchdayVsBanner(
                      me: me,
                      opponent: opp,
                      modeTitle: 'Kulüp × Kulüp',
                      animateEntrance: true,
                    ),
                    const SizedBox(height: 12),
                    const MatchdayVsBanner(
                      me: me,
                      opponent: waitingOpp,
                      modeTitle: 'Hızlı Arama',
                      waitingForOpponent: true,
                    ),
                  ],
                ),
              ),
            ),
            dark: dark,
            size: size,
            textScale: scale,
          );

          expect(find.byType(MatchdayVsBanner), findsNWidgets(2));
          expect(find.text('KaptanAlice'), findsNWidgets(2));
          expect(find.text('RakipBob'), findsOneWidget);
          expect(find.text('Rakip Bekleniyor'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'CosmeticAvatarFrame animateEntrance settles across all four rarity tiers',
      (tester) async {
        const tierFrames = <String>[
          starterFrameId, // standard
          'frame_floodlight', // rare
          'frame_emerald_night', // epic
          'frame_gs_tribun', // legendary
        ];

        await _pumpFramedApp(
          tester,
          Scaffold(
            body: Center(
              child: Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final frameId in tierFrames)
                    CosmeticAvatarFrame(
                      avatarId: 'starter_ball',
                      frameId: frameId,
                      radius: 28,
                      animateEntrance: true,
                    ),
                ],
              ),
            ),
          ),
        );

        expect(find.byType(CosmeticAvatarFrame), findsNWidgets(4));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'LeaderboardPage renders CosmeticAvatarFrame on podium and rank rows',
      (tester) async {
        await _pumpFramedApp(
          tester,
          LeaderboardPage(gateway: _Phase2LeaderboardGateway()),
        );

        expect(find.text('Aslan Kaptan'), findsOneWidget);
        expect(find.byType(CosmeticAvatarFrame), findsAtLeastNWidgets(3));

        await tester.scrollUntilVisible(
          find.text('Karadeniz On'),
          220,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Karadeniz On'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is CosmeticAvatarFrame && w.frameId == 'frame_ts_tribun',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FriendsPage renders CosmeticAvatarFrame on friend rows and MatchIdentityCard on search',
      (tester) async {
        final gateway = _Phase2FriendsGateway();
        await _pumpFramedApp(
          tester,
          FriendsPage(key: const ValueKey('friends-list'), gateway: gateway),
        );

        // Friend list row hydrates PublicFriendProfile and renders CosmeticAvatarFrame.
        expect(find.text('Saha Kaptanı'), findsOneWidget);
        expect(find.byType(CosmeticAvatarFrame), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);

        // Open search tab directly with a fresh key and verify MatchIdentityCard on result.
        await _pumpFramedApp(
          tester,
          FriendsPage(
            key: const ValueKey('friends-search'),
            gateway: gateway,
            initialTab: 2,
          ),
        );

        final input = find.byType(TextField);
        await tester.enterText(input, 'kaptan_burak');
        tester.testTextInput.hide();
        final searchBtn = find.widgetWithText(FilledButton, 'Arkadaş Ara');
        await tester.ensureVisible(searchBtn);
        await tester.tap(searchBtn);
        await tester.pumpAndSettle();

        expect(find.byType(MatchIdentityCard), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PvpPage renders pvp-vs-banner (ready), pvp-countdown-vs-banner (countdown), and ClubRaceScoreCard cosmetics (playing)',
      (tester) async {
        // 1) Ready lobby stage
        await _pumpFramedApp(
          tester,
          PvpPage(
            key: const ValueKey('pvp-ready'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: 'AABBCCDD',
            service: _Phase2PvpService(stage: 'ready'),
          ),
          settle: false,
        );
        expect(find.byKey(const ValueKey('pvp-vs-banner')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // 2) Countdown stage
        await _pumpFramedApp(
          tester,
          PvpPage(
            key: const ValueKey('pvp-countdown'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: 'AABBCCDD',
            service: _Phase2PvpService(stage: 'countdown'),
          ),
          settle: false,
        );
        expect(
          find.byKey(const ValueKey('pvp-countdown-vs-banner')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();

        // 3) Live playing HUD stage
        await _pumpFramedApp(
          tester,
          PvpPage(
            key: const ValueKey('pvp-playing'),
            mode: OnlinePlayMode.gridClassic,
            playKind: 'friend',
            joinCode: 'AABBCCDD',
            service: _Phase2PvpService(stage: 'playing'),
          ),
          settle: false,
        );
        expect(find.byType(ClubRaceScoreCard), findsOneWidget);
        expect(find.byType(CosmeticAvatarFrame), findsNWidgets(2));
        expect(
          find.byWidgetPredicate(
            (w) => w is CosmeticAvatarFrame && w.frameId == 'frame_gs_tribun',
          ),
          findsOneWidget,
        );
        expect(
          find.byWidgetPredicate(
            (w) => w is CosmeticAvatarFrame && w.frameId == 'frame_fb_tribun',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    for (final (label, dark, size, scale) in const [
      ('dark 390px', true, Size(390, 844), 1.0),
      ('light 390px', false, Size(390, 844), 1.0),
      ('dark 320x640 1.8x', true, Size(320, 640), 1.8),
    ]) {
      testWidgets(
        'MatchdayPlayerScoreChip renders active and inactive chips without overflow ($label)',
        (tester) async {
          await _pumpFramedApp(
            tester,
            Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Row(
                      children: [
                        Expanded(
                          child: MatchdayPlayerScoreChip(
                            displayName: 'KaptanAlice',
                            score: 4,
                            avatarId: 'champion_cup',
                            frameId: 'frame_gs_tribun',
                            activeTurn: true,
                            isMe: true,
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: MatchdayPlayerScoreChip(
                            displayName: 'RakipBob',
                            score: 3,
                            avatarId: 'speedster_bolt',
                            frameId: 'frame_fb_tribun',
                            activeTurn: false,
                            isMe: false,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            dark: dark,
            size: size,
            textScale: scale,
          );

          expect(find.byType(MatchdayPlayerScoreChip), findsNWidgets(2));
          expect(find.byType(CosmeticAvatarFrame), findsNWidgets(2));
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}
