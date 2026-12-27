import 'package:flutter/foundation.dart';

import 'product_category.dart';
import 'product_mode.dart';

/// Immutable payload passed from the Home screen to the Scanner pipeline.
@immutable
class ScanRequest {
  const ScanRequest({
    required this.mode,
    required this.category,
  });

  final ProductMode mode;
  final ProductCategory category;
}
