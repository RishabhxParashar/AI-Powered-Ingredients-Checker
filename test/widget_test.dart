import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:purecheck/app.dart';
import 'package:purecheck/core/constants/app_constants.dart';
import 'package:purecheck/data/repositories/preferences_repository.dart';

void main() {
  testWidgets('PureCheck switches modes, updates categories, and opens scanner',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      AppConstants.prefOnboardingCompleted: true,
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(PureCheckApp(preferences: PreferencesRepository(prefs)));
    await tester.pumpAndSettle();

    // Verify branding and default Food categories render.
    expect(find.text('PureCheck'), findsOneWidget);
    expect(find.text('Snacks & Chips'), findsOneWidget);
    expect(find.text('Baby Food'), findsOneWidget);

    // Switch to Cosmetics mode and verify categories update dynamically.
    await tester.tap(find.text('Cosmetics'));
    await tester.pumpAndSettle();
    expect(find.text('Skincare'), findsOneWidget);
    expect(find.text('Sunscreen'), findsOneWidget);

    // Ensure Sunscreen is visible on compact viewports, select it, and navigate.
    await tester.ensureVisible(find.text('Sunscreen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sunscreen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan Product Back'));
    // Camera plugin channel does not resolve in headless widget tests, so pump
    // past the route transition rather than pumpAndSettle on the loading spinner.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // ScannerScreen renders mode & category badge and controls.
    expect(find.text('Cosmetics • Sunscreen'), findsOneWidget);
    expect(find.text('Gallery'), findsOneWidget);
    expect(find.text('Flash'), findsOneWidget);

    // Return home and verify Light/Dark mode toggle works.
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to Dark mode'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Switch to Light mode'), findsOneWidget);
  });
}
