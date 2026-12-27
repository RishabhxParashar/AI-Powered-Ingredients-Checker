import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/product_category.dart';
import '../../../data/models/product_mode.dart';

/// Responsive 2-column selectable category card grid that animates cleanly
/// when the user switches between Food and Cosmetics modes.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.mode,
    required this.categories,
    required this.selectedCategory,
    required this.onSelect,
  });

  final ProductMode mode;
  final List<ProductCategory> categories;
  final ProductCategory selectedCategory;
  final ValueChanged<ProductCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppConstants.animMedium,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: GridView.builder(
        key: ValueKey(mode),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: categories.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: AppConstants.spaceMd,
          crossAxisSpacing: AppConstants.spaceMd,
          mainAxisExtent: 124,
        ),
        itemBuilder: (context, index) {
          final category = categories[index];
          final isSelected = category == selectedCategory;
          return _CategoryCard(
            category: category,
            isSelected: isSelected,
            onTap: () {
              HapticFeedback.selectionClick();
              onSelect(category);
            },
          );
        },
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  final ProductCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    final theme = Theme.of(context);
    final isFood = category.mode == ProductMode.food;
    final accent = isFood ? colors.safe : colors.cosmeticAccent;
    final accentSoft = isFood ? colors.safeContainer : colors.cosmeticContainer;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '${category.label}. ${category.shortHint}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppConstants.radiusLg),
          child: AnimatedContainer(
            duration: AppConstants.animFast,
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isSelected
                  ? accentSoft.withValues(alpha: theme.brightness == Brightness.dark ? 0.65 : 0.72)
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(AppConstants.radiusLg),
              border: Border.all(
                color: isSelected ? accent : colors.cardBorder,
                width: isSelected ? 1.6 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.14),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: colors.shadowColor,
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: isSelected ? accent : colors.surfaceMuted,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        category.icon,
                        size: 18,
                        color: isSelected ? Colors.white : accent,
                      ),
                    ),
                    const Spacer(),
                    AnimatedScale(
                      scale: isSelected ? 1 : 0.5,
                      duration: AppConstants.animFast,
                      child: AnimatedOpacity(
                        opacity: isSelected ? 1 : 0,
                        duration: AppConstants.animFast,
                        child: Icon(
                          Icons.check_circle_rounded,
                          size: 19,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      category.shortHint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.2,
                        height: 1.2,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
