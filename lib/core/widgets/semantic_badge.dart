import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../theme/app_colors.dart';

/// Semantic rating tiers reused across scanner, dashboard, and history views.
enum SafetyLevel {
  safe,
  caution,
  avoid,
}

/// Soft pill badge rendering Safe (#10B981), Caution (#F59E0B), or Avoid (#EF4444).
class SemanticBadge extends StatelessWidget {
  const SemanticBadge({
    super.key,
    required this.level,
    required this.label,
    this.icon,
  });

  final SafetyLevel level;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    final (Color fg, Color bg, IconData defaultIcon) = switch (level) {
      SafetyLevel.safe => (
          colors.safe,
          colors.safeContainer,
          Icons.check_circle_rounded,
        ),
      SafetyLevel.caution => (
          colors.caution,
          colors.cautionContainer,
          Icons.warning_amber_rounded,
        ),
      SafetyLevel.avoid => (
          colors.avoid,
          colors.avoidContainer,
          Icons.cancel_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spaceMd,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon ?? defaultIcon, size: 15, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}
