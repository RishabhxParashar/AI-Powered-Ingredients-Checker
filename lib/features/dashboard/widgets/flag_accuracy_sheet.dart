import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/accuracy_flag.dart';

/// Bottom sheet letting users report an OCR typo or wrong ingredient rating
/// locally in SQLite so future offline models can improve.
class FlagAccuracySheet extends StatefulWidget {
  const FlagAccuracySheet({
    super.key,
    required this.initialIngredientName,
    this.scanId,
  });

  final String initialIngredientName;
  final int? scanId;

  static Future<AccuracyFlag?> show(
    BuildContext context, {
    required String ingredientName,
    int? scanId,
  }) {
    return showModalBottomSheet<AccuracyFlag>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FlagAccuracySheet(
        initialIngredientName: ingredientName,
        scanId: scanId,
      ),
    );
  }

  @override
  State<FlagAccuracySheet> createState() => _FlagAccuracySheetState();
}

class _FlagAccuracySheetState extends State<FlagAccuracySheet> {
  static const List<String> _issues = [
    'Misread by OCR',
    'Wrong safety rating',
    'Should be flagged for this category',
    'Missing ingredient description',
  ];

  late final TextEditingController _ingredientController;
  final TextEditingController _noteController = TextEditingController();
  String _selectedIssue = _issues.first;

  @override
  void initState() {
    super.initState();
    _ingredientController =
        TextEditingController(text: widget.initialIngredientName);
  }

  @override
  void dispose() {
    _ingredientController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _ingredientController.text.trim();
    if (name.isEmpty) return;

    Navigator.of(context).pop(
      AccuracyFlag(
        scanId: widget.scanId,
        ingredientName: name,
        reportedIssue: _selectedIssue,
        note: _noteController.text.trim(),
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppConstants.radiusXl),
          ),
          border: Border.all(color: colors.cardBorder),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppConstants.spaceLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Text('Flag Accuracy Issue', style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Saved locally on your device only — zero data leaves your phone.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppConstants.spaceLg),
                Text('Ingredient', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                TextField(
                  controller: _ingredientController,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: colors.surfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusMd),
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                  ),
                ),
                const SizedBox(height: AppConstants.spaceMd),
                Text('What looks wrong?', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _issues.map((issue) {
                    final selected = _selectedIssue == issue;
                    return ChoiceChip(
                      label: Text(issue),
                      selected: selected,
                      selectedColor: colors.safeContainer,
                      labelStyle: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? colors.safe
                            : theme.colorScheme.onSurface,
                      ),
                      onSelected: (_) => setState(() => _selectedIssue = issue),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppConstants.spaceMd),
                Text('Note (optional)', style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'e.g., Label actually says "Niacinamide 5%"',
                    filled: true,
                    fillColor: colors.surfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppConstants.radiusMd),
                      borderSide: BorderSide(color: colors.cardBorder),
                    ),
                  ),
                ),
                const SizedBox(height: AppConstants.spaceLg),
                ElevatedButton(
                  onPressed: _submit,
                  child: const Text('Save Feedback Locally'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
