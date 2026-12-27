/// Product domain selected before scanning so the local classifier
/// applies domain-specific ingredient safety rules.
enum ProductMode {
  food(
    storageKey: 'food',
    label: 'Food',
    subtitle: 'Packaged foods & drinks',
  ),
  cosmetic(
    storageKey: 'cosmetic',
    label: 'Cosmetics',
    subtitle: 'Skincare, hair & personal care',
  );

  const ProductMode({
    required this.storageKey,
    required this.label,
    required this.subtitle,
  });

  final String storageKey;
  final String label;
  final String subtitle;

  static ProductMode fromStorageKey(String? value) {
    return ProductMode.values.firstWhere(
      (mode) => mode.storageKey == value,
      orElse: () => ProductMode.food,
    );
  }
}
