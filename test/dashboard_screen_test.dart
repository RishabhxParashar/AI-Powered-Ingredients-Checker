import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:purecheck/core/constants/app_constants.dart';
import 'package:purecheck/core/theme/app_theme.dart';
import 'package:purecheck/core/widgets/semantic_badge.dart';
import 'package:purecheck/data/models/accuracy_flag.dart';
import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/models/scan_analysis_result.dart';
import 'package:purecheck/data/repositories/preferences_repository.dart';
import 'package:purecheck/data/services/pipeline_interfaces.dart';
import 'package:purecheck/features/dashboard/screens/dashboard_screen.dart';
import 'package:purecheck/features/settings/providers/personal_avoid_provider.dart';

class _MockHistoryRepo implements LocalHistoryRepository {
  final List<AccuracyFlag> flags = [];
  String? lastRenamed;

  @override
  Future<int> saveScan(ScanAnalysisResult result) async => 1;

  @override
  Future<void> updateProductName(int scanId, String productName) async {
    lastRenamed = productName;
  }

  @override
  Future<List<ScanAnalysisResult>> fetchAllScans() async => const [];

  @override
  Future<void> deleteScan(int scanId) async {}

  @override
  Future<void> clearAllScans() async {}

  @override
  Future<int> saveAccuracyFlag(AccuracyFlag flag) async {
    flags.add(flag);
    return flags.length;
  }
}

Future<Widget> _wrapDashboard(
  ScanAnalysisResult result,
  _MockHistoryRepo repo, {
  List<String> personalAvoidIds = const [],
}) async {
  SharedPreferences.setMockInitialValues({
    if (personalAvoidIds.isNotEmpty)
      AppConstants.prefPersonalAvoidIds: personalAvoidIds,
  });
  final prefs = await SharedPreferences.getInstance();
  return MultiProvider(
    providers: [
      Provider<LocalHistoryRepository>.value(value: repo),
      ChangeNotifierProvider<PersonalAvoidProvider>(
        create: (_) => PersonalAvoidProvider(PreferencesRepository(prefs)),
      ),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: DashboardScreen(existingResult: result),
    ),
  );
}

void main() {
  const goodItem = ScoredIngredient(
    originalText: 'Whole Oats',
    displayName: 'Whole Oats',
    rating: IngredientRating.good,
    baseImpact: 8,
    adjustedImpact: 8,
    categoryMultiplier: 1.0,
    shortReason: 'Rich in soluble fiber.',
    concerns: ['fiber'],
    matchSource: MatchSource.exactDictionary,
    confidence: 1.0,
  );

  const badItem = ScoredIngredient(
    originalText: 'INS 211',
    displayName: 'Sodium Benzoate',
    rating: IngredientRating.bad,
    baseImpact: -13,
    adjustedImpact: -13,
    categoryMultiplier: 1.0,
    shortReason: 'Synthetic preservative best avoided.',
    concerns: ['preservative'],
    matchSource: MatchSource.exactDictionary,
    confidence: 1.0,
  );

  const unknownItem = ScoredIngredient(
    originalText: 'MysteryGum',
    displayName: 'MysteryGum',
    rating: IngredientRating.unknown,
    baseImpact: 0,
    adjustedImpact: 0,
    categoryMultiplier: 1.0,
    shortReason: 'Not in local dictionary yet.',
    concerns: [],
    matchSource: MatchSource.fallbackUnknown,
    confidence: 0.0,
  );

  testWidgets('Score >= 70 puts Top Good Ingredients above warnings',
      (tester) async {
    final repo = _MockHistoryRepo();
    final result = ScanAnalysisResult(
      id: 1,
      mode: ProductMode.food,
      categoryId: 'food_snacks_chips',
      categoryLabel: 'Snacks & Chips',
      safetyScore: 84,
      grade: 'B',
      verdict: SafetyLevel.safe,
      rawText: 'Whole Oats, MysteryGum',
      allIngredients: const [goodItem, unknownItem],
      topGoodIngredients: const [goodItem],
      topBadIngredients: const [],
      moderateIngredients: const [],
      unknownIngredients: const [unknownItem],
      timestamp: DateTime(2026, 12, 25),
    );

    await tester.pumpWidget(await _wrapDashboard(result, repo));
    await tester.pumpAndSettle();

    expect(find.text('Safe Choice'), findsOneWidget);
    expect(find.text('1 ingredient analyzed'), findsOneWidget);
    expect(find.text('Unverified'), findsNothing);
    expect(find.text('MysteryGum'), findsNothing);
    expect(find.text('Top Good Ingredients'), findsOneWidget);
    expect(find.text('Top Ingredients to Avoid'), findsNothing);
  });

  testWidgets(
      'Personal Warning Banner renders at top even for high-scoring products',
      (tester) async {
    final repo = _MockHistoryRepo();
    const wheatItem = ScoredIngredient(
      originalText: 'Whole Wheat Flour',
      displayName: 'Whole Wheat Flour',
      rating: IngredientRating.good,
      baseImpact: 7,
      adjustedImpact: 7,
      categoryMultiplier: 1.0,
      shortReason: 'Whole grain base.',
      concerns: ['whole_grain', 'gluten'],
      matchSource: MatchSource.exactDictionary,
      confidence: 1.0,
    );
    final result = ScanAnalysisResult(
      id: 3,
      mode: ProductMode.food,
      categoryId: 'food_biscuits_bakery',
      categoryLabel: 'Biscuits & Bakery',
      safetyScore: 92,
      grade: 'A',
      verdict: SafetyLevel.safe,
      rawText: 'Whole Wheat Flour',
      allIngredients: const [wheatItem],
      topGoodIngredients: const [wheatItem],
      topBadIngredients: const [],
      moderateIngredients: const [],
      unknownIngredients: const [],
      timestamp: DateTime(2026, 12, 25),
    );

    await tester.pumpWidget(
      await _wrapDashboard(
        result,
        repo,
        personalAvoidIds: const ['avoid_food_gluten'],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Personal Alert: Contains Gluten'), findsOneWidget);
    expect(find.text('Safe Choice'), findsOneWidget);
    final bannerY =
        tester.getTopLeft(find.text('Personal Alert: Contains Gluten')).dy;
    final verdictY = tester.getTopLeft(find.text('Safe Choice')).dy;
    expect(bannerY, lessThan(verdictY));
  });

  testWidgets(
      'Score < 70 puts Top Ingredients to Avoid first and saves accuracy flag',
      (tester) async {
    final repo = _MockHistoryRepo();
    final result = ScanAnalysisResult(
      id: 2,
      mode: ProductMode.food,
      categoryId: 'food_baby_food',
      categoryLabel: 'Baby Food',
      safetyScore: 42,
      grade: 'E',
      verdict: SafetyLevel.avoid,
      rawText: 'INS 211, Whole Oats',
      allIngredients: const [badItem, goodItem],
      topGoodIngredients: const [goodItem],
      topBadIngredients: const [badItem],
      moderateIngredients: const [],
      unknownIngredients: const [],
      timestamp: DateTime(2026, 12, 25),
    );

    await tester.pumpWidget(await _wrapDashboard(result, repo));
    await tester.pumpAndSettle();

    expect(find.text('High Risk - Avoid'), findsOneWidget);
    final badY = tester.getTopLeft(find.text('Top Ingredients to Avoid')).dy;
    final goodY = tester.getTopLeft(find.text('Top Good Ingredients')).dy;
    expect(badY, lessThan(goodY));

    // Open Ingredient Detail Sheet from highlighted bad card.
    await tester.tap(find.text('Sodium Benzoate').first);
    await tester.pumpAndSettle();
    expect(find.text('Why it matters for Baby Food'), findsOneWidget);

    // Tap "Wrong ingredient?" and save feedback locally.
    await tester.tap(find.text('Wrong ingredient?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Feedback Locally'));
    await tester.pumpAndSettle();

    expect(repo.flags.length, 1);
    expect(repo.flags.first.ingredientName, 'Sodium Benzoate');
  });
}
