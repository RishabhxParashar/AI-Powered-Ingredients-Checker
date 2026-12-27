import 'package:material_ui/material_ui.dart';

import '../../data/models/product_mode.dart';
import '../../data/models/scan_analysis_result.dart';

/// Definition of a user-toggleable personal sensitivity / avoid item.
@immutable
class PersonalAvoidItem {
  const PersonalAvoidItem({
    required this.id,
    required this.label,
    required this.mode,
    required this.icon,
    required this.concernTags,
    required this.keywords,
  });

  final String id;
  final String label;
  final ProductMode mode;
  final IconData icon;

  /// Matches against `ScoredIngredient.concerns`.
  final List<String> concernTags;

  /// Substring keywords checked against ingredient names (catches unlisted items
  /// like "Peanut Oil" or "Barley Malt" even if not in the SQLite dictionary).
  final List<String> keywords;
}

/// Match result pairing a toggled user rule with the exact ingredients found.
@immutable
class PersonalAvoidMatch {
  const PersonalAvoidMatch({
    required this.rule,
    required this.matchedIngredients,
  });

  final PersonalAvoidItem rule;
  final List<String> matchedIngredients;
}

/// Master catalog of Food & Cosmetic personal allergen / avoid toggles.
class PersonalAvoidCatalog {
  const PersonalAvoidCatalog._();

  static const List<PersonalAvoidItem> foodItems = [
    PersonalAvoidItem(
      id: 'avoid_food_gluten',
      label: 'Gluten',
      mode: ProductMode.food,
      icon: Icons.grain_rounded,
      concernTags: ['gluten'],
      keywords: [
        'gluten',
        'wheat',
        'maida',
        'barley',
        'rye',
        'malt',
        'semolina',
        'spelt',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_dairy',
      label: 'Dairy',
      mode: ProductMode.food,
      icon: Icons.local_cafe_outlined,
      concernTags: ['dairy'],
      keywords: [
        'milk',
        'dairy',
        'whey',
        'casein',
        'lactose',
        'butter',
        'cheese',
        'cream',
        'yogurt',
        'curd',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_peanuts',
      label: 'Peanuts',
      mode: ProductMode.food,
      icon: Icons.scatter_plot_outlined,
      concernTags: ['peanut'],
      keywords: [
        'peanut',
        'groundnut',
        'arachis',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_tree_nuts',
      label: 'Tree Nuts',
      mode: ProductMode.food,
      icon: Icons.forest_outlined,
      concernTags: ['tree_nut'],
      keywords: [
        'cashew',
        'almond',
        'walnut',
        'pistachio',
        'pecan',
        'hazelnut',
        'macadamia',
        'brazil nut',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_soy',
      label: 'Soy',
      mode: ProductMode.food,
      icon: Icons.grass_outlined,
      concernTags: ['soy'],
      keywords: [
        'soy',
        'soya',
        'soybean',
        'edamame',
        'tofu',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_eggs',
      label: 'Eggs',
      mode: ProductMode.food,
      icon: Icons.egg_outlined,
      concernTags: ['egg'],
      keywords: [
        'egg',
        'albumin',
        'ovalbumin',
        'lysozyme',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_sesame',
      label: 'Sesame',
      mode: ProductMode.food,
      icon: Icons.blur_circular_outlined,
      concernTags: ['sesame'],
      keywords: [
        'sesame',
        'tahini',
        'til',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_shellfish_fish',
      label: 'Fish & Shellfish',
      mode: ProductMode.food,
      icon: Icons.set_meal_outlined,
      concernTags: ['fish', 'shellfish'],
      keywords: [
        'shrimp',
        'prawn',
        'crab',
        'lobster',
        'shellfish',
        'fish',
        'anchovy',
        'gelatin',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_added_sugar',
      label: 'Added Sugar',
      mode: ProductMode.food,
      icon: Icons.cake_outlined,
      concernTags: ['added_sugar'],
      keywords: [
        'sugar',
        'sucrose',
        'corn syrup',
        'high fructose',
        'hfcs',
        'dextrose',
        'glucose syrup',
        'maltose',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_palm_oil',
      label: 'Palm Oil',
      mode: ProductMode.food,
      icon: Icons.eco_outlined,
      concernTags: [],
      keywords: [
        'palm oil',
        'palmolein',
        'palm kernel',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_msg',
      label: 'MSG',
      mode: ProductMode.food,
      icon: Icons.biotech_outlined,
      concernTags: ['flavor_enhancer'],
      keywords: [
        'msg',
        'monosodium glutamate',
        'e621',
        'ins 621',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_food_sweeteners',
      label: 'Artificial Sweeteners',
      mode: ProductMode.food,
      icon: Icons.no_food_outlined,
      concernTags: ['sweetener'],
      keywords: [
        'aspartame',
        'sucralose',
        'acesulfame',
        'saccharin',
        'e950',
        'e951',
        'e954',
        'e955',
      ],
    ),
  ];

  static const List<PersonalAvoidItem> cosmeticItems = [
    PersonalAvoidItem(
      id: 'avoid_cosmetic_sulfates',
      label: 'Sulfates / SLS',
      mode: ProductMode.cosmetic,
      icon: Icons.bubble_chart_outlined,
      concernTags: ['sulfate', 'harsh_surfactant'],
      keywords: [
        'sulfate',
        'sulphate',
        'sls',
        'sles',
        'sodium lauryl',
        'sodium laureth',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_parabens',
      label: 'Parabens',
      mode: ProductMode.cosmetic,
      icon: Icons.science_outlined,
      concernTags: ['paraben'],
      keywords: [
        'paraben',
        'methylparaben',
        'propylparaben',
        'butylparaben',
        'ethylparaben',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_fragrance',
      label: 'Fragrance',
      mode: ProductMode.cosmetic,
      icon: Icons.filter_vintage_outlined,
      concernTags: ['fragrance'],
      keywords: [
        'fragrance',
        'parfum',
        'perfume',
        'aroma',
        'limonene',
        'linalool',
        'essential oil',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_drying_alcohol',
      label: 'Drying Alcohol',
      mode: ProductMode.cosmetic,
      icon: Icons.opacity_outlined,
      concernTags: ['drying_alcohol'],
      keywords: [
        'alcohol denat',
        'denatured alcohol',
        'sd alcohol',
        'isopropyl alcohol',
        'ethanol',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_silicones',
      label: 'Silicones',
      mode: ProductMode.cosmetic,
      icon: Icons.layers_outlined,
      concernTags: ['silicone'],
      keywords: [
        'dimethicone',
        'cyclopentasiloxane',
        'cyclomethicone',
        'siloxane',
        'methicone',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_mineral_oil',
      label: 'Mineral Oil',
      mode: ProductMode.cosmetic,
      icon: Icons.water_drop_outlined,
      concernTags: ['mineral_oil'],
      keywords: [
        'mineral oil',
        'paraffinum liquidum',
        'petrolatum',
        'petroleum jelly',
      ],
    ),
    PersonalAvoidItem(
      id: 'avoid_cosmetic_retinoids_acids',
      label: 'Strong Acids / Retinoids',
      mode: ProductMode.cosmetic,
      icon: Icons.bolt_outlined,
      concernTags: ['retinoid', 'acid'],
      keywords: [
        'retinol',
        'retinyl',
        'tretinoin',
        'glycolic acid',
        'salicylic acid',
      ],
    ),
  ];

  static const List<PersonalAvoidItem> all = [
    ...foodItems,
    ...cosmeticItems,
  ];

  /// Returns all user-flagged items detected inside [result], including
  /// optional [customKeywords] added in Settings.
  /// Checked dynamically so toggling sensitivities in Settings takes effect
  /// immediately on both new scans and past History reports.
  static List<PersonalAvoidMatch> findMatches({
    required ScanAnalysisResult result,
    required Set<String> activeAvoidIds,
    List<String> customKeywords = const [],
  }) {
    if (activeAvoidIds.isEmpty && customKeywords.isEmpty) return const [];

    final activeRules = all
        .where(
          (item) =>
              item.mode == result.mode && activeAvoidIds.contains(item.id),
        )
        .toList(growable: false);

    final matches = <PersonalAvoidMatch>[];
    final allergenText = (result.allergenNotice ?? '').toLowerCase();

    for (final rule in activeRules) {
      final matchedNames = <String>[];
      final seenNames = <String>{};

      for (final ingredient in result.allIngredients) {
        final hasConcern = ingredient.concerns
            .any((tag) => rule.concernTags.contains(tag.toLowerCase()));

        final haystack =
            '${ingredient.displayName} ${ingredient.originalText} ${ingredient.matchedName ?? ''}'
                .toLowerCase();

        final hasKeyword =
            rule.keywords.any((kw) => haystack.contains(kw.toLowerCase()));

        if (hasConcern || hasKeyword) {
          final key = ingredient.displayName.toLowerCase();
          if (seenNames.add(key)) {
            matchedNames.add(ingredient.displayName);
          }
        }
      }

      if (matchedNames.isEmpty &&
          allergenText.isNotEmpty &&
          rule.keywords.any((kw) => allergenText.contains(kw.toLowerCase()))) {
        matchedNames.add('Label Allergen Notice');
      }

      if (matchedNames.isNotEmpty) {
        matches.add(
          PersonalAvoidMatch(
            rule: rule,
            matchedIngredients: matchedNames,
          ),
        );
      }
    }

    for (final rawKw in customKeywords) {
      final kw = rawKw.trim();
      if (kw.isEmpty) continue;
      final lowerKw = kw.toLowerCase();
      final matchedNames = <String>[];
      final seenNames = <String>{};

      for (final ingredient in result.allIngredients) {
        final haystack =
            '${ingredient.displayName} ${ingredient.originalText} ${ingredient.matchedName ?? ''}'
                .toLowerCase();
        if (haystack.contains(lowerKw)) {
          final key = ingredient.displayName.toLowerCase();
          if (seenNames.add(key)) {
            matchedNames.add(ingredient.displayName);
          }
        }
      }

      if (matchedNames.isEmpty && allergenText.contains(lowerKw)) {
        matchedNames.add('Label Allergen Notice');
      }

      if (matchedNames.isNotEmpty) {
        matches.add(
          PersonalAvoidMatch(
            rule: PersonalAvoidItem(
              id: 'custom_$lowerKw',
              label: kw,
              mode: result.mode,
              icon: Icons.label_important_outline_rounded,
              concernTags: const [],
              keywords: [lowerKw],
            ),
            matchedIngredients: matchedNames,
          ),
        );
      }
    }

    return matches;
  }
}
