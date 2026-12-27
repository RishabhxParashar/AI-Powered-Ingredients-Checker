import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/product_category.dart';
import '../../../data/models/product_mode.dart';

/// Docked bottom action bar with the primary "Scan Product Back" CTA plus a
/// compact "Paste" shortcut for checking online product ingredient lists.
class ScanCtaBar extends StatelessWidget {
  const ScanCtaBar({
    super.key,
    required this.selectedMode,
    required this.selectedCategory,
    required this.onScanPressed,
    this.onPastePressed,
  });

  final ProductMode selectedMode;
  final ProductCategory selectedCategory;
  final VoidCallback onScanPressed;
  final VoidCallback? onPastePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final isFood = selectedMode == ProductMode.food;
    final buttonColor = isFood ? AppColors.safe : AppColors.secondaryCosmetic;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spaceLg,
        10,
        AppConstants.spaceLg,
        AppConstants.spaceMd,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor.withValues(alpha: 0.98),
        border: Border(
          top: BorderSide(color: colors.cardBorder.withValues(alpha: 0.85)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, size: 14, color: buttonColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: theme.textTheme.bodySmall,
                    children: [
                      const TextSpan(text: 'Active: '),
                      TextSpan(
                        text: '${selectedMode.label} • ${selectedCategory.label}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: AppConstants.animMedium,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppConstants.radiusLg),
                    boxShadow: [
                      BoxShadow(
                        color: buttonColor.withValues(alpha: 0.28),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: buttonColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 54),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppConstants.radiusLg),
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      onScanPressed();
                    },
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.document_scanner_rounded, size: 21),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Scan Product Back',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_forward_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
              if (onPastePressed != null) ...[
                const SizedBox(width: 10),
                Tooltip(
                  message: 'Paste ingredients text',
                  child: Material(
                    color: theme.colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusLg),
                      side: BorderSide(color: colors.cardBorder),
                    ),
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusLg),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onPastePressed!();
                      },
                      child: SizedBox(
                        width: 54,
                        height: 54,
                        child: Icon(
                          Icons.content_paste_rounded,
                          size: 21,
                          color: buttonColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
