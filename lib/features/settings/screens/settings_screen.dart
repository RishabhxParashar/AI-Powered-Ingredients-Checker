import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/personal_avoid_catalog.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../data/services/pipeline_interfaces.dart';
import '../providers/personal_avoid_provider.dart';

/// Settings & Offline Trust screen:
/// - Light / Dark / System theme switcher (synced with Home toggle)
/// - Expanded Food & Cosmetic Personal Allergen & Avoid List
/// - User-defined Custom Avoid Keywords list
/// - Clean consumer-facing Offline Engine summary with collapsible Diagnostics
/// - Medical & Nutritional Disclaimer modal
/// - 100% On-Device Privacy badge
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<int>? _ingredientCountFuture;
  bool _diagnosticsExpanded = false;

  void _toggleDiagnostics() {
    setState(() {
      _diagnosticsExpanded = !_diagnosticsExpanded;
      if (_diagnosticsExpanded) {
        _ingredientCountFuture ??=
            context.read<IngredientLookupSource>().getIngredientCount();
      }
    });
  }

  Future<void> _addCustomKeyword(PersonalAvoidProvider provider) async {
    final controller = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add Custom Avoid Word'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g., Red 40, Niacinamide, Lactose',
          ),
          onSubmitted: (val) => Navigator.of(dialogContext).pop(val.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(84, 42)),
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (added == null || added.isEmpty) return;
    await provider.addCustomKeyword(added);
  }

  void _showDisclaimerModal() {
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final theme = Theme.of(dialogContext);
        final colors = dialogContext.pureCheckColors;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.medical_information_outlined, color: colors.caution),
              const SizedBox(width: 10),
              const Expanded(child: Text('Disclaimer')),
            ],
          ),
          content: SingleChildScrollView(
            child: Text(
              'PureCheck is informational only and is not medical, clinical, or nutritional advice.\n\n'
              'Ingredient scores are estimated offline from a local reference dataset and OCR text recognition, which may occasionally misread curved, faded, or glare-covered packaging.\n\n'
              'If you have severe allergies, medical conditions, or infant dietary requirements, always verify the physical product label directly and consult a qualified doctor or dermatologist.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(100, 42),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('I Understand'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final themeProvider = context.watch<ThemeProvider>();
    final avoidProvider = context.watch<PersonalAvoidProvider>();

    return SafeArea(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spaceLg,
          AppConstants.spaceMd,
          AppConstants.spaceLg,
          AppConstants.spaceXl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Settings', style: theme.textTheme.headlineMedium),
            const SizedBox(height: AppConstants.spaceXs),
            Text(
              'Theme, personal alerts, offline engine & privacy.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppConstants.spaceXl),

            // 1. Light / Dark / System Theme Toggle.
            Text('Appearance', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppConstants.spaceSm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.palette_outlined,
                          size: 18,
                          color: colors.safe,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Theme Mode',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppConstants.spaceMd),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined, size: 17),
                            label: Text('Light'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined, size: 17),
                            label: Text('Dark'),
                          ),
                          ButtonSegment<ThemeMode>(
                            value: ThemeMode.system,
                            icon: Icon(
                              Icons.settings_brightness_outlined,
                              size: 17,
                            ),
                            label: Text('System'),
                          ),
                        ],
                        selected: {themeProvider.themeMode},
                        onSelectionChanged: (selection) {
                          HapticFeedback.lightImpact();
                          themeProvider.setThemeMode(selection.first);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spaceXl),

            // 2. Personal Allergen & Avoid List.
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Personal Allergen & Avoid List',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (avoidProvider.activeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.avoidContainer,
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusPill),
                    ),
                    child: Text(
                      '${avoidProvider.activeCount} active',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.avoid,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Flagged items trigger a warning banner at the top of every scan report, regardless of the score.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppConstants.spaceSm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Food Sensitivities',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.safe,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spaceSm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: PersonalAvoidCatalog.foodItems.map((item) {
                        final selected = avoidProvider.isEnabled(item.id);
                        return FilterChip(
                          avatar: Icon(
                            item.icon,
                            size: 16,
                            color: selected
                                ? colors.avoid
                                : colors.textSecondary,
                          ),
                          label: Text(item.label),
                          selected: selected,
                          selectedColor: colors.avoidContainer,
                          checkmarkColor: colors.avoid,
                          showCheckmark: false,
                          side: BorderSide(
                            color: selected ? colors.avoid : colors.cardBorder,
                          ),
                          labelStyle: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? colors.avoid
                                : theme.colorScheme.onSurface,
                          ),
                          onSelected: (_) {
                            HapticFeedback.lightImpact();
                            avoidProvider.toggle(item.id);
                          },
                        );
                      }).toList(),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(),
                    ),
                    Text(
                      'Cosmetic Sensitivities',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.cosmeticAccent,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spaceSm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: PersonalAvoidCatalog.cosmeticItems.map((item) {
                        final selected = avoidProvider.isEnabled(item.id);
                        return FilterChip(
                          avatar: Icon(
                            item.icon,
                            size: 16,
                            color: selected
                                ? colors.avoid
                                : colors.textSecondary,
                          ),
                          label: Text(item.label),
                          selected: selected,
                          selectedColor: colors.avoidContainer,
                          showCheckmark: false,
                          side: BorderSide(
                            color: selected ? colors.avoid : colors.cardBorder,
                          ),
                          labelStyle: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? colors.avoid
                                : theme.colorScheme.onSurface,
                          ),
                          onSelected: (_) {
                            HapticFeedback.lightImpact();
                            avoidProvider.toggle(item.id);
                          },
                        );
                      }).toList(),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Divider(),
                    ),
                    Row(
                      children: [
                        Text(
                          'Custom Avoid List',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => _addCustomKeyword(avoidProvider),
                          icon: Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: colors.safe,
                          ),
                          label: Text(
                            'Add',
                            style: TextStyle(
                              color: colors.safe,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (avoidProvider.customKeywords.isEmpty)
                      Text(
                        'Add any ingredient keyword you want flagged on scans.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: avoidProvider.customKeywords.map((kw) {
                          return InputChip(
                            label: Text(
                              kw,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.avoid,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            backgroundColor: colors.avoidContainer,
                            side: BorderSide(color: colors.avoid),
                            deleteIcon: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: colors.avoid,
                            ),
                            onDeleted: () =>
                                avoidProvider.removeCustomKeyword(kw),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spaceXl),

            // 3. Offline Engine & Trust (clean consumer rows + expandable Diagnostics).
            Text('Offline Engine & Trust', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppConstants.spaceSm),
            Card(
              child: Column(
                children: [
                  _PipelineTile(
                    icon: Icons.verified_user_outlined,
                    title: 'Offline Analysis Engine',
                    subtitle: 'Ready on this device',
                    status: 'Ready',
                    statusColor: colors.safe,
                  ),
                  const Divider(height: 1),
                  InkWell(
                    onTap: _toggleDiagnostics,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.memory_outlined,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Engine & Diagnostics',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'View OCR, database & AI details',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          AnimatedRotation(
                            turns: _diagnosticsExpanded ? 0.5 : 0,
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
                  if (_diagnosticsExpanded) ...[
                    const Divider(height: 1),
                    FutureBuilder<int>(
                      future: _ingredientCountFuture,
                      builder: (context, snapshot) {
                        final count = snapshot.data;
                        final subtitle = count == null
                            ? '${AppConstants.databaseLabel} • Loading dictionary...'
                            : '${AppConstants.databaseLabel} • $count ingredients stored offline';
                        return _PipelineTile(
                          icon: Icons.storage_outlined,
                          title: 'Local Dictionary',
                          subtitle: subtitle,
                          status: 'Ready',
                          statusColor: colors.safe,
                        );
                      },
                    ),
                    const Divider(height: 1),
                    _PipelineTile(
                      icon: Icons.document_scanner_outlined,
                      title: 'On-Device OCR',
                      subtitle: 'Google ML Kit Latin text recognizer',
                      status: 'Ready',
                      statusColor: colors.safe,
                    ),
                    const Divider(height: 1),
                    _PipelineTile(
                      icon: Icons.psychology_outlined,
                      title: 'Hybrid Scoring Model',
                      subtitle: 'Fuzzy rules + quantized .tflite classifier',
                      status: 'Ready',
                      statusColor: colors.safe,
                    ),
                  ],
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.play_circle_outline_rounded,
                      color: colors.safe,
                    ),
                    title: Text(
                      'View App Intro & Walkthrough',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Replay the 5-step guide anytime',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.textSecondary,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).pushNamed(
                        AppRoutes.onboarding,
                        arguments: true,
                      );
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.medical_information_outlined,
                      color: colors.caution,
                    ),
                    title: Text(
                      'Medical & Nutritional Disclaimer',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Informational only, not medical advice',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colors.textSecondary,
                    ),
                    onTap: _showDisclaimerModal,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spaceLg),

            // 4. Privacy Badge emphasizing 100% on-device processing.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppConstants.spaceLg),
              decoration: BoxDecoration(
                color: colors.safeContainer.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.5 : 0.72,
                ),
                borderRadius: BorderRadius.circular(AppConstants.radiusXl),
                border: Border.all(
                  color: colors.safe.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.safe,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.lock_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: AppConstants.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '100% On-Device Privacy',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.safe,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'PureCheck v${AppConstants.appVersion} keeps all scans and allergen lists strictly on this device. Zero cloud uploads.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PipelineTile extends StatelessWidget {
  const _PipelineTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.status,
    required this.statusColor,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String status;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.onSurfaceVariant),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      trailing: Text(
        status,
        style: theme.textTheme.labelMedium?.copyWith(
          color: statusColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
