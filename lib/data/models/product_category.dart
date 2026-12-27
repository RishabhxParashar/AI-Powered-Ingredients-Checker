import 'package:material_ui/material_ui.dart';

import 'product_mode.dart';

/// Represents a scan category tied to either Food or Cosmetics.
/// The `id` is passed into the local rule engine (Part 3) so category-specific
/// ingredient thresholds can be applied offline.
@immutable
class ProductCategory {
  const ProductCategory({
    required this.id,
    required this.label,
    required this.shortHint,
    required this.mode,
    required this.icon,
  });

  final String id;
  final String label;
  final String shortHint;
  final ProductMode mode;
  final IconData icon;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProductCategory &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          mode == other.mode;

  @override
  int get hashCode => Object.hash(id, mode);
}
