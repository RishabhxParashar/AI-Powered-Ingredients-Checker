import 'package:flutter/foundation.dart';

/// Multiplier and optional explanation returned by [CategoryRuleWeights].
@immutable
class CategoryAdjustment {
  const CategoryAdjustment({
    required this.multiplier,
    this.note,
  });

  final double multiplier;
  final String? note;
}

/// Applies category-specific scoring rules on top of baseline ingredient weights.
///
/// Examples:
/// - Baby Food strictly penalizes added sugars, preservatives, artificial dyes,
///   and sodium.
/// - Sauces & Condiments are slightly more forgiving of preservatives/sodium.
/// - Skincare / Serums penalize drying alcohols and fragrance more steeply than
///   Body Care.
/// - Baby Care applies pediatric gentleness rules (penalizing retinoids,
///   fragrance, harsh surfactants, drying alcohols).
class CategoryRuleWeights {
  const CategoryRuleWeights._();

  static final Map<String, Map<String, (double, String)>> _penaltyRules = {
    // -------------------------------------------------------------------------
    // FOOD CATEGORIES
    // -------------------------------------------------------------------------
    'food_baby_food': {
      'added_sugar': (1.8, 'Stricter penalty for added sugar in Baby Food'),
      'artificial_sweetener': (2.0, 'Avoid artificial sweeteners for infants'),
      'preservative': (1.8, 'Stricter preservative limit for Baby Food'),
      'artificial_color': (2.0, 'Synthetic dyes carry extra risk in Baby Food'),
      'artificial_flavor': (1.7, 'Synthetic flavors discouraged for infants'),
      'sodium': (1.8, 'Extra penalty for sodium in Baby Food'),
      'trans_fat': (2.0, 'Zero tolerance for trans fats in Baby Food'),
      'flavor_enhancer': (1.9, 'MSG/enhancers penalized strictly in Baby Food'),
      'ultra_processed': (1.5, 'Ultra-processed additive penalized in Baby Food'),
    },
    'food_snacks_chips': {
      'trans_fat': (1.4, 'Extra penalty for trans fats in everyday snacks'),
      'saturated_fat': (1.25, 'Frying oils carry extra weight in Snacks'),
      'sodium': (1.2, 'Elevated sodium impact for Snacks & Chips'),
      'flavor_enhancer': (1.25, 'Flavor enhancers penalized in Snacks'),
    },
    'food_beverages': {
      'added_sugar': (1.5, 'Liquid sugars spike faster in Beverages'),
      'artificial_sweetener': (1.3, 'High sweetener exposure in Beverages'),
      'preservative': (1.3, 'Acidic drinks + preservatives heighten risk'),
      'artificial_color': (1.3, 'Synthetic dyes penalized in Beverages'),
    },
    'food_dairy_alternatives': {
      'added_sugar': (1.35, 'Hidden sugars penalized in Dairy & Alternatives'),
      'thickener': (1.25, 'Extra penalty for heavy gums/thickeners'),
      'artificial_sweetener': (1.3, 'Sweeteners penalized in daily dairy'),
    },
    'food_biscuits_bakery': {
      'trans_fat': (1.5, 'Trans fats strictly penalized in Bakery'),
      'saturated_fat': (1.25, 'Palm oil weight elevated in Biscuits & Bakery'),
      'added_sugar': (1.3, 'High sugar density in Biscuits & Bakery'),
      'refined_carb': (1.2, 'Refined flour carries extra weight in Bakery'),
    },
    'food_sauces_condiments': {
      'preservative': (0.85, 'Small serving size moderates preservative weight'),
      'sodium': (0.85, 'Small serving size moderates sodium weight'),
      'added_sugar': (1.15, 'Hidden sugars tracked in Sauces & Condiments'),
    },
    'food_packaged_meals': {
      'sodium': (1.35, 'Full-meal sodium load penalized more steeply'),
      'preservative': (1.3, 'High preservative exposure in Packaged Meals'),
      'trans_fat': (1.4, 'Trans fats penalized in Packaged Meals'),
      'ultra_processed': (1.25, 'Heavy processing weight for Packaged Meals'),
    },
    'food_health_supplements': {
      'artificial_color': (1.6, 'Unnecessary synthetic dyes in Supplements'),
      'artificial_sweetener': (1.4, 'Daily sweetener fillers penalized'),
      'added_sugar': (1.5, 'Added sugar penalized in Health Supplements'),
      'preservative': (1.35, 'Unneeded preservatives in Supplements'),
    },

    // -------------------------------------------------------------------------
    // COSMETIC CATEGORIES
    // -------------------------------------------------------------------------
    'cosmetic_skincare_serums': {
      'drying_alcohol': (1.6, 'Drying alcohols harm leave-on facial skin'),
      'fragrance': (1.5, 'Leave-on serums penalize fragrance more steeply'),
      'allergen': (1.4, 'Facial leave-on risk for known allergens'),
      'harsh_surfactant': (1.6, 'Harsh surfactants should not sit on skin'),
      'paraben': (1.3, 'Leave-on exposure increases paraben weight'),
    },
    'cosmetic_haircare_shampoo': {
      'sulfate': (1.3, 'Sulfates strip scalp oils & color-treated hair'),
      'silicone': (1.25, 'Silicones can cause buildup on scalp & strands'),
      'drying_alcohol': (1.25, 'Drying alcohols contribute to brittle hair'),
      'fragrance': (0.95, 'Rinse-off slightly moderates fragrance risk'),
    },
    'cosmetic_sunscreen': {
      'chemical_uv_filter': (1.5, 'Stricter UV filter safety rules in Sunscreen'),
      'reef_concern': (1.6, 'Elevated penalty for reef-harming UV filters'),
      'fragrance': (1.3, 'Fragrance increases photosensitivity risk'),
      'drying_alcohol': (1.3, 'Alcohol weakens barrier under UV exposure'),
    },
    'cosmetic_makeup': {
      'pigment': (1.3, 'Strict purity checks for makeup powders/pigments'),
      'paraben': (1.3, 'Long-wear makeup increases exposure'),
      'phthalate': (1.4, 'Phthalates penalized steeply in Makeup'),
      'occlusive': (1.2, 'Heavy occlusives can clog pores under makeup'),
    },
    'cosmetic_body_care': {
      'fragrance': (0.85, 'Slightly gentler fragrance rule for Body Care'),
      'drying_alcohol': (0.85, 'Lower sensitivity rule than facial serums'),
      'phthalate': (1.3, 'Phthalates still strongly penalized in Body Care'),
      'paraben': (1.2, 'Broad body surface area increases paraben weight'),
    },
    'cosmetic_baby_care': {
      'fragrance': (2.0, 'Fragrance strongly penalized for delicate baby skin'),
      'allergen': (1.9, 'Strict allergen protection for Baby Care'),
      'drying_alcohol': (1.9, 'Drying alcohols unsuitable for babies'),
      'paraben': (1.8, 'Strict paraben penalty in Baby Care'),
      'sulfate': (1.8, 'Harsh sulfates irritate baby skin and eyes'),
      'potent_active': (2.0, 'Strong exfoliants/retinoids avoided in Baby Care'),
      'preservative': (1.5, 'Extra preservative caution for Baby Care'),
    },
  };

  static final Map<String, Map<String, double>> _bonusRules = {
    'cosmetic_sunscreen': {'uv_filter': 1.35},
    'cosmetic_skincare_serums': {'barrier_repair': 1.25, 'active': 1.15},
    'cosmetic_baby_care': {'gentle': 1.35, 'soothing': 1.25},
    'food_baby_food': {'whole_grain': 1.2, 'whole_food': 1.25},
    'food_health_supplements': {'vitamin': 1.25, 'antioxidant': 1.2},
  };

  /// Returns the effective multiplier for a negative (moderate/bad) or
  /// positive (good) ingredient given the active category and concern tags.
  static CategoryAdjustment evaluate({
    required String categoryId,
    required List<String> concernTags,
    required bool isNegative,
  }) {
    if (concernTags.isEmpty) {
      return const CategoryAdjustment(multiplier: 1.0);
    }

    if (isNegative) {
      final rules = _penaltyRules[categoryId];
      if (rules == null) return const CategoryAdjustment(multiplier: 1.0);

      double strongest = 1.0;
      String? note;
      bool matched = false;

      for (final tag in concernTags) {
        final rule = rules[tag];
        if (rule == null) continue;
        final (double m, String reason) = rule;
        if (!matched || (m - 1.0).abs() > (strongest - 1.0).abs()) {
          strongest = m;
          note = reason;
          matched = true;
        }
      }
      return CategoryAdjustment(multiplier: strongest, note: note);
    }

    final bonus = _bonusRules[categoryId];
    if (bonus == null) return const CategoryAdjustment(multiplier: 1.0);

    double bestBonus = 1.0;
    for (final tag in concernTags) {
      final m = bonus[tag];
      if (m != null && m > bestBonus) {
        bestBonus = m;
      }
    }
    return CategoryAdjustment(multiplier: bestBonus);
  }
}
