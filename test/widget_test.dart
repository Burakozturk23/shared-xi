import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_xi/screens/welcome_page.dart';
import 'package:shared_xi/theme/app_theme.dart';
import 'package:shared_xi/widgets/matchday_bottom_nav.dart';

void main() {
  testWidgets(
    'Arena shell exposes 5 tabs, daily games and mode catalog without cloud or database',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const WelcomePage(observeAuth: false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('LINKBALL'), findsOneWidget);
      expect(find.text('ARENA'), findsWidgets);
      expect(find.text('SAHAYA ÇIK'), findsOneWidget);
      expect(find.byType(MatchdayBottomNav), findsOneWidget);
      expect(find.byKey(const ValueKey('arena-canopy-bar')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('arena-season-canopy-pill')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('arena-daily-streak-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('arena-missions-crate-card')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('match-crate-shelf')),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('arena')),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('match-crate-shelf')), findsOneWidget);

      await tester.tap(find.text('Günlük').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Günün Futbolcusu'),
        200,
        scrollable: find.descendant(
          of: find.byKey(const PageStorageKey('daily')),
          matching: find.byType(Scrollable),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Günün Futbolcusu'), findsOneWidget);
      expect(find.text('Günün Maçları'), findsOneWidget);

      await tester.tap(find.text('Modlar').last);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      // Allow staggered WarmUp waves from GamesCatalogPage to settle cleanly.
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    },
  );
}
