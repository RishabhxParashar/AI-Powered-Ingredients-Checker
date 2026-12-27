import 'package:material_ui/material_ui.dart';

/// Core brand and semantic safety palette for PureCheck.
class AppColors {
  const AppColors._();

  // Semantic Safety Score colors (exact design spec).
  static const Color safe = Color(0xFF10B981); // Emerald Green
  static const Color caution = Color(0xFFF59E0B); // Amber
  static const Color avoid = Color(0xFFEF4444); // Coral Red

  // Primary brand accents derived from Emerald Green for cohesive visual identity.
  static const Color primary = Color(0xFF10B981);
  static const Color primaryDark = Color(0xFF059669);
  static const Color secondaryCosmetic = Color(0xFF6366F1); // Calm Indigo for Cosmetics mode

  // Light mode neutral surfaces.
  static const Color lightBackground = Color(0xFFF6F8F7);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceMuted = Color(0xFFEEF2F0);
  static const Color lightBorder = Color(0xFFE0E7E4);
  static const Color lightTextPrimary = Color(0xFF0F172A);
  static const Color lightTextSecondary = Color(0xFF52606D);

  // Dark mode neutral surfaces.
  static const Color darkBackground = Color(0xFF0B1110);
  static const Color darkSurface = Color(0xFF141E1B);
  static const Color darkSurfaceMuted = Color(0xFF1C2925);
  static const Color darkBorder = Color(0xFF263833);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
}

/// Theme-aware extension providing PureCheck semantic colors and surface tokens.
/// Access via `context.pureCheckColors`.
@immutable
class PureCheckColors extends ThemeExtension<PureCheckColors> {
  const PureCheckColors({
    required this.safe,
    required this.safeContainer,
    required this.caution,
    required this.cautionContainer,
    required this.avoid,
    required this.avoidContainer,
    required this.cosmeticAccent,
    required this.cosmeticContainer,
    required this.cardBorder,
    required this.surfaceMuted,
    required this.textSecondary,
    required this.shadowColor,
  });

  final Color safe;
  final Color safeContainer;
  final Color caution;
  final Color cautionContainer;
  final Color avoid;
  final Color avoidContainer;
  final Color cosmeticAccent;
  final Color cosmeticContainer;
  final Color cardBorder;
  final Color surfaceMuted;
  final Color textSecondary;
  final Color shadowColor;

  static const PureCheckColors light = PureCheckColors(
    safe: AppColors.safe,
    safeContainer: Color(0xFFE6F8F1),
    caution: AppColors.caution,
    cautionContainer: Color(0xFFFEF3DC),
    avoid: AppColors.avoid,
    avoidContainer: Color(0xFFFDE8E8),
    cosmeticAccent: AppColors.secondaryCosmetic,
    cosmeticContainer: Color(0xFFEEF0FF),
    cardBorder: AppColors.lightBorder,
    surfaceMuted: AppColors.lightSurfaceMuted,
    textSecondary: AppColors.lightTextSecondary,
    shadowColor: Color(0x140F172A),
  );

  static const PureCheckColors dark = PureCheckColors(
    safe: Color(0xFF34D399),
    safeContainer: Color(0xFF0E2F24),
    caution: Color(0xFFFBBF24),
    cautionContainer: Color(0xFF33250B),
    avoid: Color(0xFFF87171),
    avoidContainer: Color(0xFF351517),
    cosmeticAccent: Color(0xFF818CF8),
    cosmeticContainer: Color(0xFF1E2244),
    cardBorder: AppColors.darkBorder,
    surfaceMuted: AppColors.darkSurfaceMuted,
    textSecondary: AppColors.darkTextSecondary,
    shadowColor: Color(0x40000000),
  );

  @override
  PureCheckColors copyWith({
    Color? safe,
    Color? safeContainer,
    Color? caution,
    Color? cautionContainer,
    Color? avoid,
    Color? avoidContainer,
    Color? cosmeticAccent,
    Color? cosmeticContainer,
    Color? cardBorder,
    Color? surfaceMuted,
    Color? textSecondary,
    Color? shadowColor,
  }) {
    return PureCheckColors(
      safe: safe ?? this.safe,
      safeContainer: safeContainer ?? this.safeContainer,
      caution: caution ?? this.caution,
      cautionContainer: cautionContainer ?? this.cautionContainer,
      avoid: avoid ?? this.avoid,
      avoidContainer: avoidContainer ?? this.avoidContainer,
      cosmeticAccent: cosmeticAccent ?? this.cosmeticAccent,
      cosmeticContainer: cosmeticContainer ?? this.cosmeticContainer,
      cardBorder: cardBorder ?? this.cardBorder,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      textSecondary: textSecondary ?? this.textSecondary,
      shadowColor: shadowColor ?? this.shadowColor,
    );
  }

  @override
  PureCheckColors lerp(covariant ThemeExtension<PureCheckColors>? other, double t) {
    if (other is! PureCheckColors) return this;
    return PureCheckColors(
      safe: Color.lerp(safe, other.safe, t)!,
      safeContainer: Color.lerp(safeContainer, other.safeContainer, t)!,
      caution: Color.lerp(caution, other.caution, t)!,
      cautionContainer: Color.lerp(cautionContainer, other.cautionContainer, t)!,
      avoid: Color.lerp(avoid, other.avoid, t)!,
      avoidContainer: Color.lerp(avoidContainer, other.avoidContainer, t)!,
      cosmeticAccent: Color.lerp(cosmeticAccent, other.cosmeticAccent, t)!,
      cosmeticContainer: Color.lerp(cosmeticContainer, other.cosmeticContainer, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
    );
  }
}

extension PureCheckThemeContext on BuildContext {
  PureCheckColors get pureCheckColors =>
      Theme.of(this).extension<PureCheckColors>() ?? PureCheckColors.light;
}
