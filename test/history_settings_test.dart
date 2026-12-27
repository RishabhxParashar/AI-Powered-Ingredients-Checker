import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:purecheck/core/theme/app_theme.dart';
import 'package:purecheck/core/theme/theme_provider.dart';
import 'package:purecheck/core/widgets/semantic_badge.dart';
import 'package:purecheck/data/database/ingredient_seed_data.dart';
import 'package:purecheck/data/models/accuracy_flag.dart';
import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/models/scan_analysis_result.dart';
import 'package:purecheck/data/repositories/preferences_repository.dart';
import 'package:purecheck/data/services/pipeline_interfaces.dart';
import 'package:purecheck/features/history/providers/history_provider.dart';
import 'package:purecheck/features/history/screens/history_screen.dart';
import 'package:purecheck/features/settings/providers/personal_avoid_provider.dart';
import 'package:purecheck/features/settings/screens/settings_screen.dart';

class _InMemoryLookup implements IngredientLookupSource {
  @override
  Future<List<IngredientRecord>> getIngredientsByType(ProductMode type) async =>
      const [];

  @override
  Future<int> getIngredientCount() async => IngredientSeedData.all.length;
}

class _InMemoryHistoryRepo implements LocalHistoryRepository {
  _InMemoryHistoryRepo(List<ScanAnalysisResult> seed) : items = List.from(seed);

  final List<ScanAnalysisResult> items;

  @override
  Future<int> saveScan(ScanAnalysisResult result) async {
    final nextId = (items.length) + 1;
    items.add(result.copyWith(id: nextId));
    return nextId;
  }

  @override
  Future<void> updateProductName(int scanId, String productName) async {}

  @override
  Future<List<ScanAnalysisResult>> fetchAllScans() async =>
      List<ScanAnalysisResult>.from(items);

  @override
  Future<void> deleteScan(int scanId) async {
    items.removeWhere((e) => e.id == scanId);
  }

  @override
  Future<void> clearAllScans() async => items.clear();

  @override
  Future<int> saveAccuracyFlag(AccuracyFlag flag) async => 1;
}

void main() {
  setUpAll(() {
    IngredientSeedData.loadFromJsonString(
      File(IngredientSeedData.assetPath).readAsStringSync(),
    );
  });

  final sampleFood = ScanAnalysisResult(
    id: 1,
    productName: 'Oat Granola',
    mode: ProductMode.food,
    categoryId: 'food_snacks_chips',
    categoryLabel: 'Snacks & Chips',
    safetyScore: 88,
    grade: 'B',
    verdict: SafetyLevel.safe,
    rawText: 'Whole Oats',
    allIngredients: const [],
    topGoodIngredients: const [],
    topBadIngredients: const [],
    moderateIngredients: const [],
    unknownIngredients: const [],
    timestamp: DateTime(2026, 12, 24, 10, 30),
  );

  final sampleCosmetic = ScanAnalysisResult(
    id: 2,
    productName: 'Harsh Wash',
    mode: ProductMode.cosmetic,
    categoryId: 'cosmetic_haircare_shampoo',
    categoryLabel: 'Haircare / Shampoo',
    safetyScore: 39,
    grade: 'E',
    verdict: SafetyLevel.avoid,
    rawText: 'SLS, Fragrance',
    allIngredients: const [],
    topGoodIngredients: const [],
    topBadIngredients: const [],
    moderateIngredients: const [],
    unknownIngredients: const [],
    timestamp: DateTime(2026, 12, 25, 11, 0),
  );

  testWidgets('HistoryScreen filters, searches, and clears history',
      (tester) async {
    final repo = _InMemoryHistoryRepo([sampleFood, sampleCosmetic]);
    final provider = HistoryProvider(repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<HistoryProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Oat Granola'), findsOneWidget);
    expect(find.text('Harsh Wash'), findsOneWidget);

    // Filter by Cosmetics.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cosmetics'));
    await tester.pumpAndSettle();
    expect(find.text('Oat Granola'), findsNothing);
    expect(find.text('Harsh Wash'), findsOneWidget);

    // Reset back to All and search.
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Granola');
    await tester.pumpAndSettle();
    expect(find.text('Oat Granola'), findsOneWidget);
    expect(find.text('Harsh Wash'), findsNothing);

    // Clear search and test swipe-to-delete + Undo restore.
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Oat Granola'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Oat Granola'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Oat Granola'), findsOneWidget);

    // Clear All History confirmation.
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    expect(find.text('No Scans Yet'), findsOneWidget);
  });

  testWidgets(
      'SettingsScreen toggles Personal Avoid, shows DB count & disclaimer',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesRepository(await SharedPreferences.getInstance());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<IngredientLookupSource>.value(value: _InMemoryLookup()),
          ChangeNotifierProvider<ThemeProvider>(
            create: (_) => ThemeProvider(prefs),
          ),
          ChangeNotifierProvider<PersonalAvoidProvider>(
            create: (_) => PersonalAvoidProvider(prefs),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify theme segmented button + expand Diagnostics to inspect DB count.
    expect(find.text('System'), findsOneWidget);
    await tester.ensureVisible(find.text('Engine & Diagnostics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Engine & Diagnostics'));
    await tester.pumpAndSettle();
    expect(
      find.text('Database v1.0 • ${IngredientSeedData.all.length} ingredients stored offline'),
      findsOneWidget,
    );

    // Toggle Peanuts sensitivity.
    await tester.ensureVisible(find.text('Peanuts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Peanuts'));
    await tester.pumpAndSettle();
    expect(find.text('1 active'), findsOneWidget);

    // Open Medical & Nutritional Disclaimer modal.
    await tester.ensureVisible(find.text('Medical & Nutritional Disclaimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medical & Nutritional Disclaimer'));
    await tester.pumpAndSettle();
    expect(find.text('I Understand'), findsOneWidget);
  });
}
