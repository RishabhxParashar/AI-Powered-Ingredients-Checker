import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/parsed_scan_payload.dart';
import '../../data/models/product_mode.dart';
import '../../data/models/scan_request.dart';
import '../../data/services/ingredient_parser.dart';

/// Fast modal allowing users to paste or type an ingredient list directly
/// (great for online shopping apps like Amazon, Blinkit, Zepto, etc.).
class PasteIngredientsSheet extends StatefulWidget {
  const PasteIngredientsSheet({
    super.key,
    required this.request,
  });

  final ScanRequest request;

  static Future<ParsedScanPayload?> show(
    BuildContext context, {
    required ScanRequest request,
  }) {
    return showModalBottomSheet<ParsedScanPayload>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PasteIngredientsSheet(request: request),
    );
  }

  @override
  State<PasteIngredientsSheet> createState() => _PasteIngredientsSheetState();
}

class _PasteIngredientsSheetState extends State<PasteIngredientsSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _hasText = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    setState(() {
      _controller.text = text;
      _controller.selection = TextSelection.collapsed(offset: text.length);
      _hasText = true;
    });
  }

  void _continue() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) return;
    final parsed = IngredientParser.parse(raw);
    final payload = ParsedScanPayload(
      request: widget.request,
      rawOcrText: raw,
      extractedBlock: parsed.extractedBlock.isNotEmpty
          ? parsed.extractedBlock
          : raw,
      ingredients: parsed.ingredients,
      source: ScanSource.manual,
      foundIngredientHeader: parsed.foundHeader,
      allergenNotice: parsed.allergenNotice,
    );
    Navigator.of(context).pop(payload);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final isFood = widget.request.mode == ProductMode.food;
    final accent = isFood ? colors.safe : colors.cosmeticAccent;
    final media = MediaQuery.of(context);
    final bottomPad = media.viewInsets.bottom > 0
        ? AppConstants.spaceMd
        : AppConstants.spaceMd + media.viewPadding.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppConstants.radiusXl),
          ),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppConstants.spaceLg,
            AppConstants.spaceSm,
            AppConstants.spaceLg,
            bottomPad,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppConstants.spaceMd),
                  decoration: BoxDecoration(
                    color: colors.cardBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Paste Ingredients',
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(
                          '${widget.request.mode.label} • ${widget.request.category.label}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pasteFromClipboard,
                    icon: Icon(Icons.content_paste_rounded, size: 17, color: accent),
                    label: Text(
                      'Paste',
                      style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppConstants.spaceSm),
              TextField(
                controller: _controller,
                autofocus: true,
                maxLines: 6,
                minLines: 4,
                onChanged: (val) => setState(() => _hasText = val.trim().isNotEmpty),
                decoration: InputDecoration(
                  hintText:
                      'Paste an ingredient list from a shopping app or website...',
                  filled: true,
                  fillColor: colors.surfaceMuted,
                  contentPadding: const EdgeInsets.all(14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: colors.cardBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppConstants.radiusMd),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: AppConstants.spaceMd),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                ),
                onPressed: _hasText ? _continue : null,
                icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                label: const Text('Review & Analyze'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
