import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_xi/models/community_models.dart';
import 'package:shared_xi/models/loto_models.dart';
import 'package:shared_xi/models/player.dart';
import 'package:shared_xi/screens/supported_bot_page.dart';
import 'package:shared_xi/screens/supported_grid_page.dart';
import 'package:shared_xi/services/energy_service.dart';
import 'package:shared_xi/services/story_support_service.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';
import 'package:shared_xi/widgets/bot_arena.dart';
import 'package:shared_xi/widgets/club_race_arena.dart';
import 'package:shared_xi/widgets/data_issue_report.dart';
import 'package:shared_xi/widgets/loto_board_view.dart';
import 'package:shared_xi/widgets/stadium_backdrop.dart';

class _TestGridWire extends EnergyService {
  _TestGridWire({this.finished = false});

  bool finished;

  @override
  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> input = const {},
  ]) async {
    final mode = input['mode'] as String? ?? 'solo_grid_classic';
    return {
      'legacy': false,
      'availability': true,
      'version': 'v',
      'serverNow': 0,
      'records': {
        '$mode:medium': {'best': 160, 'completed': 3, 'wins': 0},
      },
      'session': {
        'id': 'run_grid_4',
        'version': 'v',
        'mode': mode,
        'revision': 0,
        'finished': finished,
        'completed': finished,
        'turn': 'user',
        'difficulty': 'medium',
        'wrong': 1,
        'wrongCost': 5,
        'feedback': 'Örnek geri bildirim',
        'assisted': false,
        'cells': <String, dynamic>{},
        'axes': <String, dynamic>{},
        'userScore': 45,
        'botScore': 30,
        'roundsUsed': 2,
        'pairNumber': 1,
        'rows': [
          for (var i = 0; i < 3; i++) {'id': 'club:$i', 'label': 'Kulüp $i'},
        ],
        'cols': [
          for (var i = 0; i < 3; i++)
            {'id': 'country:$i', 'label': 'Milliyet $i'},
        ],
        'witnesses': [
          for (var i = 0; i < 9; i++) {'id': '$i', 'name': 'Futbolcu $i'},
        ],
        'hints': <String, dynamic>{},
        'pending': null,
        'hintMenu': {
          'version': 2,
          'board': 'run_grid_4',
          'items': const [],
          'suggested': const [null, null],
          'ads': const {'allowed': true, 'remaining': 2},
          'assisted': false,
        },
      },
    };
  }
}

class _TestBotWire extends EnergyService {
  _TestBotWire({this.finished = false});

  bool finished;

  @override
  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> input = const {},
  ]) async {
    final mode = input['mode'] as String? ?? 'bot_loto';
    final now = DateTime.now().millisecondsSinceEpoch;
    return {
      'legacy': false,
      'availability': true,
      'version': 'v',
      'session': {
        'id': 'run_bot_4',
        'version': 'v',
        'mode': mode,
        'revision': 0,
        'finished': finished,
        'completed': finished,
        if (finished) 'winner': 1,
        'turn': 'user',
        'botAt': now + 5000,
        'assisted': false,
        'paused': false,
        'userScore': finished ? 7 : 2,
        'botScore': finished ? 4 : 1,
        'serverNow': now,
        'hints': <String, dynamic>{},
        'hintMenu': {
          'version': 2,
          'board': 'run_bot_4',
          'items': const [],
          'suggested': const [null, null],
          'ads': const {'allowed': false, 'remaining': 0},
          'assisted': false,
        },
        'index': 0,
        'botIndex': 2,
        'deadline': now + 12000,
        'pausesLeft': 2,
        'pauses': 2,
        'seconds': 12,
        'current': {'id': '7', 'name': 'Hakan Şükür'},
        'placements': <String, dynamic>{},
        'criteria': [
          for (var i = 0; i < 16; i++)
            {'id': 'club:$i', 'label': 'Kulüp $i'},
        ],
      },
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DataIssueReportContext unit tests', () {
    test('buildSubject clamps empty, short, normal, and >80 char titles to 4..80', () {
      const emptyCtx = DataIssueReportContext(
        modeId: 'm1',
        modeTitle: '   ',
        summary: 'Özet',
      );
      expect(emptyCtx.buildSubject(), 'Hatalı veri bildirimi');
      expect(emptyCtx.buildSubject().length, inInclusiveRange(4, 80));

      const normalCtx = DataIssueReportContext(
        modeId: 'solo_grid_classic',
        modeTitle: 'Klasik Grid',
        summary: 'Galatasaray × Türkiye',
      );
      expect(normalCtx.buildSubject(), 'Hatalı veri · Klasik Grid');
      expect(normalCtx.buildSubject().length, inInclusiveRange(4, 80));

      final longTitle = 'A' * 120;
      final longCtx = DataIssueReportContext(
        modeId: 'solo_grid_classic',
        modeTitle: longTitle,
        summary: 'Özet',
      );
      final subject = longCtx.buildSubject();
      expect(subject.characters.length, inInclusiveRange(4, 80));
    });

    test('buildMessage includes context fields and clamps to 10..2000 chars', () {
      const ctx = DataIssueReportContext(
        modeId: 'solo_grid_classic',
        modeTitle: 'Klasik Grid',
        summary: 'Satır: Galatasaray | Sütun: Brezilya',
        details: 'Hücre 4',
      );
      final msg = ctx.buildMessage(
        DataIssueReason.missingPlayer,
        note: 'Alex de Souza kabul edilmedi',
      );
      expect(msg, contains('Neden: Doğru oyuncu kabul edilmedi'));
      expect(msg, contains('Mod: Klasik Grid (solo_grid_classic)'));
      expect(msg, contains('Bağlam: Satır: Galatasaray | Sütun: Brezilya'));
      expect(msg, contains('Detay: Hücre 4'));
      expect(msg, contains('Not: Alex de Souza kabul edilmedi'));
      expect(msg.characters.length, inInclusiveRange(10, 2000));

      const minCtx = DataIssueReportContext(
        modeId: '',
        modeTitle: '',
        summary: '',
      );
      final minMsg = minCtx.buildMessage(DataIssueReason.other);
      expect(minMsg.characters.length, inInclusiveRange(10, 2000));

      final hugeMsg = ctx.buildMessage(
        DataIssueReason.wrongClub,
        note: 'x' * 2500,
      );
      expect(hugeMsg.characters.length, 2000);
    });

    test('cleanModeId trims and clamps to <= 64 chars', () {
      final ctx = DataIssueReportContext(
        modeId: '   ${'m' * 80}   ',
        modeTitle: 'Mod',
        summary: 'Özet',
      );
      expect(ctx.cleanModeId().characters.length, 64);
      expect(ctx.cleanModeId(), 'm' * 64);
    });
  });

  group('DataIssueReportButton & BottomSheet widget tests', () {
    testWidgets(
      'icon button opens sheet with context, reason switch + note submits & shows SnackBar',
      (t) async {
        CommunityRequestCategory? sentCategory;
        String? sentSubject;
        String? sentMessage;
        String? sentContextTag;
        String? sentModeId;

        Future<CommunitySubmitResult> mockSubmit({
          required CommunityRequestCategory category,
          required String subject,
          required String message,
          String contextTag = '',
          String modeId = '',
        }) async {
          sentCategory = category;
          sentSubject = subject;
          sentMessage = message;
          sentContextTag = contextTag;
          sentModeId = modeId;
          return CommunitySubmitResult(
            submission: CommunityRequest(
              submissionId: 'sub_1',
              category: category,
              subject: subject,
              message: message,
              contextTag: contextTag,
              modeId: modeId,
              status: CommunityRequestStatus.open,
              createdAt: 1,
              updatedAt: 1,
            ),
          );
        }

        const ctx = DataIssueReportContext(
          modeId: 'solo_grid_classic',
          modeTitle: 'Klasik Grid',
          summary: 'Galatasaray × Brezilya',
          details: 'Seçili hücre: 2',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: Scaffold(
              body: Center(
                child: DataIssueReportButton.icon(
                  reportContext: ctx,
                  submitter: mockSubmit,
                ),
              ),
            ),
          ),
        );

        await t.tap(find.byKey(const ValueKey('data-issue-report-btn')));
        await t.pumpAndSettle();

        expect(find.text('Hatalı Veri Bildir'), findsOneWidget);
        expect(find.text('Klasik Grid'), findsOneWidget);
        expect(find.text('Galatasaray × Brezilya'), findsOneWidget);
        for (final reason in DataIssueReason.values) {
          expect(find.text(reason.label), findsOneWidget);
        }

        await t.tap(find.text(DataIssueReason.wrongClub.label));
        await t.pump();
        await t.enterText(
          find.byKey(const ValueKey('data-issue-note-field')),
          'Hagi kulüp bilgisi eksik',
        );
        await t.pump();

        await t.ensureVisible(
          find.byKey(const ValueKey('data-issue-submit-btn')),
        );
        await t.tap(find.byKey(const ValueKey('data-issue-submit-btn')));
        await t.pumpAndSettle();

        expect(sentCategory, CommunityRequestCategory.bugReport);
        expect(sentContextTag, 'data_issue');
        expect(sentModeId, 'solo_grid_classic');
        expect(sentSubject, 'Hatalı veri · Klasik Grid');
        expect(sentMessage, contains(DataIssueReason.wrongClub.label));
        expect(sentMessage, contains('Galatasaray × Brezilya'));
        expect(sentMessage, contains('Hagi kulüp bilgisi eksik'));

        expect(find.text('Hatalı Veri Bildir'), findsNothing);
        expect(
          find.text('Hatalı veri bildirimin alındı. İncelenecek!'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'pill button opens sheet and maps rate-limit & auth errors cleanly',
      (t) async {
        var throwAuth = false;

        Future<CommunitySubmitResult> failingSubmit({
          required CommunityRequestCategory category,
          required String subject,
          required String message,
          String contextTag = '',
          String modeId = '',
        }) async {
          if (throwAuth) {
            throw StateError('Topluluk Merkezi için oturum açılmış profil gerekli.');
          }
          throw FirebaseFunctionsException(
            code: 'resource-exhausted',
            message: 'rate limit',
          );
        }

        const ctx = DataIssueReportContext(
          modeId: 'bot_loto',
          modeTitle: 'Loto',
          summary: 'Sıra: 3 / 16 · Arda Turan',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.light,
            home: Scaffold(
              body: Center(
                child: DataIssueReportButton.pill(
                  reportContext: ctx,
                  submitter: failingSubmit,
                ),
              ),
            ),
          ),
        );

        await t.tap(find.byKey(const ValueKey('data-issue-report-pill')));
        await t.pumpAndSettle();

        await t.ensureVisible(
          find.byKey(const ValueKey('data-issue-submit-btn')),
        );
        await t.tap(find.byKey(const ValueKey('data-issue-submit-btn')));
        await t.pumpAndSettle();

        expect(find.text('Hatalı Veri Bildir'), findsOneWidget);
        expect(
          find.text('Çok sık bildirim gönderildi. Bir süre sonra tekrar dene.'),
          findsOneWidget,
        );

        throwAuth = true;
        await t.ensureVisible(
          find.byKey(const ValueKey('data-issue-submit-btn')),
        );
        await t.tap(find.byKey(const ValueKey('data-issue-submit-btn')));
        await t.pumpAndSettle();

        expect(find.text('Hatalı Veri Bildir'), findsOneWidget);
        expect(
          find.text('Bildirim göndermek için oturum açmış olman gerekir.'),
          findsOneWidget,
        );
      },
    );

    for (final dark in [true, false]) {
      testWidgets(
        'report button & sheet render without overflow at 320x640 / 2.0x scale (${dark ? 'dark' : 'light'})',
        (t) async {
          t.view.physicalSize = const Size(320, 640);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);

          await t.pumpWidget(
            MaterialApp(
              theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
                child: Scaffold(
                  body: SafeArea(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: const [
                        DataIssueReportButton.icon(
                          reportContext: DataIssueReportContext(
                            modeId: 'pvp_grid_classic',
                            modeTitle: 'Klasik Grid (1v1)',
                            summary: 'Galatasaray × Türkiye · Oda ABCD1234',
                          ),
                        ),
                        DataIssueReportButton.pill(
                          reportContext: DataIssueReportContext(
                            modeId: 'pvp_grid_classic',
                            modeTitle: 'Klasik Grid (1v1)',
                            summary: 'Galatasaray × Türkiye · Oda ABCD1234',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);

          await t.tap(find.byKey(const ValueKey('data-issue-report-btn')));
          await t.pumpAndSettle();
          expect(find.text('Hatalı Veri Bildir'), findsOneWidget);
          expect(t.takeException(), isNull);
        },
      );
    }
  });

  group('Game-feel widget tests', () {
    for (final dark in [true, false]) {
      testWidgets(
        'ArenaTile covers all 7 states, selected reticle & TD badge cleanly (${dark ? 'dark' : 'light'})',
        (t) async {
          t.view.physicalSize = const Size(320, 640);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);

          await t.pumpWidget(
            MaterialApp(
              theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final state in ArenaTileState.values)
                          ArenaTile(
                            state: state,
                            criterion: state == ArenaTileState.selected
                                ? ArenaCriterion(const {
                                    'id': 'coach:171',
                                    'type': 'coach',
                                    'label': 'Fatih Terim',
                                  })
                                : ArenaCriterion(const {
                                    'id': 'country:tr',
                                    'type': 'country',
                                    'label': 'Türkiye',
                                  }),
                            player: state == ArenaTileState.mine ||
                                    state == ArenaTileState.correct
                                ? const {'id': '9', 'name': 'Hakan Şükür'}
                                : null,
                            tag: state == ArenaTileState.mine ? 'SEN' : null,
                            onTap: () {},
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();

          expect(find.text('TD'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(ArenaTile),
              matching: find.byType(CustomPaint),
            ),
            findsWidgets,
          );
          expect(t.takeException(), isNull);
        },
      );

      testWidgets(
        'ArenaGrid, ClubRaceScoreCard (AnimatedSwitcher) & LotoBoardView render at 320x640 / 2.0x without overflow (${dark ? 'dark' : 'light'})',
        (t) async {
          t.view.physicalSize = const Size(320, 640);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);

          final board = LotoBoard(
            difficulty: LotoDifficulty.medium,
            cells: [
              for (var i = 0; i < 16; i++)
                LotoCriterion(
                  cellIndex: i,
                  type: LotoCriterionType
                      .values[i % LotoCriterionType.values.length],
                  label: 'Kriter $i',
                  subtitle: 'Süper Lig',
                  key: 'club:$i',
                ),
            ],
            playerQueue: [for (var i = 1; i <= 16; i++) i],
            validCellsForPlayer: const {},
          );
          const samplePlayer = Player(
            id: 1,
            name: 'Arda Güler',
            countries: ['Türkiye'],
            position: 'MID',
            detailedPosition: 'CAM',
            clubs: [1, 2],
            nationalTeams: [1],
            primaryNationalTeamId: 1,
            aliases: [],
            normalizedName: 'arda guler',
            normalizedAliases: [],
            marketValue: 45,
            peakMarketValue: 45,
            careerGoals: 12,
            careerTimeline: [],
          );

          Widget buildHarness(int myScore) => MaterialApp(
            theme: dark ? OrtakSahaTheme.dark : OrtakSahaTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClubRaceScoreCard(
                        me: ClubRaceSide(name: 'Sen', score: myScore, wrong: 1),
                        rival: const ClubRaceSide(
                          name: 'Rakip',
                          score: 1,
                          wrong: 2,
                        ),
                        maxWrong: 3,
                        secondsLeft: 18,
                        totalSeconds: 30,
                        status: 'SIRA SENDE',
                        myTurn: true,
                      ),
                      const SizedBox(height: 12),
                      ArenaGrid(
                        top: [
                          for (var i = 0; i < 3; i++)
                            Text('C$i', textAlign: TextAlign.center),
                        ],
                        left: [
                          for (var i = 0; i < 3; i++)
                            Text('R$i', textAlign: TextAlign.center),
                        ],
                        cell: (i) => ArenaTile(
                          state: i == 0
                              ? ArenaTileState.selected
                              : ArenaTileState.idle,
                          emptyPlus: i != 0,
                          onTap: () {},
                        ),
                      ),
                      const SizedBox(height: 12),
                      LotoBoardView(
                        board: board,
                        players: const {1: samplePlayer},
                        placements: const {0: 1},
                        onPlace: (_) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          await t.pumpWidget(buildHarness(2));
          await t.pumpAndSettle();
          expect(find.text('SIRA SENDE'), findsOneWidget);
          expect(find.byKey(const ValueKey('loto-cell-0')), findsOneWidget);
          expect(find.byKey(const ValueKey('loto-cell-15')), findsOneWidget);
          expect(find.byType(AnimatedSwitcher), findsWidgets);
          expect(t.takeException(), isNull);

          await t.pumpWidget(buildHarness(5));
          await t.pump(const Duration(milliseconds: 220));
          expect(find.text('5'), findsWidgets);
          expect(t.takeException(), isNull);
        },
      );
    }
  });

  group('Screen integration: SupportedGridPage & SupportedBotPage', () {
    testWidgets(
      'SupportedGridPage shows StadiumBackdrop, header report btn (active) and pill (finished) without overflow at 320x1000 / 1.8x',
      (t) async {
        t.view.physicalSize = const Size(320, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);

        final wire = _TestGridWire(finished: false);
        final service = StorySupportService(
          transport: wire,
          currentUser: () => 'alice',
          useCallable: 'actGridSupport',
          loadCallable: 'getGridSupport',
          watchPlacement: 'grid_support_hint',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: SupportedGridPage(
                mode: 'solo_grid_classic',
                legacy: const SizedBox(),
                service: service,
              ),
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(StadiumBackdrop), findsOneWidget);
        expect(find.byKey(const ValueKey('data-issue-report-btn')), findsOneWidget);
        expect(t.takeException(), isNull);

        await t.tap(find.byKey(const ValueKey('data-issue-report-btn')));
        await t.pumpAndSettle();
        expect(find.text('Hatalı Veri Bildir'), findsOneWidget);
        expect(find.textContaining('Kulüp 0'), findsOneWidget);

        // Close sheet, switch to finished run, and verify summary pill.
        Navigator.of(t.element(find.text('Hatalı Veri Bildir'))).pop();
        await t.pumpAndSettle();

        wire.finished = true;
        await t.tap(find.byTooltip('Yenile'));
        await t.pumpAndSettle();

        final pillFinder = find.byKey(
          const ValueKey('data-issue-report-pill'),
          skipOffstage: false,
        );
        await t.scrollUntilVisible(
          pillFinder.hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 60,
        );
        expect(find.byKey(const ValueKey('data-issue-report-pill')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'SupportedBotPage shows StadiumBackdrop, header report btn without error icon (active) and pill (finished) at 320x1000 / 1.8x',
      (t) async {
        t.view.physicalSize = const Size(320, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);

        final wire = _TestBotWire(finished: false);
        final service = StorySupportService(
          transport: wire,
          currentUser: () => 'alice',
          useCallable: 'actBotSupport',
          loadCallable: 'getBotSupport',
          watchPlacement: 'bot_support_hint',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
              child: SupportedBotPage(
                mode: 'bot_loto',
                legacy: const SizedBox(),
                service: service,
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 50));
        await t.pump();

        expect(find.byType(StadiumBackdrop), findsOneWidget);
        expect(find.byKey(const ValueKey('data-issue-report-btn')), findsOneWidget);
        expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
        expect(t.takeException(), isNull);

        await t.tap(find.byKey(const ValueKey('data-issue-report-btn')));
        await t.pump(const Duration(milliseconds: 300));
        await t.pump();
        expect(find.text('Hatalı Veri Bildir'), findsOneWidget);

        Navigator.of(t.element(find.text('Hatalı Veri Bildir'))).pop();
        await t.pump(const Duration(milliseconds: 300));

        wire.finished = true;
        await t.tap(find.byTooltip('Yenile'));
        await t.pump(const Duration(milliseconds: 50));
        await t.pump();

        final pillFinder = find.byKey(
          const ValueKey('data-issue-report-pill'),
          skipOffstage: false,
        );
        await t.scrollUntilVisible(
          pillFinder.hitTestable(),
          200,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 60,
        );
        expect(find.byKey(const ValueKey('data-issue-report-pill')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'SupportedGridPage renders cleanly on compact 320x640 small phone at default text scale',
      (t) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);

        final wire = _TestGridWire(finished: false);
        final service = StorySupportService(
          transport: wire,
          currentUser: () => 'alice',
          useCallable: 'actGridSupport',
          loadCallable: 'getGridSupport',
          watchPlacement: 'grid_support_hint',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: SupportedGridPage(
              mode: 'solo_grid_classic',
              legacy: const SizedBox(),
              service: service,
            ),
          ),
        );
        await t.pumpAndSettle();

        expect(find.byType(StadiumBackdrop), findsOneWidget);
        expect(find.byKey(const ValueKey('data-issue-report-btn')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'SupportedBotPage renders cleanly on compact 320x640 small phone at default text scale',
      (t) async {
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);

        final wire = _TestBotWire(finished: false);
        final service = StorySupportService(
          transport: wire,
          currentUser: () => 'alice',
          useCallable: 'actBotSupport',
          loadCallable: 'getBotSupport',
          watchPlacement: 'bot_support_hint',
        );

        await t.pumpWidget(
          MaterialApp(
            theme: OrtakSahaTheme.dark,
            home: SupportedBotPage(
              mode: 'bot_loto',
              legacy: const SizedBox(),
              service: service,
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 50));
        await t.pump();

        expect(find.byType(StadiumBackdrop), findsOneWidget);
        expect(find.byKey(const ValueKey('data-issue-report-btn')), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  });
}
