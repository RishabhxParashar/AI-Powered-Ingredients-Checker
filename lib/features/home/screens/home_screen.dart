import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/paste_ingredients_sheet.dart';
import '../../../core/widgets/purecheck_logo.dart';
import '../../scanner/widgets/edit_verify_sheet.dart';
import '../providers/home_provider.dart';
import '../widgets/category_grid.dart';
import '../widgets/mode_segmented_switch.dart';
import '../widgets/scan_cta_bar.dart';

/// Home screen: branding header with scroll-aware hairline divider, synced
/// theme toggle, compact hero so more categories fit above the fold,
/// Food/Cosmetics switch, non-truncating category grid, and Scan + Paste CTA.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final next = _scrollController.offset > 6;
    if (next != _isScrolled) {
      setState(() => _isScrolled = next);
    }
  }

  Future<void> _openPasteFlow() async {
    final homeProvider = context.read<HomeProvider>();
    final pastedPayload = await PasteIngredientsSheet.show(
      context,
      request: homeProvider.buildScanRequest(),
    );
    if (!mounted || pastedPayload == null) return;

    final verifiedPayload = await EditVerifySheet.show(
      context,
      payload: pastedPayload,
    );
    if (!mounted || verifiedPayload == null) return;

    Navigator.of(context).pushNamed(
      AppRoutes.dashboard,
      arguments: verifiedPayload,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final themeProvider = context.watch<ThemeProvider>();
    final homeProvider = context.watch<HomeProvider>();

    final isDark = themeProvider.isDarkEffective(context);
    final selectedMode = homeProvider.selectedMode;
    final categories = homeProvider.availableCategories;
    final selectedCategory = homeProvider.selectedCategory;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          // Top bar with scroll-aware divider so cards never clip harshly.
          AnimatedContainer(
            duration: AppConstants.animFast,
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spaceLg,
              AppConstants.spaceSm + 2,
              AppConstants.spaceLg,
              AppConstants.spaceSm + 2,
            ),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              border: Border(
                bottom: BorderSide(
                  color: _isScrolled ? colors.cardBorder : Colors.transparent,
                ),
              ),
            ),
            child: Row(
              children: [
                const PureCheckLogo(),
                const Spacer(),
                Tooltip(
                  message:
                      isDark ? 'Switch to Light mode' : 'Switch to Dark mode',
                  child: Material(
                    color: theme.colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: colors.cardBorder),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () =>
                          themeProvider.toggleTheme(currentlyDark: isDark),
                      child: SizedBox(
                        width: 42,
                        height: 42,
                        child: AnimatedSwitcher(
                          duration: AppConstants.animFast,
                          transitionBuilder: (child, anim) =>
                              ScaleTransition(scale: anim, child: child),
                          child: Icon(
                            isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            key: ValueKey(isDark),
                            size: 20,
                            color: isDark
                                ? colors.caution
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable content area.
          Expanded(
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                AppConstants.spaceMd,
                AppConstants.spaceLg,
                AppConstants.spaceLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Know what’s inside\nbefore you buy.',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                  Text(
                    'Pick a mode and product category so our offline AI applies the right safety rules.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppConstants.spaceXl),

                  // Prominent Food / Cosmetics segmented switch.
                  ModeSegmentedSwitch(
                    selectedMode: selectedMode,
                    onChanged: homeProvider.setMode,
                  ),
                  const SizedBox(height: AppConstants.spaceMd),

                  // Compact semantic rating legend placed where users actually see it.
                  const _CompactRatingLegend(),
                  const SizedBox(height: AppConstants.spaceMd),

                  // Dynamic category header.
                  Row(
                    children: [
                      Text(
                        'Select Category',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceMuted,
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusPill),
                        ),
                        child: Text(
                          '${categories.length} categories',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppConstants.spaceSm + 2),

                  // Dynamic non-truncating category card grid.
                  CategoryGrid(
                    mode: selectedMode,
                    categories: categories,
                    selectedCategory: selectedCategory,
                    onSelect: homeProvider.selectCategory,
                  ),
                ],
              ),
            ),
          ),

          // Primary CTA + Paste shortcut docked comfortably for thumb reach.
          ScanCtaBar(
            selectedMode: selectedMode,
            selectedCategory: selectedCategory,
            onPastePressed: _openPasteFlow,
            onScanPressed: () {
              final request = homeProvider.buildScanRequest();
              Navigator.of(context).pushNamed(
                AppRoutes.scanner,
                arguments: request,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompactRatingLegend extends StatelessWidget {
  const _CompactRatingLegend();

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      alignment: WrapAlignment.start,
      children: [
        _LegendItem(color: colors.safe, label: 'Safe 70–100'),
        _LegendItem(color: colors.caution, label: 'Moderate 50–69'),
        _LegendItem(color: colors.avoid, label: 'Avoid <50'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: context.pureCheckColors.textSecondary,
              ),
        ),
      ],
    );
  }
}
