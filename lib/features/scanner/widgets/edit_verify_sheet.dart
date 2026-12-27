import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/category_picker_sheet.dart';
import '../../../data/models/parsed_scan_payload.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_request.dart';
import '../../../data/services/ingredient_parser.dart';

/// Verification bottom sheet shown after OCR capture (or manual paste):
/// - Solid opaque bottom action bar respecting Android 3-button nav insets
/// - Tappable category pill so wrong categories can be corrected inline
/// - Clearly editable ingredient text box with OCR helper cue
/// - Safe, non-overflowing parsed chips with tap-to-edit and "+ Add" chip
/// - Detected allergen ("Contains:") banner when present on the label
class EditVerifySheet extends StatefulWidget {
  const EditVerifySheet({
    super.key,
    required this.initialPayload,
  });

  final ParsedScanPayload initialPayload;

  /// Opens the sheet and returns the verified [ParsedScanPayload] or `null`
  /// if dismissed.
  static Future<ParsedScanPayload?> show(
    BuildContext context, {
    required ParsedScanPayload payload,
  }) {
    return showModalBottomSheet<ParsedScanPayload>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditVerifySheet(initialPayload: payload),
    );
  }

  @override
  State<EditVerifySheet> createState() => _EditVerifySheetState();
}

class _EditVerifySheetState extends State<EditVerifySheet> {
  late final TextEditingController _controller;
  late List<String> _ingredients;
  late ScanRequest _activeRequest;
  bool _showingFullOcr = false;
  late bool _isEditingText;

  @override
  void initState() {
    super.initState();
    _activeRequest = widget.initialPayload.request;
    _controller = TextEditingController(
      text: widget.initialPayload.extractedBlock,
    );
    _ingredients = List<String>.from(widget.initialPayload.ingredients);
    // Keep editing tucked away when ingredients were parsed cleanly so the
    // user's attention goes straight to "See Results".
    _isEditingText = _ingredients.isEmpty;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    setState(() {
      _ingredients = IngredientParser.parseEditedText(value);
    });
  }

  void _toggleFullOcrText() {
    setState(() {
      _showingFullOcr = !_showingFullOcr;
      _isEditingText = true;
      final nextText = _showingFullOcr
          ? widget.initialPayload.rawOcrText.trim()
          : widget.initialPayload.extractedBlock;
      _controller.text = nextText;
      _controller.selection = TextSelection.collapsed(offset: nextText.length);
      _ingredients = IngredientParser.parseEditedText(nextText);
    });
  }

  Future<void> _switchCategory() async {
    final picked = await CategoryPickerSheet.show(
      context,
      mode: _activeRequest.mode,
      selectedCategory: _activeRequest.category,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _activeRequest = ScanRequest(
        mode: _activeRequest.mode,
        category: picked,
      );
    });
  }

  void _removeChip(int index) {
    setState(() {
      _ingredients.removeAt(index);
      _controller.text = _ingredients.join(', ');
    });
  }

  Future<void> _editChip(int index) async {
    final controller = TextEditingController(text: _ingredients[index]);
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Ingredient'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g., Whole Wheat Flour',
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated == null || !mounted) return;

    setState(() {
      if (updated.isEmpty) {
        _ingredients.removeAt(index);
      } else {
        final duplicateExists = _ingredients.asMap().entries.any(
              (e) =>
                  e.key != index &&
                  e.value.toLowerCase() == updated.toLowerCase(),
            );
        if (duplicateExists) {
          _ingredients.removeAt(index);
        } else {
          _ingredients[index] = updated;
        }
      }
      _controller.text = _ingredients.join(', ');
    });
  }

  Future<void> _addIngredient() async {
    final controller = TextEditingController();
    final added = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add Ingredient'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g., Palm Oil',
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
    if (added == null || added.isEmpty || !mounted) return;

    setState(() {
      final exists = _ingredients
          .any((item) => item.toLowerCase() == added.toLowerCase());
      if (!exists) {
        _ingredients.add(added);
        _controller.text = _ingredients.join(', ');
      }
    });
  }

  void _confirm() {
    HapticFeedback.lightImpact();
    final cleanedBlock = _controller.text.trim();
    final verified = widget.initialPayload.copyWith(
      request: _activeRequest,
      extractedBlock: cleanedBlock,
      ingredients: _ingredients,
    );
    Navigator.of(context).pop(verified);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final payload = widget.initialPayload;
    final isFood = _activeRequest.mode == ProductMode.food;
    final accent = isFood ? colors.safe : colors.cosmeticAccent;
    final accentSoft = isFood ? colors.safeContainer : colors.cosmeticContainer;

    final mediaQuery = MediaQuery.of(context);
    final keyboardInset = mediaQuery.viewInsets.bottom;
    final navBarInset = mediaQuery.viewPadding.bottom;
    final bottomFooterPadding =
        keyboardInset > 0 ? AppConstants.spaceMd : AppConstants.spaceMd + navBarInset;
    final maxChipWidth = (mediaQuery.size.width - (AppConstants.spaceLg * 2) - 48)
        .clamp(160.0, 360.0);

    final hasNoiseFiltered = payload.ingredients.length <
        IngredientParser.splitAndNormalize(payload.rawOcrText).length;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: mediaQuery.size.height * 0.90,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppConstants.radiusXl),
          ),
          border: Border.all(color: colors.cardBorder),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppConstants.radiusXl),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle.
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

              // Header with tappable category switcher.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.spaceLg,
                  AppConstants.spaceXs,
                  AppConstants.spaceSm,
                  AppConstants.spaceSm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edit / Verify Text',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusPill),
                            onTap: _switchCategory,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: accentSoft.withValues(
                                  alpha: theme.brightness == Brightness.dark
                                      ? 0.5
                                      : 0.78,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppConstants.radiusPill,
                                ),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.tune_rounded,
                                    size: 13,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      '${_activeRequest.mode.label} • ${_activeRequest.category.label} (${payload.source.label})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 15,
                                    color: accent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

              // Scrollable body.
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppConstants.spaceLg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!payload.foundIngredientHeader &&
                          payload.source != ScanSource.manual) ...[
                        Container(
                          padding: const EdgeInsets.all(AppConstants.spaceMd),
                          decoration: BoxDecoration(
                            color: colors.cautionContainer,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusMd),
                            border: Border.all(
                              color: colors.caution.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 18,
                                color: colors.caution,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'No "Ingredients:" heading detected. Trim dates, codes, or nutrition text before analyzing.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w500,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppConstants.spaceMd),
                      ],

                      if (payload.allergenNotice != null &&
                          payload.allergenNotice!.trim().isNotEmpty) ...[
                        Container(
                          padding: const EdgeInsets.all(AppConstants.spaceMd),
                          decoration: BoxDecoration(
                            color: colors.surfaceMuted,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusMd),
                            border: Border.all(color: colors.cardBorder),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 17,
                                color: colors.caution,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Label Allergen Note: ${payload.allergenNotice}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppConstants.spaceMd),
                      ],

                      // Calm status strip + tucked-away "Edit text" toggle.
                      Row(
                        children: [
                          Icon(
                            _ingredients.isEmpty
                                ? Icons.edit_note_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: _ingredients.isEmpty
                                ? colors.caution
                                : accent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _ingredients.isEmpty
                                  ? 'Paste or type ingredients below'
                                  : '${_ingredients.length} ingredient${_ingredients.length == 1 ? '' : 's'} ready — tap See Results',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              setState(() => _isEditingText = !_isEditingText);
                            },
                            icon: Icon(
                              _isEditingText
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.edit_outlined,
                              size: 15,
                              color: colors.textSecondary,
                            ),
                            label: Text(
                              _isEditingText ? 'Hide text' : 'Edit text',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_isEditingText) ...[
                        const SizedBox(height: AppConstants.spaceSm),
                        Row(
                          children: [
                            Text(
                              'Fix OCR typos (comma-separated)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                            const Spacer(),
                            if (payload.rawOcrText.trim() !=
                                payload.extractedBlock.trim())
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: _toggleFullOcrText,
                                child: Text(
                                  _showingFullOcr
                                      ? 'Use Extracted'
                                      : 'Show Full OCR',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _controller,
                          onChanged: _onTextChanged,
                          maxLines: 5,
                          minLines: 3,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            height: 1.45,
                          ),
                          decoration: InputDecoration(
                            hintText:
                                'e.g., Whole Wheat Flour, Sugar, Palm Oil, Salt',
                            filled: true,
                            fillColor: colors.surfaceMuted,
                            contentPadding: const EdgeInsets.all(14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppConstants.radiusMd,
                              ),
                              borderSide: BorderSide(color: colors.cardBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppConstants.radiusMd,
                              ),
                              borderSide: BorderSide(
                                color: accent.withValues(alpha: 0.32),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AppConstants.radiusMd,
                              ),
                              borderSide: BorderSide(color: accent, width: 1.6),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppConstants.spaceLg),

                      Row(
                        children: [
                          Text(
                            'Parsed Ingredients',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accentSoft,
                              borderRadius: BorderRadius.circular(
                                AppConstants.radiusPill,
                              ),
                            ),
                            child: Text(
                              '${_ingredients.length}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: _addIngredient,
                            icon: Icon(Icons.add_rounded, size: 16, color: accent),
                            label: Text(
                              'Add',
                              style: TextStyle(
                                color: accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (hasNoiseFiltered) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Tap any chip to edit or × to remove.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.3,
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 2),
                        Text(
                          'Tap any chip to edit, or × to remove noise.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.3,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppConstants.spaceSm),

                      if (_ingredients.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppConstants.spaceMd),
                          decoration: BoxDecoration(
                            color: colors.avoidContainer,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusMd),
                          ),
                          child: Text(
                            'No valid ingredients parsed yet. Type comma-separated ingredients above or tap "+ Add".',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.avoid,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: List.generate(_ingredients.length, (index) {
                            final item = _ingredients[index];
                            return InputChip(
                              label: ConstrainedBox(
                                constraints:
                                    BoxConstraints(maxWidth: maxChipWidth),
                                child: Text(
                                  item,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              onPressed: () => _editChip(index),
                              backgroundColor: colors.surfaceMuted,
                              side: BorderSide(color: colors.cardBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              deleteIcon: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: colors.textSecondary,
                              ),
                              onDeleted: () => _removeChip(index),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppConstants.radiusPill,
                                ),
                              ),
                            );
                          }),
                        ),
                    ],
                  ),
                ),
              ),

              // Solid opaque bottom action bar with full Android 3-button nav clearance.
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  AppConstants.spaceLg,
                  AppConstants.spaceMd,
                  AppConstants.spaceLg,
                  bottomFooterPadding,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(top: BorderSide(color: colors.cardBorder)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(82, 54),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        foregroundColor: colors.textSecondary,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text(
                        'Rescan',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: AppConstants.spaceSm),
                    Expanded(
                      child: _SeeResultsButton(
                        accent: accent,
                        enabled: _ingredients.isNotEmpty,
                        onPressed: _confirm,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// High-focus interactive CTA button ("See Results") with a subtle breathing
/// glow, press-down scale feedback, gradient surface, and forward arrow cue.
class _SeeResultsButton extends StatefulWidget {
  const _SeeResultsButton({
    required this.accent,
    required this.enabled,
    required this.onPressed,
  });

  final Color accent;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  State<_SeeResultsButton> createState() => _SeeResultsButtonState();
}

class _SeeResultsButtonState extends State<_SeeResultsButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _pulse = CurvedAnimation(
      parent: _pulseController,
      curve: Curves.easeInOut,
    );
    if (widget.enabled) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _SeeResultsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    } else if (!widget.enabled && _pulseController.isAnimating) {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;
    final accentLight =
        Color.lerp(widget.accent, Colors.white, 0.16) ?? widget.accent;

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final glowStrength = widget.enabled ? (0.24 + _pulse.value * 0.22) : 0.0;
        final arrowShift = widget.enabled ? (_pulse.value * 4.0) : 0.0;
        final scale = _isPressed ? 0.965 : (widget.enabled ? 1.0 + _pulse.value * 0.015 : 1.0);

        return Transform.scale(
          scale: scale,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppConstants.radiusLg),
              gradient: widget.enabled
                  ? LinearGradient(
                      colors: [accentLight, widget.accent],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: widget.enabled ? null : colors.surfaceMuted,
              boxShadow: widget.enabled
                  ? [
                      BoxShadow(
                        color: widget.accent.withValues(alpha: glowStrength),
                        blurRadius: 14 + (_pulse.value * 8),
                        spreadRadius: _pulse.value * 1.2,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : const [],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppConstants.radiusLg),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppConstants.radiusLg),
                onHighlightChanged: (v) {
                  if (widget.enabled && mounted) {
                    setState(() => _isPressed = v);
                  }
                },
                onTap: widget.enabled ? widget.onPressed : null,
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 19,
                        color: widget.enabled
                            ? Colors.white
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'See Results',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.enabled
                              ? Colors.white
                              : colors.textSecondary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Transform.translate(
                        offset: Offset(arrowShift, 0),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 20,
                          color: widget.enabled
                              ? Colors.white
                              : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
