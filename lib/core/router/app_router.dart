import 'package:material_ui/material_ui.dart';

import '../../data/models/parsed_scan_payload.dart';
import '../../data/models/scan_analysis_result.dart';
import '../../data/models/scan_request.dart';
import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/home/screens/main_shell_screen.dart';
import '../../features/onboarding/screens/onboarding_screen.dart';
import '../../features/scanner/screens/scanner_screen.dart';

/// Named route paths for PureCheck.
class AppRoutes {
  const AppRoutes._();

  static const String home = '/';
  static const String onboarding = '/onboarding';
  static const String scanner = '/scanner';
  static const String dashboard = '/dashboard';
}

class AppRouter {
  const AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.home:
        final tabArg = settings.arguments;
        final initialTab = tabArg is int ? tabArg : 0;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => MainShellScreen(initialTabIndex: initialTab),
        );
      case AppRoutes.onboarding:
        final isReplay = settings.arguments is bool
            ? settings.arguments as bool
            : false;
        return MaterialPageRoute<bool>(
          settings: settings,
          builder: (_) => OnboardingScreen(isReplay: isReplay),
        );
      case AppRoutes.scanner:
        final args = settings.arguments;
        if (args is! ScanRequest) {
          return _errorRoute('Scanner requires a product mode and category.');
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => ScannerScreen(request: args),
        );
      case AppRoutes.dashboard:
        final args = settings.arguments;
        if (args is ScanAnalysisResult) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => DashboardScreen(existingResult: args),
          );
        }
        if (args is ParsedScanPayload) {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => DashboardScreen(payload: args),
          );
        }
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const DashboardScreen(),
        );
      default:
        return _errorRoute('Route not found: ${settings.name}');
    }
  }

  static Route<void> _errorRoute(String message) {
    return MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('PureCheck')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ),
    );
  }
}
