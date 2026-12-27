import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'data/database/database_helper.dart';
import 'data/repositories/preferences_repository.dart';
import 'data/services/continuous_learning_service.dart';
import 'data/services/pipeline_interfaces.dart';
import 'data/services/scoring_engine.dart';
import 'data/services/tflite_classifier_service.dart';
import 'features/history/providers/history_provider.dart';
import 'features/home/providers/home_provider.dart';
import 'features/settings/providers/personal_avoid_provider.dart';

/// Root widget wiring global [Provider] state, offline SQLite + Hybrid Scoring
/// Engine, Personal Avoid List, Light/Dark/System themes, and routing.
class PureCheckApp extends StatelessWidget {
  const PureCheckApp({
    super.key,
    required this.preferences,
    this.lookupSource,
    this.historyRepository,
    this.classifierService,
  });

  final PreferencesRepository preferences;

  /// Optional overrides for tests (default to offline SQLite & neutral stub).
  final IngredientLookupSource? lookupSource;
  final LocalHistoryRepository? historyRepository;
  final LocalClassifierService? classifierService;

  @override
  Widget build(BuildContext context) {
    final effectiveLookup = lookupSource ?? DatabaseHelper.instance;
    final effectiveHistory = historyRepository ?? DatabaseHelper.instance;
    final effectiveClassifier =
        classifierService ?? TfliteClassifierService();
    final learningService = ContinuousLearningService(
      store: effectiveLookup is AdaptiveLearningStore
          ? effectiveLookup as AdaptiveLearningStore
          : null,
    );

    return MultiProvider(
      providers: [
        Provider<PreferencesRepository>.value(value: preferences),
        Provider<IngredientLookupSource>.value(value: effectiveLookup),
        Provider<LocalHistoryRepository>.value(value: effectiveHistory),
        Provider<LocalClassifierService>.value(value: effectiveClassifier),
        Provider<ContinuousLearningService>.value(value: learningService),
        Provider<ScoringEngine>(
          create: (_) => ScoringEngine(
            lookupSource: effectiveLookup,
            classifierService: effectiveClassifier,
            historyRepository: effectiveHistory,
            learningService: learningService,
          ),
        ),
        ChangeNotifierProvider<ThemeProvider>(
          create: (_) => ThemeProvider(preferences),
        ),
        ChangeNotifierProvider<HomeProvider>(
          create: (_) => HomeProvider(preferences),
        ),
        ChangeNotifierProvider<PersonalAvoidProvider>(
          create: (_) => PersonalAvoidProvider(preferences),
        ),
        ChangeNotifierProvider<HistoryProvider>(
          create: (_) => HistoryProvider(effectiveHistory),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: AppConstants.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider.themeMode,
            initialRoute: preferences.loadOnboardingCompleted()
                ? AppRoutes.home
                : AppRoutes.onboarding,
            onGenerateRoute: AppRouter.onGenerateRoute,
          );
        },
      ),
    );
  }
}
