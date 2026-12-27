import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/semantic_badge.dart';
import '../../../data/models/ingredient_record.dart';
import '../../../data/models/scan_analysis_result.dart';

/// Clean bottom sheet showing what an ingredient is, why it matters for the
/// active category, its match source/confidence, and a subtle accuracy flag CTA.
class IngredientDetailSheet extends StatelessWidget {
  const IngredientDetailSheet({
    super.key,
    required this.ingredient,
    required this.categoryLabel,
    required this.onFlagPressed,
  });

  final ScoredIngredient ingredient;
  final String categoryLabel;
  final VoidCallback onFlagPressed;

  static Future<void> show(
    BuildContext context, {
    required ScoredIngredient ingredient,
    required String categoryLabel,
    required VoidCallback onFlagPressed,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => IngredientDetailSheet(
        ingredient: ingredient,
        categoryLabel: categoryLabel,
        onFlagPressed: onFlagPressed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final safetyLevel = ingredient.rating.toSafetyLevel();
    final confidencePct = (ingredient.confidence * 100).round();

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppConstants.radiusXl),
        ),
        border: Border.all(color: colors.cardBorder),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spaceLg,
            AppConstants.spaceSm,
            AppConstants.spaceLg,
            AppConstants.spaceLg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar.
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppConstants.spaceLg),
                  decoration: BoxDecoration(
                    color: colors.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ingredient.displayName,
                          style: theme.textTheme.headlineSmall,
                        ),
                        if (ingredient.originalText.toLowerCase() !=
                            ingredient.displayName.toLowerCase()) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Read from label as: "${ingredient.originalText}"',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (safetyLevel != null)
                    SemanticBadge(
                      level: safetyLevel,
                      label: ingredient.rating.label,
                    ),
                ],
              ),
              const SizedBox(height: AppConstants.spaceLg),

              // Explanation card.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppConstants.spaceLg),
                decoration: BoxDecoration(
                  color: colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'What it is',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ingredient.shortReason,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: AppConstants.spaceMd),
                    Text(
                      'Why it matters for $categoryLabel',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ingredient.categoryNote ??
                          _defaultCategoryExplanation(
                            ingredient.rating,
                            categoryLabel,
                          ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppConstants.spaceMd),

              // Match metadata & concern tags (abstracts internal learning/ML).
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (ingredient.matchSource == MatchSource.exactDictionary ||
                      ingredient.matchSource == MatchSource.fuzzyDictionary)
                    _MetaChip(
                      icon: Icons.verified_outlined,
                      label: '${ingredient.matchSource.label} • $confidencePct%',
                    ),
                  if (ingredient.categoryMultiplier != 1.0)
                    _MetaChip(
                      icon: Icons.tune_rounded,
                      label:
                          'Category weight ×${ingredient.categoryMultiplier.toStringAsFixed(2)}',
                    ),
                  for (final tag in ingredient.concerns)
                    _MetaChip(
                      icon: Icons.label_outline_rounded,
                      label: tag.replaceAll('_', ' '),
                    ),
                ],
              ),
              const SizedBox(height: AppConstants.spaceLg),

              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onFlagPressed();
                    },
                    icon: Icon(
                      Icons.flag_outlined,
                      size: 17,
                      color: colors.textSecondary,
                    ),
                    label: Text(
                      'Wrong ingredient?',
                      style: TextStyle(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(110, 46),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Got it'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _defaultCategoryExplanation(
    IngredientRating rating,
    String categoryLabel,
  ) {
    return switch (rating) {
      IngredientRating.good =>
        'Adds beneficial or gentle value for $categoryLabel products.',
      IngredientRating.moderate =>
        'Standard baseline weight applied for $categoryLabel — fine in modest amounts.',
      IngredientRating.bad =>
        'Strongly lowers the Safety Score under $categoryLabel guidelines.',
      IngredientRating.unknown =>
        'Scored neutrally until verified by a future local ML model update.',
    };
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.textSecondary),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                ),
          ),
        ],
      ),
    );
  }
}
