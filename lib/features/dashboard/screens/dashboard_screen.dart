import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/category_catalog.dart';
import '../../../core/constants/personal_avoid_catalog.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/semantic_badge.dart';
import '../../../data/models/ingredient_record.dart';
import '../../../data/models/parsed_scan_payload.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_analysis_result.dart';
import '../../../data/models/scan_request.dart';
import '../../../data/services/pipeline_interfaces.dart';
import '../../../data/services/scoring_engine.dart';
import '../../settings/providers/personal_avoid_provider.dart';
import '../widgets/expandable_ingredients_section.dart';
import '../widgets/flag_accuracy_sheet.dart';
import '../widgets/ingredient_detail_sheet.dart';
import '../widgets/ingredient_highlight_card.dart';
import '../widgets/safety_score_gauge.dart';

/// Part 4 Results Dashboard:
/// - Safety Score Hero Card with animated 0–100 gauge, verdict, mode/category
///   badge & verified-ingredient confidence indicator
/// - Smart Conditional Highlighting:
///     * Score >= 70 -> Top Good Ingredients prominently first (green cards)
///     * Score <  70 -> Top Bad Ingredients prominently first (red cards)
/// - Expandable Full Ingredient List grouped into Good, Moderate, Bad, Unverified
/// - Detail Bottom Sheet & "Wrong ingredient?" local accuracy feedback
/// - Quick Action Bar: Rename Product, Rescan, and Share Summary Card
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.payload,
    this.existingResult,
  });

  /// Fresh OCR payload from Part 2's Edit/Verify sheet (triggers scoring + save).
  final ParsedScanPayload? payload;

  /// Previously saved result loaded directly (e.g., from History tab).
  final ScanAnalysisResult? existingResult;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Future<ScanAnalysisResult>? _analysisFuture;
  ScanAnalysisResult? _result;

  @override
  void initState() {
    super.initState();
    _result = widget.existingResult;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_result == null && _analysisFuture == null && widget.payload != null) {
      final engine = context.read<ScoringEngine>();
      _analysisFuture =
          engine.analyze(widget.payload!, saveToHistory: true).then((value) {
        HapticFeedback.lightImpact();
        if (mounted) {
          setState(() => _result = value);
        }
        return value;
      });
    }
  }

  Future<void> _renameProduct(ScanAnalysisResult current) async {
    final controller = TextEditingController(text: current.productName ?? '');
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Rename Product'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'e.g., Daily Oat Biscuit',
            ),
            onSubmitted: (val) => Navigator.of(dialogContext).pop(val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(88, 42),
              ),
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (newName == null || !mounted) return;

    final updated = current.copyWith(
      productName: newName.isEmpty ? null : newName,
    );
    setState(() => _result = updated);

    if (current.id != null) {
      await context
          .read<LocalHistoryRepository>()
          .updateProductName(current.id!, newName);
    }

    if (!mounted) return;
    _showSnack(
      newName.isEmpty ? 'Product name cleared.' : 'Renamed to "$newName".',
    );
  }

  void _rescanProduct(ScanAnalysisResult current) {
    final category = CategoryCatalog.findByIdOrDefault(
      current.mode,
      current.categoryId,
    );
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.scanner,
      arguments: ScanRequest(mode: current.mode, category: category),
    );
  }

  Future<void> _shareSummary(ScanAnalysisResult current) async {
    final title = (current.productName?.isNotEmpty ?? false)
        ? current.productName!
        : '${current.categoryLabel} Scan';

    final buffer = StringBuffer()
      ..writeln('PureCheck Report — $title')
      ..writeln(
        'Score: ${current.safetyScore}/100 (Grade ${current.grade} • ${_headlineVerdict(current)})',
      )
      ..writeln('Category: ${current.mode.label} • ${current.categoryLabel}');

    if (current.topBadIngredients.isNotEmpty) {
      buffer.writeln(
        '\nAvoid / Watch:\n${current.topBadIngredients.map((i) => '• ${i.displayName}: ${i.shortReason}').join('\n')}',
      );
    }
    if (current.topGoodIngredients.isNotEmpty) {
      buffer.writeln(
        '\nGood Ingredients:\n${current.topGoodIngredients.map((i) => '• ${i.displayName}: ${i.shortReason}').join('\n')}',
      );
    }

    buffer.write('\nAnalyzed 100% offline with PureCheck.');

    await SharePlus.instance.share(
      ShareParams(
        text: buffer.toString(),
        subject: 'PureCheck Safety Report: $title',
      ),
    );
  }

  Future<void> _flagIngredient(
    ScanAnalysisResult current,
    String ingredientName,
  ) async {
    final flag = await FlagAccuracySheet.show(
      context,
      ingredientName: ingredientName,
      scanId: current.id,
    );
    if (flag == null || !mounted) return;

    await context.read<LocalHistoryRepository>().saveAccuracyFlag(flag);
    if (!mounted) return;
    _showSnack('Feedback saved locally. Thank you!');
  }

  void _openIngredientDetail(
    ScanAnalysisResult current,
    ScoredIngredient ingredient,
  ) {
    IngredientDetailSheet.show(
      context,
      ingredient: ingredient,
      categoryLabel: current.categoryLabel,
      onFlagPressed: () => _flagIngredient(current, ingredient.displayName),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String _headlineVerdict(ScanAnalysisResult result) {
    return switch (result.verdict) {
      SafetyLevel.safe => 'Safe Choice',
      SafetyLevel.caution => 'Use in Moderation',
      SafetyLevel.avoid => 'High Risk - Avoid',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_result != null) {
      return _buildLoadedScaffold(_result!);
    }

    if (_analysisFuture == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Safety Score')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppConstants.spaceXl),
            child: Text(
              'Scan a product label to calculate its offline Safety Score.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Safety Score')),
      body: FutureBuilder<ScanAnalysisResult>(
        future: _analysisFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppConstants.spaceMd),
                  Text('Scoring ingredients offline...'),
                ],
              ),
            );
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spaceXl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 44),
                    const SizedBox(height: AppConstants.spaceMd),
                    Text(
                      'Could not analyze ingredients offline.',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppConstants.spaceLg),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Go Back'),
                    ),
                  ],
                ),
              ),
            );
          }

          return _buildDashboardContent(snapshot.data!);
        },
      ),
    );
  }

  Widget _buildLoadedScaffold(ScanAnalysisResult result) {
    final displayTitle = (result.productName?.isNotEmpty ?? false)
        ? result.productName!
        : 'Safety Report';

    return Scaffold(
      appBar: AppBar(
        title: Text(displayTitle),
        actions: [
          IconButton(
            tooltip: 'Home',
            icon: const Icon(Icons.home_outlined),
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
          ),
        ],
      ),
      body: _buildDashboardContent(result),
    );
  }

  Widget _buildDashboardContent(ScanAnalysisResult result) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;

    final (Color verdictColor, Color verdictBg) = switch (result.verdict) {
      SafetyLevel.safe => (colors.safe, colors.safeContainer),
      SafetyLevel.caution => (colors.caution, colors.cautionContainer),
      SafetyLevel.avoid => (colors.avoid, colors.avoidContainer),
    };

    final ratedIngredients = result.allIngredients
        .where((i) => i.rating != IngredientRating.unknown)
        .toList(growable: false);
    final analyzedCount = ratedIngredients.length;
    final verificationSummary = analyzedCount == 0
        ? 'Analysis complete'
        : '$analyzedCount ingredient${analyzedCount == 1 ? '' : 's'} analyzed';

    final isFood = result.mode == ProductMode.food;
    final modeColor = isFood ? colors.safe : colors.cosmeticAccent;
    final isGoodScore = result.safetyScore >= 70;
    final avoidProvider = context.watch<PersonalAvoidProvider>();
    final personalWarnings = PersonalAvoidCatalog.findMatches(
      result: result,
      activeAvoidIds: avoidProvider.activeIds,
      customKeywords: avoidProvider.customKeywords,
    );
    final detectedAllergens = _detectAllergenLabels(result);
    final smartSubtitle = _buildSmartFallbackSubtitle(result);

    return SafeArea(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceLg,
          AppConstants.spaceSm,
          AppConstants.spaceLg,
          AppConstants.spaceXl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 0. Prominent Personal Warning Banner at the VERY TOP regardless of score.
            if (personalWarnings.isNotEmpty) ...[
              _PersonalWarningBanner(matches: personalWarnings),
              const SizedBox(height: AppConstants.spaceMd),
            ],

            // 1. Safety Score Hero Card.
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                AppConstants.spaceXl,
                AppConstants.spaceLg,
                AppConstants.spaceLg,
              ),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppConstants.radiusXl),
                border: Border.all(color: colors.cardBorder),
                boxShadow: [
                  BoxShadow(
                    color: colors.shadowColor,
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  SafetyScoreGauge(
                    score: result.safetyScore,
                    grade: result.grade,
                    color: verdictColor,
                    trackColor: verdictBg,
                  ),
                  const SizedBox(height: AppConstants.spaceMd),
                  Text(
                    _headlineVerdict(result),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: verdictColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (result.productName?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 4),
                    Text(
                      result.productName!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                  ] else if (smartSubtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      smartSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppConstants.spaceMd),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      // Mode & Category pill badge.
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: modeColor.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusPill),
                        ),
                        child: Text(
                          '${result.mode.label} • ${result.categoryLabel}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: modeColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      // Clean analyzed count pill (hides internal/unverified state).
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceMuted,
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusPill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: colors.safe,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                verificationSummary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spaceMd),

            // Detected allergens disclosure card (neutral info, separate from Personal Alert).
            if (detectedAllergens.isNotEmpty ||
                (result.allergenNotice?.trim().isNotEmpty ?? false)) ...[
              _AllergenInfoBanner(
                allergens: detectedAllergens,
                labelNotice: result.allergenNotice,
              ),
              const SizedBox(height: AppConstants.spaceMd),
            ],

            // Quick Action Bar: Rename Product, Rescan, Share Summary.
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(AppConstants.radiusLg),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickActionButton(
                      icon: Icons.edit_outlined,
                      label: 'Rename',
                      onTap: () => _renameProduct(result),
                    ),
                  ),
                  _verticalDivider(colors.cardBorder),
                  Expanded(
                    child: _QuickActionButton(
                      icon: Icons.document_scanner_outlined,
                      label: 'Rescan',
                      onTap: () => _rescanProduct(result),
                    ),
                  ),
                  _verticalDivider(colors.cardBorder),
                  Expanded(
                    child: _QuickActionButton(
                      icon: Icons.share_outlined,
                      label: 'Share',
                      onTap: () => _shareSummary(result),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spaceXl),

            // 2. Smart Conditional Highlighting:
            //    >= 70 -> Top Good Ingredients first (green cards)
            //    <  70 -> Top Bad Ingredients first (red cards)
            if (isGoodScore) ...[
              if (result.topGoodIngredients.isNotEmpty) ...[
                _HighlightSectionHeader(
                  title: 'Top Good Ingredients',
                  subtitle: 'What makes this a stronger choice',
                  color: colors.safe,
                ),
                const SizedBox(height: AppConstants.spaceMd),
                for (final item in result.topGoodIngredients) ...[
                  IngredientHighlightCard(
                    ingredient: item,
                    onTap: () => _openIngredientDetail(result, item),
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                ],
                const SizedBox(height: AppConstants.spaceMd),
              ],
              if (result.topBadIngredients.isNotEmpty) ...[
                _HighlightSectionHeader(
                  title: 'Worth Keeping in Mind',
                  subtitle: 'Flagged ingredients present',
                  color: colors.avoid,
                ),
                const SizedBox(height: AppConstants.spaceMd),
                for (final item in result.topBadIngredients) ...[
                  IngredientHighlightCard(
                    ingredient: item,
                    onTap: () => _openIngredientDetail(result, item),
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                ],
                const SizedBox(height: AppConstants.spaceMd),
              ],
            ] else ...[
              if (result.topBadIngredients.isNotEmpty) ...[
                _HighlightSectionHeader(
                  title: 'Top Ingredients to Avoid',
                  subtitle: 'Main reasons this scored low',
                  color: colors.avoid,
                ),
                const SizedBox(height: AppConstants.spaceMd),
                for (final item in result.topBadIngredients) ...[
                  IngredientHighlightCard(
                    ingredient: item,
                    onTap: () => _openIngredientDetail(result, item),
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                ],
                const SizedBox(height: AppConstants.spaceMd),
              ] else if (result.moderateIngredients.isNotEmpty) ...[
                _HighlightSectionHeader(
                  title: 'Why It Scored Moderate',
                  subtitle: 'Combined caution ingredients lowered the score.',
                  color: colors.caution,
                ),
                const SizedBox(height: AppConstants.spaceMd),
                for (final item in result.moderateIngredients.take(5)) ...[
                  IngredientHighlightCard(
                    ingredient: item,
                    onTap: () => _openIngredientDetail(result, item),
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                ],
                const SizedBox(height: AppConstants.spaceMd),
              ],
              if (result.topGoodIngredients.isNotEmpty) ...[
                _HighlightSectionHeader(
                  title: 'Top Good Ingredients',
                  subtitle: 'Positive ingredients also found.',
                  color: colors.safe,
                ),
                const SizedBox(height: AppConstants.spaceMd),
                for (final item in result.topGoodIngredients) ...[
                  IngredientHighlightCard(
                    ingredient: item,
                    onTap: () => _openIngredientDetail(result, item),
                  ),
                  const SizedBox(height: AppConstants.spaceSm),
                ],
                const SizedBox(height: AppConstants.spaceMd),
              ],
            ],

            // 2b. Transparent score breakdown card.
            _ScoreBreakdownCard(result: result),
            const SizedBox(height: AppConstants.spaceMd),

            // 3. Expandable Full Ingredient List grouped into Good, Moderate, Bad, Unverified.
            ExpandableIngredientsSection(
              result: result,
              onIngredientTap: (item) => _openIngredientDetail(result, item),
            ),
            const SizedBox(height: AppConstants.spaceLg),

            // 4. Subtle local-only feedback button.
            Center(
              child: TextButton.icon(
                onPressed: () => _flagIngredient(
                  result,
                  ratedIngredients.isNotEmpty
                      ? ratedIngredients.first.displayName
                      : '',
                ),
                icon: Icon(
                  Icons.flag_outlined,
                  size: 16,
                  color: colors.textSecondary,
                ),
                label: Text(
                  'Wrong ingredient? Save local feedback',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _buildSmartFallbackSubtitle(ScanAnalysisResult result) {
    final rated = result.allIngredients
        .where((i) => i.rating != IngredientRating.unknown)
        .take(3)
        .map((i) => i.displayName)
        .toList(growable: false);
    return rated.isNotEmpty ? rated.join(', ') : null;
  }

  List<String> _detectAllergenLabels(ScanAnalysisResult result) {
    const map = <String, String>{
      'gluten': 'Wheat / Gluten',
      'dairy': 'Milk / Dairy',
      'tree_nut': 'Tree Nuts',
      'peanut': 'Peanuts',
      'soy': 'Soy',
      'egg': 'Eggs',
      'sesame': 'Sesame',
      'fish': 'Fish',
      'shellfish': 'Shellfish',
    };
    final found = <String>{};
    for (final item in result.allIngredients) {
      for (final tag in item.concerns) {
        final label = map[tag.toLowerCase()];
        if (label != null) found.add(label);
      }
    }
    return found.toList(growable: false);
  }

  Widget _verticalDivider(Color color) {
    return Container(width: 1, height: 28, color: color);
  }
}

class _AllergenInfoBanner extends StatelessWidget {
  const _AllergenInfoBanner({
    required this.allergens,
    this.labelNotice,
  });

  final List<String> allergens;
  final String? labelNotice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final details = [
      if (allergens.isNotEmpty) 'Contains: ${allergens.join(', ')}',
      if (labelNotice != null && labelNotice!.trim().isNotEmpty)
        'Pack notice: ${labelNotice!.trim()}',
    ].join('\n');

    return Container(
      padding: const EdgeInsets.all(AppConstants.spaceMd),
      decoration: BoxDecoration(
        color: colors.cautionContainer.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.35 : 0.6,
        ),
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        border: Border.all(color: colors.caution.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 19, color: colors.caution),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Allergen Information',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreBreakdownCard extends StatefulWidget {
  const _ScoreBreakdownCard({required this.result});

  final ScanAnalysisResult result;

  @override
  State<_ScoreBreakdownCard> createState() => _ScoreBreakdownCardState();
}

class _ScoreBreakdownCardState extends State<_ScoreBreakdownCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final items = widget.result.allIngredients;
    final positive = items.where((i) => i.adjustedImpact > 0).toList();
    final negative = items.where((i) => i.adjustedImpact < 0).toList();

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
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spaceLg,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.analytics_outlined,
                    size: 19,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'How this score was calculated',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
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
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceLg,
                0,
                AppConstants.spaceLg,
                AppConstants.spaceLg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Text(
                    'Baseline score: 76/100 (weighted slightly higher for the first 3 ingredients).',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  for (final item in [...negative, ...positive].take(8))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            '${item.adjustedImpact > 0 ? '+' : ''}${item.adjustedImpact.toStringAsFixed(1)}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: item.adjustedImpact > 0
                                  ? colors.safe
                                  : colors.avoid,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Grades: A (85–100 Safe) • B (70–84 Good) • C (50–69 Moderate) • D (35–49 Limit) • E (0–34 Avoid)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonalWarningBanner extends StatelessWidget {
  const _PersonalWarningBanner({required this.matches});

  final List<PersonalAvoidMatch> matches;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final labels = matches.map((m) => m.rule.label).join(', ');
    final ingredients = matches
        .expand((m) => m.matchedIngredients)
        .toSet()
        .join(', ');

    return Container(
      padding: const EdgeInsets.all(AppConstants.spaceLg),
      decoration: BoxDecoration(
        color: colors.avoidContainer,
        borderRadius: BorderRadius.circular(AppConstants.radiusXl),
        border: Border.all(color: colors.avoid, width: 1.6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.avoid,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.warning_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Personal Alert: Contains $labels',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.avoid,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Flagged on your Avoid List: $ingredients',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HighlightSectionHeader extends StatelessWidget {
  const _HighlightSectionHeader({
    required this.title,
    required this.subtitle,
    required this.color,
  });

  final String title;
  final String subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 4,
          height: 30,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.radiusMd),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.onSurface),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
