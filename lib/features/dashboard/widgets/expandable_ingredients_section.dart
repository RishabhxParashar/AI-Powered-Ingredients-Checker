import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/ingredient_record.dart';
import '../../../data/models/scan_analysis_result.dart';

/// Collapsible full ingredient breakdown grouped into Good, Moderate, and Bad.
/// Unverified/unknown ingredients are intentionally hidden from the UI while
/// handled silently in the background.
class ExpandableIngredientsSection extends StatefulWidget {
  const ExpandableIngredientsSection({
    super.key,
    required this.result,
    required this.onIngredientTap,
  });

  final ScanAnalysisResult result;
  final ValueChanged<ScoredIngredient> onIngredientTap;

  @override
  State<ExpandableIngredientsSection> createState() =>
      _ExpandableIngredientsSectionState();
}

class _ExpandableIngredientsSectionState
    extends State<ExpandableIngredientsSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final verified = widget.result.allIngredients
        .where((i) => i.rating != IngredientRating.unknown)
        .toList();

    if (verified.isEmpty) {
      return const SizedBox.shrink();
    }

    final good =
        verified.where((i) => i.rating == IngredientRating.good).toList();
    final moderate =
        verified.where((i) => i.rating == IngredientRating.moderate).toList();
    final bad =
        verified.where((i) => i.rating == IngredientRating.bad).toList();

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusXl),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppConstants.radiusXl),
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spaceLg),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Full Ingredient List (${verified.length})',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _GroupPill(
                              label: '${good.length} Good',
                              color: colors.safe,
                              bg: colors.safeContainer,
                            ),
                            _GroupPill(
                              label: '${moderate.length} Moderate',
                              color: colors.caution,
                              bg: colors.cautionContainer,
                            ),
                            _GroupPill(
                              label: '${bad.length} Bad',
                              color: colors.avoid,
                              bg: colors.avoidContainer,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _isExpanded ? 0.5 : 0,
                    duration: AppConstants.animFast,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                0,
                AppConstants.spaceLg,
                AppConstants.spaceLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(),
                  if (bad.isNotEmpty)
                    _IngredientGroup(
                      title: 'Bad / Avoid',
                      accent: colors.avoid,
                      items: bad,
                      onTap: widget.onIngredientTap,
                    ),
                  if (moderate.isNotEmpty)
                    _IngredientGroup(
                      title: 'Moderate / Caution',
                      accent: colors.caution,
                      items: moderate,
                      onTap: widget.onIngredientTap,
                    ),
                  if (good.isNotEmpty)
                    _IngredientGroup(
                      title: 'Good',
                      accent: colors.safe,
                      items: good,
                      onTap: widget.onIngredientTap,
                    ),
                ],
              ),
            ),
            crossFadeState: _isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: AppConstants.animMedium,
          ),
        ],
      ),
    );
  }
}

class _GroupPill extends StatelessWidget {
  const _GroupPill({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _IngredientGroup extends StatelessWidget {
  const _IngredientGroup({
    required this.title,
    required this.accent,
    required this.items,
    required this.onTap,
  });

  final String title;
  final Color accent;
  final List<ScoredIngredient> items;
  final ValueChanged<ScoredIngredient> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;

    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(color: accent),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in items)
            InkWell(
              borderRadius: BorderRadius.circular(AppConstants.radiusSm),
              onTap: () => onTap(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: 4,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.displayName,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            item.shortReason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
