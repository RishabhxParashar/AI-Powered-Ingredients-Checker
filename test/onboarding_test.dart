import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:purecheck/app.dart';
import 'package:purecheck/core/constants/category_catalog.dart';
import 'package:purecheck/core/theme/app_theme.dart';
import 'package:purecheck/core/theme/theme_provider.dart';
import 'package:purecheck/data/models/accuracy_flag.dart';
import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/parsed_scan_payload.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/models/scan_analysis_result.dart';
import 'package:purecheck/data/models/scan_request.dart';
import 'package:purecheck/data/repositories/preferences_repository.dart';
import 'package:purecheck/data/services/pipeline_interfaces.dart';
import 'package:purecheck/features/scanner/widgets/edit_verify_sheet.dart';
import 'package:purecheck/features/settings/providers/personal_avoid_provider.dart';
import 'package:purecheck/features/settings/screens/settings_screen.dart';

class _NoopLookup implements IngredientLookupSource {
  @override
  Future<List<IngredientRecord>> getIngredientsByType(ProductMode type) async =>
      const [];

  @override
  Future<int> getIngredientCount() async => 0;
}

class _NoopHistory implements LocalHistoryRepository {
  @override
  Future<void> clearAllScans() async {}

  @override
  Future<void> deleteScan(int scanId) async {}

  @override
  Future<List<ScanAnalysisResult>> fetchAllScans() async => const [];

  @override
  Future<int> saveAccuracyFlag(AccuracyFlag flag) async => 1;

  @override
  Future<int> saveScan(ScanAnalysisResult result) async => 1;

  @override
  Future<void> updateProductName(int scanId, String productName) async {}
}

void main() {
  group('One-time Onboarding & Walkthrough', () {
    testWidgets('shows welcome intro and 5-step walkthrough on first launch',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = PreferencesRepository(prefs);

      await tester.pumpWidget(
        PureCheckApp(
          preferences: repo,
          lookupSource: _NoopLookup(),
          historyRepository: _NoopHistory(),
        ),
      );
      await tester.pumpAndSettle();

      // Page 0: Intro Welcome screen.
      expect(find.text('Welcome to PureCheck'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('How It Works (5 Steps)'), findsOneWidget);

      // Step through all 5 walkthrough pages.
      await tester.tap(find.text('How It Works (5 Steps)'));
      await tester.pumpAndSettle();
      expect(find.text('STEP 1 OF 5'), findsOneWidget);

      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();
      expect(find.text('STEP 2 OF 5'), findsOneWidget);

      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();
      expect(find.text('STEP 3 OF 5'), findsOneWidget);

      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();
      expect(find.text('STEP 4 OF 5'), findsOneWidget);
      expect(find.text('See Results'), findsOneWidget);

      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();
      expect(find.text('STEP 5 OF 5'), findsOneWidget);
      expect(find.text('Get Started'), findsOneWidget);
      expect(
        find.text('Set up Personal Avoid List (Optional)'),
        findsOneWidget,
      );

      // Complete onboarding -> persists flag and opens Home.
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(repo.loadOnboardingCompleted(), isTrue);
      expect(find.text('Scan Product Back'), findsOneWidget);
    });

    testWidgets('Skip completes onboarding and goes straight to Home',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = PreferencesRepository(prefs);

      await tester.pumpWidget(
        PureCheckApp(
          preferences: repo,
          lookupSource: _NoopLookup(),
          historyRepository: _NoopHistory(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();

      expect(repo.loadOnboardingCompleted(), isTrue);
      expect(find.text('Scan Product Back'), findsOneWidget);
    });

    testWidgets('SettingsScreen offers View App Intro & Walkthrough replay row',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = PreferencesRepository(prefs);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PreferencesRepository>.value(value: repo),
            ChangeNotifierProvider<ThemeProvider>(
              create: (_) => ThemeProvider(repo),
            ),
            ChangeNotifierProvider<PersonalAvoidProvider>(
              create: (_) => PersonalAvoidProvider(repo),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('View App Intro & Walkthrough'), findsOneWidget);
      expect(find.text('Replay the 5-step guide anytime'), findsOneWidget);
    });
  });

  group('EditVerifySheet See Results CTA', () {
    testWidgets('shows See Results instead of Analyze and collapses raw text by default',
        (WidgetTester tester) async {
      final payload = ParsedScanPayload(
        request: ScanRequest(
          mode: ProductMode.food,
          category: CategoryCatalog.findByIdOrDefault(
            ProductMode.food,
            'food_snacks_chips',
          ),
        ),
        rawOcrText: 'Ingredients: Whole Oats, Sugar, Salt',
        extractedBlock: 'Whole Oats, Sugar, Salt',
        ingredients: const ['Whole Oats', 'Sugar', 'Salt'],
        source: ScanSource.camera,
        foundIngredientHeader: true,
      );

      ParsedScanPayload? confirmed;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  confirmed = await EditVerifySheet.show(
                    context,
                    payload: payload,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // Primary button reads "See Results" and never "Analyze".
      expect(find.text('See Results'), findsOneWidget);
      expect(find.textContaining('Analyze'), findsNothing);

      // Raw TextField is tucked behind "Edit text" by default.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Edit text'), findsOneWidget);

      // Tapping "Edit text" expands the editor cleanly.
      await tester.tap(find.text('Edit text'));
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);

      // Tapping "See Results" returns the verified payload.
      await tester.tap(find.text('See Results'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(confirmed, isNotNull);
      expect(confirmed!.ingredients, const ['Whole Oats', 'Sugar', 'Salt']);
    });
  });
}
