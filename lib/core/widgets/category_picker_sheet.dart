import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/product_category.dart';
import '../../data/models/product_mode.dart';
import '../constants/app_constants.dart';
import '../constants/category_catalog.dart';
import '../theme/app_colors.dart';

/// Compact modal sheet for switching the active product category inline
/// (used on Scanner and Edit/Verify screens so wrong-category scans can be
/// corrected without backing out to Home).
class CategoryPickerSheet extends StatelessWidget {
  const CategoryPickerSheet({
    super.key,
    required this.mode,
    required this.selectedCategory,
  });

  final ProductMode mode;
  final ProductCategory selectedCategory;

  static Future<ProductCategory?> show(
    BuildContext context, {
    required ProductMode mode,
    required ProductCategory selectedCategory,
  }) {
    return showModalBottomSheet<ProductCategory>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CategoryPickerSheet(
        mode: mode,
        selectedCategory: selectedCategory,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final categories = CategoryCatalog.forMode(mode);
    final isFood = mode == ProductMode.food;
    final accent = isFood ? colors.safe : colors.cosmeticAccent;
    final accentSoft = isFood ? colors.safeContainer : colors.cosmeticContainer;
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppConstants.radiusXl),
        ),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 6),
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: colors.cardBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spaceLg,
              AppConstants.spaceSm,
              AppConstants.spaceLg,
              AppConstants.spaceSm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Switch ${mode.label} Category',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                AppConstants.spaceMd,
                AppConstants.spaceLg,
                AppConstants.spaceLg + bottomPad,
              ),
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final cat = categories[index];
                final isSelected = cat.id == selectedCategory.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop(cat);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? accentSoft.withValues(
                              alpha: theme.brightness == Brightness.dark
                                  ? 0.55
                                  : 0.72,
                            )
                          : colors.surfaceMuted,
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusMd),
                      border: Border.all(
                        color: isSelected ? accent : colors.cardBorder,
                        width: isSelected ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          cat.icon,
                          size: 20,
                          color: isSelected ? accent : colors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cat.label,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                cat.shortHint,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: accent,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
