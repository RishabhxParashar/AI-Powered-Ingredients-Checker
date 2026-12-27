import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/semantic_badge.dart';
import '../../../data/models/ingredient_record.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_analysis_result.dart';
import '../providers/history_provider.dart';

/// Complete offline Scan History screen (Part 5):
/// - Search bar + filter chips (All, Food, Cosmetics, Safe, Avoid)
/// - Mini circular score badges + tap to open full Dashboard
/// - Swipe-to-delete with Undo snackbar + "Clear All History" action
/// - Smooth empty states for zero scans or zero filter matches
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HistoryProvider>().loadScans();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmClearAll(HistoryProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All History?'),
        content: const Text(
          'This permanently deletes every saved scan from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pureCheckColors.avoid,
              minimumSize: const Size(96, 42),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    HapticFeedback.lightImpact();
    await provider.clearAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Scan history cleared.')));
  }

  Future<void> _handleDelete(
    HistoryProvider provider,
    ScanAnalysisResult scan,
  ) async {
    HapticFeedback.lightImpact();
    final previousIndex = await provider.deleteScan(scan);
    if (!mounted) return;

    final label = (scan.productName?.isNotEmpty ?? false)
        ? scan.productName!
        : scan.categoryLabel;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted "$label"'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              provider.restoreScan(scan, preferredIndex: previousIndex);
            },
          ),
        ),
      );
  }

  Future<void> _openDashboard(
    HistoryProvider provider,
    ScanAnalysisResult scan,
  ) async {
    HapticFeedback.lightImpact();
    await Navigator.of(context).pushNamed(
      AppRoutes.dashboard,
      arguments: scan,
    );
    if (mounted) {
      await provider.loadScans();
    }
  }

  String _formatDate(DateTime dt, {bool includeSeconds = false}) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday = dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day;

    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final timeStr =
        includeSeconds ? '$hour:$minute:$second $period' : '$hour:$minute $period';

    if (isToday) return 'Today, $timeStr';
    if (isYesterday) return 'Yesterday, $timeStr';
    return '${months[dt.month - 1]} ${dt.day}, $timeStr';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final provider = context.watch<HistoryProvider>();
    final scans = provider.filteredScans;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with optional Clear All button.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spaceLg,
              AppConstants.spaceMd,
              AppConstants.spaceSm,
              AppConstants.spaceXs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Scan History', style: theme.textTheme.headlineMedium),
                      const SizedBox(height: 2),
                      Text(
                        '${provider.allScans.length} scan${provider.allScans.length == 1 ? '' : 's'} stored offline',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (provider.allScans.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => _confirmClearAll(provider),
                    icon: Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: colors.avoid,
                    ),
                    label: Text(
                      'Clear',
                      style: TextStyle(
                        color: colors.avoid,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (provider.allScans.isNotEmpty) ...[
            // Search bar.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                AppConstants.spaceSm,
                AppConstants.spaceLg,
                AppConstants.spaceSm,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: provider.setSearchQuery,
                decoration: InputDecoration(
                  hintText: 'Search scans or ingredients...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: provider.searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            provider.setSearchQuery('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: theme.colorScheme.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: colors.cardBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: colors.cardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: colors.safe, width: 1.4),
                  ),
                ),
              ),
            ),

            // Filter chips row with soft right-edge fade hint.
            SizedBox(
              height: 44,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.white,
                    Colors.white,
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.90, 1.0],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spaceLg,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: HistoryFilter.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final filter = HistoryFilter.values[index];
                    final selected = provider.activeFilter == filter;
                    final chipAccent = switch (filter) {
                      HistoryFilter.cosmetics => colors.cosmeticAccent,
                      HistoryFilter.moderate => colors.caution,
                      HistoryFilter.avoid => colors.avoid,
                      _ => colors.safe,
                    };
                    final chipBg = switch (filter) {
                      HistoryFilter.cosmetics => colors.cosmeticContainer,
                      HistoryFilter.moderate => colors.cautionContainer,
                      HistoryFilter.avoid => colors.avoidContainer,
                      _ => colors.safeContainer,
                    };
                    return ChoiceChip(
                      label: Text(filter.label),
                      selected: selected,
                      selectedColor: chipBg,
                      backgroundColor: theme.colorScheme.surface,
                      side: BorderSide(
                        color: selected ? chipAccent : colors.cardBorder,
                      ),
                      labelStyle: theme.textTheme.labelMedium?.copyWith(
                        color: selected
                            ? chipAccent
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                      onSelected: (_) {
                        HapticFeedback.lightImpact();
                        provider.setFilter(filter);
                      },
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spaceSm),
            Divider(height: 1, color: colors.cardBorder),
          ],

          // Content list or empty state.
          Expanded(
            child: provider.isLoading && provider.allScans.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : provider.allScans.isEmpty
                    ? _EmptyHistoryState(
                        icon: Icons.history_rounded,
                        title: 'No Scans Yet',
                        subtitle:
                            'Products you scan will appear here privately with their Safety Score and ingredient highlights.',
                      )
                    : scans.isEmpty
                        ? _EmptyHistoryState(
                            icon: Icons.search_off_rounded,
                            title: 'No Matching Scans',
                            subtitle:
                                'Try another keyword or reset your active filters.',
                            actionLabel: 'Reset Filters',
                            onAction: () {
                              _searchController.clear();
                              provider.resetFilters();
                            },
                          )
                        : RefreshIndicator(
                            onRefresh: provider.loadScans,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                AppConstants.spaceLg,
                                AppConstants.spaceSm,
                                AppConstants.spaceLg,
                                AppConstants.spaceXl,
                              ),
                              itemCount: scans.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppConstants.spaceMd),
                              itemBuilder: (context, index) {
                                final scan = scans[index];
                                final key = ValueKey(
                                  'scan_${scan.id ?? index}_${scan.timestamp.millisecondsSinceEpoch}',
                                );
                                return Dismissible(
                                  key: key,
                                  direction: DismissDirection.endToStart,
                                  background: Container(
                                    alignment: Alignment.centerRight,
                                    padding: const EdgeInsets.only(right: 20),
                                    decoration: BoxDecoration(
                                      color: colors.avoidContainer,
                                      borderRadius: BorderRadius.circular(
                                        AppConstants.radiusLg,
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.delete_outline_rounded,
                                      color: colors.avoid,
                                    ),
                                  ),
                                  onDismissed: (_) =>
                                      _handleDelete(provider, scan),
                                  child: _HistoryScanCard(
                                    scan: scan,
                                    dateLabel: _formatDate(
                                      scan.timestamp,
                                      includeSeconds: scans.any(
                                        (other) =>
                                            other != scan &&
                                            other.timestamp.year ==
                                                scan.timestamp.year &&
                                            other.timestamp.month ==
                                                scan.timestamp.month &&
                                            other.timestamp.day ==
                                                scan.timestamp.day &&
                                            other.timestamp.hour ==
                                                scan.timestamp.hour &&
                                            other.timestamp.minute ==
                                                scan.timestamp.minute,
                                      ),
                                    ),
                                    onTap: () => _openDashboard(provider, scan),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

class _HistoryScanCard extends StatelessWidget {
  const _HistoryScanCard({
    required this.scan,
    required this.dateLabel,
    required this.onTap,
  });

  final ScanAnalysisResult scan;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final hasName = scan.productName?.trim().isNotEmpty ?? false;
    final title = hasName ? scan.productName!.trim() : scan.categoryLabel;
    final ratedIngredients = scan.allIngredients
        .where((i) => i.rating != IngredientRating.unknown)
        .toList(growable: false);
    final ingredientPreview = ratedIngredients
        .take(3)
        .map((i) => i.displayName)
        .where((s) => s.trim().isNotEmpty)
        .join(', ');

    final (Color scoreColor, Color scoreBg) = switch (scan.verdict) {
      SafetyLevel.safe => (colors.safe, colors.safeContainer),
      SafetyLevel.caution => (colors.caution, colors.cautionContainer),
      SafetyLevel.avoid => (colors.avoid, colors.avoidContainer),
    };

    final modeColor = scan.mode == ProductMode.food
        ? colors.safe
        : colors.cosmeticAccent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppConstants.radiusLg),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Row(
            children: [
              // Mini circular score badge.
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scoreBg,
                  shape: BoxShape.circle,
                  border: Border.all(color: scoreColor, width: 2.5),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${scan.safetyScore}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scoreColor,
                        fontWeight: FontWeight.w800,
                        height: 1.0,
                      ),
                    ),
                    Text(
                      scan.grade,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scoreColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          scan.mode.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: modeColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            hasName
                                ? ' • ${scan.categoryLabel}'
                                : ' • ${ratedIngredients.length} items',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    if (!hasName && ingredientPreview.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        ingredientPreview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      dateLabel,
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.textSecondary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyHistoryState extends StatelessWidget {
  const _EmptyHistoryState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spaceLg),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppConstants.spaceXl),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppConstants.radiusXl),
            border: Border.all(color: colors.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: colors.safeContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(icon, size: 32, color: colors.safe),
              ),
              const SizedBox(height: AppConstants.spaceLg),
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppConstants.spaceSm),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AppConstants.spaceLg),
                OutlinedButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
