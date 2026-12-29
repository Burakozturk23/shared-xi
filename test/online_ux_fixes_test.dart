import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/friend_models.dart';
import 'package:shared_xi/models/leaderboard_models.dart';
import 'package:shared_xi/online/career_transfer_online_page.dart';
import 'package:shared_xi/online/online_mode_catalog.dart';
import 'package:shared_xi/online/online_mode_selection_page.dart';
import 'package:shared_xi/online/pvp_page.dart';
import 'package:shared_xi/screens/friends_page.dart';
import 'package:shared_xi/screens/leaderboard_page.dart';
import 'package:shared_xi/screens/online_hub_page.dart';
import 'package:shared_xi/services/career_transfer_service.dart';
import 'package:shared_xi/services/energy_service.dart';
import 'package:shared_xi/services/friends_service.dart';
import 'package:shared_xi/services/nickname_service.dart';
import 'package:shared_xi/services/pvp_service.dart';
import 'package:shared_xi/services/rtdb_client.dart';
import 'package:shared_xi/services/social/social_gateways.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

class _FakeTransport extends EnergyService {
  _FakeTransport(this.handler);
  final Future<Map<String, dynamic>> Function(
    String name,
    Map<String, dynamic> args,
  ) handler;

  @override
  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic>? args,
  ]) => handler(name, args ?? const {});
}

class _FakePvpService extends PvpService {
  _FakePvpService({this.loadResponse, this.rooms = const []});
  final Map<String, dynamic>? loadResponse;
  final List<Map<String, dynamic>> rooms;
  int _roomIdx = 0;
  bool advanceOnNextPoll = false;
  int polls = 0;

  @override
  Future<Map<String, dynamic>> load(String mode) async =>
      loadResponse ??
      {
        'schemaVersion': 1,
        'ruleVersion': 'PVP_RULES_V1',
        'dataRevision': 'v1',
        'availability': {
          'friendEnabled': true,
          'rankedEnabled': true,
          'rewardsEnabled': true,
          'eloEnabled': true,
        },
        'linked': true,
        'activeId': null,
        'activePlayKind': null,
        'history': const [],
        'clubs': const [],
        'countries': const [],
      };

  @override
  Future<Map<String, dynamic>> enter(
    String mode,
    String playKind,
    String action, {
    String? code,
    String profile = 'standard',
  }) async => {
    'room': rooms.isNotEmpty ? rooms[_roomIdx] : null,
  };

  @override
  Future<Map<String, dynamic>> act(
    Map<String, dynamic> room,
    String action, [
    Map<String, dynamic>? extra,
  ]) async {
    if (action == 'poll') {
      polls++;
      if (advanceOnNextPoll && _roomIdx + 1 < rooms.length) {
        advanceOnNextPoll = false;
        _roomIdx++;
      }
    }
    return {'room': rooms.isNotEmpty ? rooms[_roomIdx] : room};
  }
}

class _FakeDuelService extends CareerTransferService {
  _FakeDuelService(this.room);
  Map<String, dynamic> room;
  int polls = 0;
  final List<Map<String, dynamic>> mutations = [];

  @override
  Future<Map<String, dynamic>> onlineLoad(String mode) async => {
    'version': 'v1',
    'availability': {'friends': true, 'ranked': true},
    'room': room,
  };

  @override
  Future<Map<String, dynamic>> poll(Map<String, dynamic> input) async {
    polls++;
    return {'room': room};
  }

  @override
  Future<Map<String, dynamic>> mutate(
    String call,
    Map<String, dynamic> input,
  ) async {
    mutations.add({'call': call, ...input});
    if (input['action'] == 'rematch') {
      room = {
        ...room,
        'rematch': {'alice': true},
      };
    }
    return {'room': room};
  }
}

class _SearchFriendsFake extends FriendsGateway {
  String? lastQuery;
  final List<FriendshipEdge> friendRows;
  _SearchFriendsFake({this.friendRows = const []});

  @override
  bool get isGoogleAccount => true;
  @override
  Future<void> prepare() async {}
  @override
  Stream<List<FriendshipEdge>> friends() => Stream.value(friendRows);
  @override
  Stream<List<FriendRequestEdge>> incoming() => Stream.value(const []);
  @override
  Stream<List<FriendRequestEdge>> outgoing() => Stream.value(const []);
  @override
  Stream<List<BlockedUserEdge>> blocks() => Stream.value(const []);
  @override
  Stream<List<FriendMatchInvite>> invites() => Stream.value(const []);
  @override
  Future<PublicFriendProfile?> profile(String uid) async => PublicFriendProfile(
    uid: uid,
    displayName: 'Burak Yılmaz',
    normalizedName: 'burak_10',
    avatarId: 'starter_ball',
    elo: 1320,
  );
  @override
  Future<FriendSearchResult> search(String name) async {
    lastQuery = name;
    return FriendSearchResult(
      found: true,
      profile: await profile('burak-uid'),
      relationship: FriendRelationship.none,
    );
  }
}

Map<String, dynamic> _draftRoom(String id, int rev) => {
  'id': id,
  'mode': 'club_manager',
  'playKind': 'friend',
  'status': 'playing',
  'managerRules': 3,
  'phase': 'draft',
  'host': 'alice',
  'guest': 'bob',
  'myUid': 'alice',
  'names': {'alice': 'Alice', 'bob': 'Bob'},
  'scores': {'alice': 0, 'bob': 0},
  'revision': rev,
  'serverNow': 10000,
  'startsAt': 9000,
  'endsAt': 190000,
  'pick': 0,
  'totalPicks': 22,
  'turnUid': 'alice',
  'pickDeadline': 35000,
  'picks': {'alice': const [], 'bob': const []},
  'legal': const ['400033'],
  'pool': const [
    {
      'id': '400033',
      'name': 'Test Forvet',
      'position': 'ATT',
      'rating': 86,
      'country': 'Spain',
    },
  ],
  'formations': {
    'alice': const ['433'],
    'bob': const ['433'],
  },
  'chemistry': {
    'alice': {'score': 0, 'pairs': const []},
    'bob': {'score': 0, 'pairs': const []},
  },
  'anchors': const [],
  'poolLinks': const [],
};

Widget _app(Widget home) => MaterialApp(
  theme: OrtakSahaTheme.dark,
  home: home,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('explicit europe-west1 RTDB URL is shared across PvP and duels', () {
    expect(
      kLinkballRtdbUrl,
      'https://sharedix-default-rtdb.europe-west1.firebasedatabase.app',
    );
    expect(PvpPage.signalDatabaseUrl, kLinkballRtdbUrl);
    expect(CareerTransferOnlinePage.signalDatabaseUrl, kLinkballRtdbUrl);
  });

  test('NicknameService.sanitizeSearchQuery strips leading @ and spaces', () {
    expect(NicknameService.sanitizeSearchQuery('  @burak_10 '), 'burak_10');
    expect(NicknameService.sanitizeSearchQuery('@@saha_1'), 'saha_1');
    expect(NicknameService.sanitizeSearchQuery('oyuncu'), 'oyuncu');
  });

  test('CareerTransferService.onlineLoad resumes cross-device room when prefs empty',
      () async {
    SharedPreferences.setMockInitialValues({});
    final calls = <Map<String, dynamic>>[];
    final svc = CareerTransferService(
      currentUser: () => 'alice',
      ensureUid: () async => 'alice',
      isGoogleAccount: () => true,
      transport: _FakeTransport((name, args) async {
        calls.add({'name': name, ...args});
        if (name == 'getCareerTransfer') return {'version': 'v4'};
        if (name == 'enterCareerTransferOnline') {
          return {
            'room': {'id': 'ROOM1234', 'mode': 'transfer_duel', 'status': 'playing'},
          };
        }
        return {};
      }),
    );

    final status = await svc.onlineLoad('transfer_duel');
    expect((status['room'] as Map)['id'], 'ROOM1234');
    expect(
      calls.any(
        (c) =>
            c['name'] == 'enterCareerTransferOnline' &&
            c['action'] == 'resume' &&
            c['mode'] == 'transfer_duel',
      ),
      isTrue,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('career_transfer.room.alice.transfer_duel'), 'ROOM1234');
  });

  testWidgets('PvpPage hides terminal activeId from setup screen', (t) async {
    final service = _FakePvpService(
      loadResponse: {
        'schemaVersion': 1,
        'ruleVersion': 'PVP_RULES_V1',
        'dataRevision': 'v1',
        'availability': {
          'friendEnabled': true,
          'rankedEnabled': true,
          'rewardsEnabled': true,
          'eloEnabled': true,
        },
        'linked': true,
        'activeId': 'DEAD0001',
        'activePlayKind': 'ranked',
        'history': [
          {'id': 'DEAD0001', 'status': 'forfeit', 'playKind': 'ranked'},
        ],
        'clubs': const [],
        'countries': const [],
      },
    );
    await t.pumpWidget(
      _app(
        PvpPage(
          mode: OnlinePlayMode.gridClassic,
          playKind: 'friend',
          service: service,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Kayıtlı maça devam et'), findsNothing);
    expect(
      find.text('Bu modda diğer eşleşme türünde kayıtlı bir maçın var.'),
      findsNothing,
    );
  });

  testWidgets('PvpPage resets club_manager draft selection when room id changes',
      (t) async {
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final service = _FakePvpService(
      loadResponse: {
        'schemaVersion': 1,
        'ruleVersion': 'PVP_RULES_V1',
        'dataRevision': 'v1',
        'availability': {
          'friendEnabled': true,
          'rankedEnabled': true,
          'rewardsEnabled': true,
          'eloEnabled': true,
        },
        'linked': true,
        'activeId': 'DRAFT001',
        'activePlayKind': 'friend',
        'history': const [],
        'clubs': const [],
        'countries': const [],
      },
      rooms: [_draftRoom('DRAFT001', 1), _draftRoom('DRAFT002', 1)],
    );
    await t.pumpWidget(
      _app(
        PvpPage(
          mode: OnlinePlayMode.clubManager,
          playKind: 'friend',
          service: service,
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Kayıtlı maça devam et'));
    await t.pumpAndSettle();

    final list = find.byType(Scrollable).first;
    // Pick player 400033 and switch filter to ATT in DRAFT001.
    final attChip = find.byKey(const ValueKey('draft-filter-ATT'));
    await t.scrollUntilVisible(attChip, 200, scrollable: list);
    await t.pumpAndSettle();
    await t.tap(attChip);
    await t.pumpAndSettle();
    final playerTile = find.byKey(const ValueKey('draft-player-400033'));
    await t.scrollUntilVisible(playerTile, 200, scrollable: list);
    await t.pumpAndSettle();
    await t.tap(playerTile);
    await t.pumpAndSettle();
    final actionBtn = find.byKey(const ValueKey('draft-action'));
    await t.scrollUntilVisible(actionBtn, 200, scrollable: list);
    await t.pumpAndSettle();
    final draftBtn = t.widget<FilledButton>(
      find.descendant(of: actionBtn, matching: find.byType(FilledButton)),
    );
    expect(draftBtn.onPressed, isNotNull);

    // Refresh loads DRAFT002 -> draft selection must be reset.
    final pollsBefore = service.polls;
    service.advanceOnNextPoll = true;
    await t.tap(find.byTooltip('Yenile'));
    await t.pumpAndSettle();
    expect(service.polls, greaterThan(pollsBefore));
    await t.scrollUntilVisible(actionBtn, 200, scrollable: list);
    await t.pumpAndSettle();
    final draftBtnAfter = t.widget<FilledButton>(
      find.descendant(of: actionBtn, matching: find.byType(FilledButton)),
    );
    expect(draftBtnAfter.onPressed, isNull);
  });

  testWidgets('FriendsPage strips @ in search, shows displayName in dialogs and invites friend',
      (t) async {
    t.view.physicalSize = const Size(480, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final fake = _SearchFriendsFake(
      friendRows: const [FriendshipEdge(uid: 'burak-uid')],
    );
    await t.pumpWidget(_app(FriendsPage(gateway: fake, initialTab: 2)));
    await t.pumpAndSettle();

    await t.enterText(find.byType(TextField), '@burak_10');
    await t.tap(find.widgetWithText(FilledButton, 'Arkadaş Ara'));
    await t.pumpAndSettle();
    expect(fake.lastQuery, 'burak_10');

    // Switch to friends list and check block dialog displayName + invite flow.
    final friendsTab = find.descendant(
      of: find.byType(TabBar),
      matching: find.text('Arkadaşlarım'),
    );
    await t.ensureVisible(friendsTab);
    await t.pumpAndSettle();
    await t.tap(friendsTab);
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Arkadaş seçenekleri'));
    await t.pumpAndSettle();
    await t.tap(find.text('Engelle'));
    await t.pumpAndSettle();
    expect(find.textContaining('Burak Yılmaz'), findsWidgets);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Maça Davet Et'));
    await t.pumpAndSettle();
    final modePage = t.widget<OnlineModeSelectionPage>(
      find.byType(OnlineModeSelectionPage),
    );
    expect(modePage.ranked, isFalse);
    expect(modePage.preselectedInviteFriendUid, 'burak-uid');
    expect(modePage.preselectedInviteFriendName, 'Burak Yılmaz');
  });

  testWidgets('OnlineHubPage opens global ELO leaderboard and resolves friend room code',
      (t) async {
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    String? resolvedInput;
    await t.pumpWidget(
      _app(
        Scaffold(
          body: OnlineHubPage(
            persistentAccount: true,
            invites: Stream.value(const []),
            me: Stream.value(null),
            friends: Stream.value(const []),
            incoming: Stream.value(const []),
            resolveRoomCode: (code) async {
              resolvedInput = code;
              return ResolvedFriendRoom(
                engine: 'pvp',
                mode: 'player_auction',
                roomId: code,
                code: code,
              );
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    // Leaderboard entry opens global ELO scope.
    expect(OnlineHubPage.leaderboardEntry.page, isA<LeaderboardPage>());
    expect(
      (OnlineHubPage.leaderboardEntry.page as LeaderboardPage).initialScope,
      LeaderboardScope.global,
    );

    // Join by code opens resolver sheet and pushes resolved mode with joinCode.
    final joinBtn = find.text('Kodu Gir');
    await t.scrollUntilVisible(
      joinBtn,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(joinBtn);
    await t.pumpAndSettle();
    await t.tap(joinBtn);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'a1b2c3d4');
    await t.pump();
    await t.tap(find.text('Odaya Katıl'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(resolvedInput, 'A1B2C3D4');
    final pvp = t.widget<PvpPage>(find.byType(PvpPage));
    expect(pvp.mode, OnlinePlayMode.playerAuction);
    expect(pvp.joinCode, 'A1B2C3D4');
  });

  testWidgets('CareerTransferOnlinePage renders Turkish position, opponentCorrect, bot band, forfeit title, rematch & signal poll',
      (t) async {
    // 1. Mystery Duel Turkish position & opponentCorrect.
    final signalCtrl = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(signalCtrl.close);
    final mysterySvc = _FakeDuelService({
      'id': 'MYST0001',
      'code': 'MYST0001',
      'mode': 'mystery_duel',
      'ranked': false,
      'status': 'playing',
      'revision': 1,
      'round': 0,
      'totalRounds': 5,
      'serverNow': 15000,
      'startsAt': 9000,
      'deadline': 39000,
      'opponent': 'bob',
      'mine': {'score': 0, 'correct': 0},
      'theirs': {'score': 0, 'correct': 0},
      'submitted': true,
      'reveal': 10,
      'opponentAnswer': 99,
      'opponentCorrect': true,
      'question': {
        'kind': 'mystery_duel',
        'country': 'İspanya',
        'position': 'MID',
        'options': [
          {'id': 10, 'name': 'Oyuncu A'},
          {'id': 99, 'name': 'Oyuncu B'},
        ],
        'hints': const [],
      },
    });
    await t.pumpWidget(
      _app(
        CareerTransferOnlinePage(
          mode: 'mystery_duel',
          service: mysterySvc,
          signalStream: (_, _) => signalCtrl.stream,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Orta saha'), findsWidgets);
    expect(find.textContaining('MID'), findsNothing);
    final rivalRight = find.text('Rakip de bildi');
    await t.scrollUntilVisible(
      rivalRight,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(rivalRight, findsOneWidget);

    // Signal with higher rev triggers immediate poll.
    final beforePolls = mysterySvc.polls;
    signalCtrl.add({'rev': 2, 'status': 'playing'});
    await t.pumpAndSettle();
    expect(mysterySvc.polls, greaterThan(beforePolls));

    // 2. Bot match result shows bot band instead of ranked 5-match cap.
    final botSvc = _FakeDuelService({
      'id': 'BOTDUEL1',
      'code': 'BOTDUEL1',
      'mode': 'transfer_duel',
      'ranked': true,
      'status': 'finished',
      'result': 'win',
      'opponentBot': 'Linkball Botu',
      'rewardEligible': false,
      'mine': {'score': 200, 'correct': 2},
      'theirs': {'score': 100, 'correct': 1},
      'rounds': const [],
    });
    await t.pumpWidget(
      _app(
        CareerTransferOnlinePage(
          key: const ValueKey('bot-duel-case'),
          mode: 'transfer_duel',
          ranked: true,
          service: botSvc,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('0 ELO'), findsOneWidget);
    expect(find.textContaining('ilk 5 geçerli dereceli'), findsNothing);

    // 2b. Transfer Duel setup screen reflects updated 6 transfer / 45 sn / -12 rules.
    final setupSvc = _FakeDuelService(const {});
    await t.pumpWidget(
      _app(
        CareerTransferOnlinePage(
          key: const ValueKey('transfer-setup-case'),
          mode: 'transfer_duel',
          ranked: true,
          service: setupSvc,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('6 transfer'), findsWidgets);
    expect(find.textContaining('45 sn'), findsWidgets);
    final rulesToggle = find.textContaining('Detaylı');
    if (rulesToggle.evaluate().isNotEmpty) {
      await t.ensureVisible(rulesToggle.first);
      await t.tap(rulesToggle.first);
      await t.pumpAndSettle();
    }
    expect(find.textContaining('12'), findsWidgets);

    // 3. Forfeit win/loss titles and friend rematch button.
    final forfeitSvc = _FakeDuelService({
      'id': 'FORF0001',
      'code': 'FORF0001',
      'mode': 'transfer_duel',
      'ranked': false,
      'status': 'forfeit',
      'result': 'win',
      'myUid': 'alice',
      'opponent': 'bob',
      'mine': {'score': 0, 'correct': 0},
      'theirs': {'score': 0, 'correct': 0},
      'rounds': const [],
      'rematch': const {},
    });
    await t.pumpWidget(
      _app(
        CareerTransferOnlinePage(
          key: const ValueKey('forfeit-win-case'),
          mode: 'transfer_duel',
          service: forfeitSvc,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Hükmen Kazandın'), findsOneWidget);
    final rematchBtn = find.byKey(const ValueKey('duel-rematch-btn'));
    expect(rematchBtn, findsOneWidget);
    await t.ensureVisible(rematchBtn);
    await t.tap(rematchBtn);
    await t.pumpAndSettle();
    expect(
      forfeitSvc.mutations.any((m) => m['action'] == 'rematch'),
      isTrue,
    );

    final lossSvc = _FakeDuelService({
      'id': 'FORF0002',
      'code': 'FORF0002',
      'mode': 'transfer_duel',
      'ranked': true,
      'status': 'forfeit',
      'result': 'loss',
      'myUid': 'alice',
      'opponent': 'bob',
      'mine': {'score': 0, 'correct': 0},
      'theirs': {'score': 0, 'correct': 0},
      'rounds': const [],
    });
    await t.pumpWidget(
      _app(
        CareerTransferOnlinePage(
          key: const ValueKey('forfeit-loss-case'),
          mode: 'transfer_duel',
          ranked: true,
          service: lossSvc,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Hükmen Yenildin'), findsOneWidget);
  });
}
