import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/preferences_repository.dart';

/// One-time App Introduction + 5-step visual walkthrough for first-time users.
/// Also supports replay from Settings (`isReplay: true`), popping cleanly back
/// instead of replacing the navigation stack.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.isReplay = false,
  });

  final bool isReplay;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // Page 0 = Welcome intro, Pages 1..5 = 5-step walkthrough.
  static const int _totalPages = 6;

  bool get _isLastPage => _currentPage == _totalPages - 1;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _complete({bool openAvoidSettings = false}) async {
    HapticFeedback.lightImpact();
    final prefs = context.read<PreferencesRepository>();
    await prefs.saveOnboardingCompleted(true);
    if (!mounted) return;

    if (widget.isReplay) {
      Navigator.of(context).pop(openAvoidSettings);
      return;
    }

    Navigator.of(context).pushReplacementNamed(
      AppRoutes.home,
      arguments: openAvoidSettings ? 2 : 0,
    );
  }

  void _nextPage() {
    HapticFeedback.selectionClick();
    if (_isLastPage) {
      _complete();
      return;
    }
    _pageController.nextPage(
      duration: AppConstants.animMedium,
      curve: Curves.easeOutCubic,
    );
  }

  void _prevPage() {
    if (_currentPage == 0) return;
    HapticFeedback.selectionClick();
    _pageController.previousPage(
      duration: AppConstants.animMedium,
      curve: Curves.easeOutCubic,
    );
  }

  Color _accentForPage(PureCheckColors colors, int page) {
    return switch (page) {
      2 => colors.cosmeticAccent,
      3 => colors.safe,
      4 => colors.safe,
      5 => colors.caution,
      _ => colors.safe,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    final activeAccent = _accentForPage(colors, _currentPage);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with subtle Back / Skip controls.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceMd,
                AppConstants.spaceSm,
                AppConstants.spaceMd,
                0,
              ),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    if (_currentPage > 0)
                      IconButton(
                        tooltip: 'Previous step',
                        onPressed: _prevPage,
                        icon: const Icon(Icons.arrow_back_rounded),
                      )
                    else
                      const SizedBox(width: 48),
                    const Spacer(),
                    if (!_isLastPage)
                      TextButton(
                        onPressed: _complete,
                        child: Text(
                          'Skip',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
            ),

            // Paged intro & 5-step walkthrough content.
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                },
                children: [
                  _IntroWelcomePage(colors: colors),
                  _WalkthroughStepPage(
                    stepNumber: 1,
                    title: 'Choose Food or Cosmetics',
                    description:
                        'Switch mode at the top of Home so PureCheck applies the right ingredient dictionary for what you are scanning.',
                    accent: colors.safe,
                    accentSoft: colors.safeContainer,
                    visual: _StepVisualCard(
                      accent: colors.safe,
                      accentSoft: colors.safeContainer,
                      children: [
                        _MiniModeRow(colors: colors),
                      ],
                    ),
                  ),
                  _WalkthroughStepPage(
                    stepNumber: 2,
                    title: 'Pick a Product Category',
                    description:
                        'Select a category like Snacks, Baby Food, Skincare, or Sunscreen to tailor safety penalties accurately.',
                    accent: colors.cosmeticAccent,
                    accentSoft: colors.cosmeticContainer,
                    visual: _StepVisualCard(
                      accent: colors.cosmeticAccent,
                      accentSoft: colors.cosmeticContainer,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            _MiniPill(
                              icon: Icons.cookie_outlined,
                              label: 'Snacks',
                              color: colors.safe,
                            ),
                            _MiniPill(
                              icon: Icons.child_care_rounded,
                              label: 'Baby Food',
                              color: colors.caution,
                            ),
                            _MiniPill(
                              icon: Icons.spa_outlined,
                              label: 'Skincare',
                              color: colors.cosmeticAccent,
                              selected: true,
                            ),
                            _MiniPill(
                              icon: Icons.wb_sunny_outlined,
                              label: 'Sunscreen',
                              color: colors.cosmeticAccent,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _WalkthroughStepPage(
                    stepNumber: 3,
                    title: 'Scan the Back Label',
                    description:
                        'Frame the ingredients list with your camera — or pick a photo from Gallery or paste text manually.',
                    accent: colors.safe,
                    accentSoft: colors.safeContainer,
                    visual: _StepVisualCard(
                      accent: colors.safe,
                      accentSoft: colors.safeContainer,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusMd),
                            border: Border.all(
                              color: colors.safe.withValues(alpha: 0.6),
                              width: 1.8,
                            ),
                          ),
                          child: Column(
                            children: [
                              Icon(
                                Icons.document_scanner_rounded,
                                size: 40,
                                color: colors.safe,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Ingredients: Whole Oats, Sugar, ...',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _MiniIconBadge(
                              icon: Icons.camera_alt_outlined,
                              label: 'Camera',
                              color: colors.safe,
                            ),
                            const SizedBox(width: 14),
                            _MiniIconBadge(
                              icon: Icons.photo_library_outlined,
                              label: 'Gallery',
                              color: colors.safe,
                            ),
                            const SizedBox(width: 14),
                            _MiniIconBadge(
                              icon: Icons.edit_note_rounded,
                              label: 'Paste',
                              color: colors.safe,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _WalkthroughStepPage(
                    stepNumber: 4,
                    title: 'Tap "See Results"',
                    description:
                        'PureCheck extracts and cleans ingredients automatically. You can optionally tweak text — or just tap See Results.',
                    accent: colors.safe,
                    accentSoft: colors.safeContainer,
                    visual: _StepVisualCard(
                      accent: colors.safe,
                      accentSoft: colors.safeContainer,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          alignment: WrapAlignment.center,
                          children: const [
                            _MiniChip(text: 'Whole Oats'),
                            _MiniChip(text: 'Palm Oil'),
                            _MiniChip(text: 'Citric Acid'),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: colors.safe,
                            borderRadius:
                                BorderRadius.circular(AppConstants.radiusPill),
                            boxShadow: [
                              BoxShadow(
                                color: colors.safe.withValues(alpha: 0.32),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'See Results',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 17,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _WalkthroughStepPage(
                    stepNumber: 5,
                    title: 'Read Your Safety Score',
                    description:
                        'Get a clear 0–100 score, allergen warnings, and tap any ingredient to see why it matters. Everything stays offline.',
                    accent: colors.safe,
                    accentSoft: colors.safeContainer,
                    visual: _StepVisualCard(
                      accent: colors.safe,
                      accentSoft: colors.safeContainer,
                      children: [
                        Container(
                          width: 78,
                          height: 78,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.surface,
                            border: Border.all(
                              color: colors.safe,
                              width: 6,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '84',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: colors.safe,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Grade B • Safe Choice',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.safe,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 15,
                              color: colors.caution,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Personal allergen alerts shown first',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    footer: TextButton.icon(
                      onPressed: () => _complete(openAvoidSettings: true),
                      icon: Icon(
                        Icons.shield_outlined,
                        size: 17,
                        color: colors.avoid,
                      ),
                      label: Text(
                        'Set up Personal Avoid List (Optional)',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.avoid,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom indicator dots + primary action button.
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spaceXl,
                AppConstants.spaceSm,
                AppConstants.spaceXl,
                AppConstants.spaceXl,
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_totalPages, (index) {
                      final selected = index == _currentPage;
                      return AnimatedContainer(
                        duration: AppConstants.animFast,
                        curve: Curves.easeOutCubic,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: selected ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: selected
                              ? activeAccent
                              : colors.cardBorder,
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusPill),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: AppConstants.spaceLg),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: activeAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(AppConstants.radiusLg),
                        ),
                      ),
                      onPressed: _nextPage,
                      icon: Icon(
                        _isLastPage
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                      label: Text(
                        _isLastPage
                            ? (widget.isReplay ? 'Done' : 'Get Started')
                            : (_currentPage == 0
                                ? 'How It Works (5 Steps)'
                                : 'Next Step'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroWelcomePage extends StatelessWidget {
  const _IntroWelcomePage({required this.colors});

  final PureCheckColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spaceXl),
      child: Column(
        children: [
          const SizedBox(height: AppConstants.spaceXl),
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: colors.safe.withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/images/purecheck_logo.png',
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
              ),
            ),
          ),
          const SizedBox(height: AppConstants.spaceLg),
          Text(
            'Welcome to PureCheck',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppConstants.spaceSm),
          Text(
            "Know what's really inside your food & cosmetics in seconds — without internet or accounts.",
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: AppConstants.spaceXl),
          _BenefitTile(
            icon: Icons.wifi_off_rounded,
            color: colors.safe,
            bg: colors.safeContainer,
            title: '100% Offline & Private',
            subtitle: 'Scans run completely on your phone. Zero cloud uploads.',
          ),
          const SizedBox(height: AppConstants.spaceMd),
          _BenefitTile(
            icon: Icons.speed_rounded,
            color: colors.cosmeticAccent,
            bg: colors.cosmeticContainer,
            title: 'Instant Safety Score',
            subtitle: 'Clear 0–100 ratings tailored to each product category.',
          ),
          const SizedBox(height: AppConstants.spaceMd),
          _BenefitTile(
            icon: Icons.shield_outlined,
            color: colors.caution,
            bg: colors.cautionContainer,
            title: 'Personal Allergen Alerts',
            subtitle: 'Flag dairy, gluten, parabens, or any custom ingredient.',
          ),
          const SizedBox(height: AppConstants.spaceLg),
        ],
      ),
    );
  }
}

class _BenefitTile extends StatelessWidget {
  const _BenefitTile({
    required this.icon,
    required this.color,
    required this.bg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final Color bg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spaceMd),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusLg),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: AppConstants.spaceMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalkthroughStepPage extends StatelessWidget {
  const _WalkthroughStepPage({
    required this.stepNumber,
    required this.title,
    required this.description,
    required this.accent,
    required this.accentSoft,
    required this.visual,
    this.footer,
  });

  final int stepNumber;
  final String title;
  final String description;
  final Color accent;
  final Color accentSoft;
  final Widget visual;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spaceXl),
      child: Column(
        children: [
          const SizedBox(height: AppConstants.spaceLg),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: accentSoft,
              borderRadius: BorderRadius.circular(AppConstants.radiusPill),
            ),
            child: Text(
              'STEP $stepNumber OF 5',
              style: theme.textTheme.labelMedium?.copyWith(
                color: accent,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: AppConstants.spaceXl),
          visual,
          const SizedBox(height: AppConstants.spaceXl),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: AppConstants.spaceSm),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.textSecondary,
              height: 1.45,
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: AppConstants.spaceMd),
            footer!,
          ],
          const SizedBox(height: AppConstants.spaceLg),
        ],
      ),
    );
  }
}

class _StepVisualCard extends StatelessWidget {
  const _StepVisualCard({
    required this.accent,
    required this.accentSoft,
    required this.children,
  });

  final Color accent;
  final Color accentSoft;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spaceLg,
        vertical: AppConstants.spaceXl,
      ),
      decoration: BoxDecoration(
        color: accentSoft.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.32 : 0.65,
        ),
        borderRadius: BorderRadius.circular(AppConstants.radiusXl),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class _MiniModeRow extends StatelessWidget {
  const _MiniModeRow({required this.colors});

  final PureCheckColors colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: colors.safe,
                borderRadius: BorderRadius.circular(AppConstants.radiusPill),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.restaurant_rounded, size: 17, color: Colors.white),
                  SizedBox(width: 6),
                  Text(
                    'Food',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.spa_outlined,
                    size: 17,
                    color: colors.cosmeticAccent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Cosmetics',
                    style: TextStyle(
                      color: colors.cosmeticAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({
    required this.icon,
    required this.label,
    required this.color,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: selected ? color : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
        border: Border.all(
          color: selected ? color : color.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: selected ? Colors.white : color),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: selected ? Colors.white : theme.colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniIconBadge extends StatelessWidget {
  const _MiniIconBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.pureCheckColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppConstants.radiusPill),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
