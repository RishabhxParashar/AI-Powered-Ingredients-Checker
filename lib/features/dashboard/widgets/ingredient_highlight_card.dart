import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/ingredient_record.dart';
import '../../../data/models/scan_analysis_result.dart';

/// Soft semantic card highlighting a top good, bad, or caution ingredient with
/// a crisp 1-line benefit or warning. Tapping opens its full Detail Bottom Sheet.
class IngredientHighlightCard extends StatelessWidget {
  const IngredientHighlightCard({
    super.key,
    required this.ingredient,
    required this.onTap,
  });

  final ScoredIngredient ingredient;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final isDark = theme.brightness == Brightness.dark;

    final (Color accent, Color softBg, IconData icon) =
        switch (ingredient.rating) {
      IngredientRating.good => (
          colors.safe,
          colors.safeContainer,
          Icons.check_circle_rounded,
        ),
      IngredientRating.moderate => (
          colors.caution,
          colors.cautionContainer,
          Icons.warning_amber_rounded,
        ),
      IngredientRating.bad => (
          colors.avoid,
          colors.avoidContainer,
          Icons.error_rounded,
        ),
      IngredientRating.unknown => (
          colors.textSecondary,
          colors.surfaceMuted,
          Icons.help_outline_rounded,
        ),
    };

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: softBg.withValues(alpha: isDark ? 0.58 : 0.78),
            borderRadius: BorderRadius.circular(AppConstants.radiusLg),
            border: Border.all(color: accent.withValues(alpha: 0.30)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ingredient.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ingredient.shortReason,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.80),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 19,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
