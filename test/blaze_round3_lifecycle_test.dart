import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/screens/app_shell.dart';
import 'package:shared_xi/screens/arena_lobby_page.dart';
import 'package:shared_xi/screens/daily_hub_page.dart';
import 'package:shared_xi/screens/games_catalog_page.dart';
import 'package:shared_xi/screens/profile_hub_page.dart';
import 'package:shared_xi/screens/store_page.dart';
import 'package:shared_xi/services/rtdb_client.dart';
import 'package:shared_xi/theme/ortak_saha_theme.dart';

void main() {
  tearDown(RtdbLifecycleGuard.resetForTest);

  testWidgets('AppShell lazily mounts only the active tab on startup', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: OrtakSahaTheme.dark,
        home: const AppShell(observeAuth: false),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArenaLobbyPage), findsOneWidget);
    expect(find.byType(StorePage), findsNothing);
    expect(find.byType(GamesCatalogPage), findsNothing);
    expect(find.byType(DailyHubPage), findsNothing);
    expect(find.byType(ProfileHubPage), findsNothing);
  });

  testWidgets(
    'AppShell pauses RTDB after delay only without active online match and resumes cleanly',
    (tester) async {
      var offlineCalls = 0;
      var onlineCalls = 0;
      RtdbLifecycleGuard.goOfflineOverride = () async => offlineCalls++;
      RtdbLifecycleGuard.goOnlineOverride = () async => onlineCalls++;

      await tester.pumpWidget(
        MaterialApp(
          theme: OrtakSahaTheme.dark,
          home: const AppShell(
            observeAuth: false,
            backgroundOfflineDelay: Duration(seconds: 30),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Background with no active online match -> goes offline after 30s.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 29));
      expect(offlineCalls, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(offlineCalls, 1);

      // Resume -> goes online immediately.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(onlineCalls, 1);

      // Active online match blocks goOffline.
      RtdbLifecycleGuard.enterOnlineMatch();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(seconds: 31));
      expect(offlineCalls, 1);
      RtdbLifecycleGuard.leaveOnlineMatch();

      // Resuming before timer expires cancels goOffline.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 10));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 31));
      expect(offlineCalls, 1);
      expect(onlineCalls, 2);
    },
  );
}
