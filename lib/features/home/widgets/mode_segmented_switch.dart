import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/product_mode.dart';

/// Smooth animated segmented toggle switching between Food and Cosmetics modes.
class ModeSegmentedSwitch extends StatelessWidget {
  const ModeSegmentedSwitch({
    super.key,
    required this.selectedMode,
    required this.onChanged,
  });

  final ProductMode selectedMode;
  final ValueChanged<ProductMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    final theme = Theme.of(context);
    final isFood = selectedMode == ProductMode.food;
    final activeColor = isFood ? colors.safe : colors.cosmeticAccent;

    return Container(
      height: 58,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppConstants.radiusXl),
        border: Border.all(color: colors.cardBorder, width: 1),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pillWidth = constraints.maxWidth / 2;
          return Stack(
            children: [
              // Animated sliding pill indicator.
              AnimatedAlign(
                duration: AppConstants.animMedium,
                curve: Curves.easeOutCubic,
                alignment:
                    isFood ? Alignment.centerLeft : Alignment.centerRight,
                child: AnimatedContainer(
                  duration: AppConstants.animMedium,
                  curve: Curves.easeOutCubic,
                  width: pillWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppConstants.radiusLg),
                    border: Border.all(
                      color: activeColor.withValues(alpha: 0.32),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: activeColor.withValues(alpha: 0.14),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: _ModeOption(
                      label: ProductMode.food.label,
                      icon: Icons.restaurant_rounded,
                      isSelected: isFood,
                      activeColor: colors.safe,
                      onTap: () {
                        if (!isFood) {
                          HapticFeedback.selectionClick();
                          onChanged(ProductMode.food);
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: _ModeOption(
                      label: ProductMode.cosmetic.label,
                      icon: Icons.spa_rounded,
                      isSelected: !isFood,
                      activeColor: colors.cosmeticAccent,
                      onTap: () {
                        if (isFood) {
                          HapticFeedback.selectionClick();
                          onChanged(ProductMode.cosmetic);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final secondaryColor = context.pureCheckColors.textSecondary;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label mode',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: AppConstants.animFast,
                child: Icon(
                  icon,
                  key: ValueKey('$label-$isSelected'),
                  size: 19,
                  color: isSelected ? activeColor : secondaryColor,
                ),
              ),
              const SizedBox(width: AppConstants.spaceSm),
              AnimatedDefaultTextStyle(
                duration: AppConstants.animFast,
                style: textTheme.titleSmall!.copyWith(
                  color: isSelected ? activeColor : secondaryColor,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
