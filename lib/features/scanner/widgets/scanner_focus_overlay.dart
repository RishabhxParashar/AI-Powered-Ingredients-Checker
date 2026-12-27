import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';

/// Dimmed camera overlay with a rounded rectangular Ingredient Focus Frame,
/// corner guide brackets, and a subtle animated scan line.
class ScannerFocusOverlay extends StatefulWidget {
  const ScannerFocusOverlay({
    super.key,
    required this.accentColor,
    required this.isScanning,
  });

  final Color accentColor;
  final bool isScanning;

  @override
  State<ScannerFocusOverlay> createState() => _ScannerFocusOverlayState();
}

class _ScannerFocusOverlayState extends State<ScannerFocusOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanLineController;

  @override
  void initState() {
    super.initState();
    _scanLineController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _scanLineController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.pureCheckColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final frameWidth = (constraints.maxWidth * 0.90).clamp(260.0, 460.0);
        final frameHeight = (constraints.maxHeight * 0.28).clamp(150.0, 240.0);
        final frameRect = Rect.fromCenter(
          center: Offset(
            constraints.maxWidth / 2,
            constraints.maxHeight * 0.43,
          ),
          width: frameWidth,
          height: frameHeight,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            // Dimmed surround + crisp rounded focus window + corner brackets.
            IgnorePointer(
              child: CustomPaint(
                painter: _FocusFramePainter(
                  frameRect: frameRect,
                  accentColor: widget.accentColor,
                  radius: AppConstants.radiusXl,
                ),
              ),
            ),

            // Animated laser-like horizontal guide line inside the box.
            if (!widget.isScanning)
              Positioned(
                left: frameRect.left + 16,
                top: frameRect.top + 14,
                width: frameRect.width - 32,
                height: frameRect.height - 28,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _scanLineController,
                    builder: (context, _) {
                      return Align(
                        alignment: Alignment(
                          0,
                          -1 + (_scanLineController.value * 2),
                        ),
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            gradient: LinearGradient(
                              colors: [
                                widget.accentColor.withValues(alpha: 0.0),
                                widget.accentColor.withValues(alpha: 0.85),
                                widget.accentColor.withValues(alpha: 0.0),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    widget.accentColor.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

            // Subtle helper tip pill directly beneath the focus frame.
            Positioned(
              left: AppConstants.spaceLg,
              right: AppConstants.spaceLg,
              top: frameRect.bottom + 18,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius:
                        BorderRadius.circular(AppConstants.radiusPill),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.center_focus_weak_rounded,
                        size: 16,
                        color: colors.safe,
                      ),
                      const SizedBox(width: 8),
                      const Flexible(
                        child: Text(
                          'Frame only the Ingredients list • Avoid glare',
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FocusFramePainter extends CustomPainter {
  const _FocusFramePainter({
    required this.frameRect,
    required this.accentColor,
    required this.radius,
  });

  final Rect frameRect;
  final Color accentColor;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()
      ..addRRect(
        RRect.fromRectAndRadius(frameRect, Radius.circular(radius)),
      );

    // Cut out rounded focus frame from dimmed scrim.
    final scrimPath = Path.combine(PathOperation.difference, outer, inner);
    final scrimPaint = Paint()..color = Colors.black.withValues(alpha: 0.54);
    canvas.drawPath(scrimPath, scrimPaint);

    // Subtle crisp border outlining the ingredient window.
    final borderPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(frameRect, Radius.circular(radius)),
      borderPaint,
    );

    // Highlighted corner brackets for rapid label alignment.
    final cornerPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8
      ..strokeCap = StrokeCap.round;

    const arm = 26.0;
    final r = radius;
    final l = frameRect.left;
    final t = frameRect.top;
    final right = frameRect.right;
    final b = frameRect.bottom;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(l, t + arm + r * 0.4)
        ..lineTo(l, t + r)
        ..quadraticBezierTo(l, t, l + r, t)
        ..lineTo(l + arm + r * 0.4, t),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(right - arm - r * 0.4, t)
        ..lineTo(right - r, t)
        ..quadraticBezierTo(right, t, right, t + r)
        ..lineTo(right, t + arm + r * 0.4),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(l, b - arm - r * 0.4)
        ..lineTo(l, b - r)
        ..quadraticBezierTo(l, b, l + r, b)
        ..lineTo(l + arm + r * 0.4, b),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(right - arm - r * 0.4, b)
        ..lineTo(right - r, b)
        ..quadraticBezierTo(right, b, right, b - r)
        ..lineTo(right, b - arm - r * 0.4),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _FocusFramePainter oldDelegate) {
    return oldDelegate.frameRect != frameRect ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.radius != radius;
  }
}
