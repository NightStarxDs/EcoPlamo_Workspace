import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'eco_bottom_nav.dart';

class EcoResponsiveBody extends StatelessWidget {
  static const double breakpoint = ecoResponsiveBreakpoint;

  final Widget child;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onScanTap;
  final String centerLabel;
  final SolarIconData centerIcon;

  const EcoResponsiveBody({
    super.key,
    required this.child,
    required this.currentIndex,
    required this.onTap,
    this.onScanTap,
    this.centerLabel = 'Ajukan',
    this.centerIcon = SolarIcons.leafBold,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) return child;

        final extended = constraints.maxWidth >= 1200;
        return Row(
          children: [
            _EcoSideNavigation(
              currentIndex: currentIndex,
              onTap: onTap,
              onScanTap: onScanTap,
              centerLabel: centerLabel,
              centerIcon: centerIcon,
              extended: extended,
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: child,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EcoSideNavigation extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onScanTap;
  final String centerLabel;
  final SolarIconData centerIcon;
  final bool extended;

  const _EcoSideNavigation({
    required this.currentIndex,
    required this.onTap,
    required this.onScanTap,
    required this.centerLabel,
    required this.centerIcon,
    required this.extended,
  });

  static const _items = [
    (SolarIcons.homeBold, SolarIcons.homeBold, 'Home'),
    (SolarIcons.bookBold, SolarIcons.bookBold, 'Katalog'),
    (SolarIcons.documentTextBold, SolarIcons.documentTextBold, 'Info'),
    (SolarIcons.userBold, SolarIcons.userBold, 'Profile'),
  ];

  @override
  State<_EcoSideNavigation> createState() => _EcoSideNavigationState();
}

class _EcoSideNavigationState extends State<_EcoSideNavigation> {
  int? _pressedIndex;
  bool _centerPressed = false;

  static const Duration _kAnimDuration = Duration(milliseconds: 200);
  static const Curve _kAnimCurve = Curves.easeOutCubic;

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  Duration get _duration => _reduceMotion ? Duration.zero : _kAnimDuration;

  @override
  Widget build(BuildContext context) {
    final extended = widget.extended;
    return Container(
      width: extended ? 232 : 80,
      decoration: BoxDecoration(
        color: AppColors.figmaSurface,
        border: Border(right: BorderSide(color: AppColors.borderLight)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: extended ? 20 : 0,
                vertical: 22,
              ),
              child: extended
                  ? Row(
                      children: [
                        const SolarIcon(SolarIcons.leafBold, color: AppColors.primary),
                        const SizedBox(width: 10),
                        Text(
                          'Eco Plamo',
                          style: AppTypography.h3(color: AppColors.primary),
                        ),
                      ],
                    )
                  : const SolarIcon(
                      SolarIcons.leafBold,
                      color: AppColors.primary,
                      size: 28,
                    ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 12),
            for (var index = 0; index < _EcoSideNavigation._items.length; index++)
              _buildItem(index, _EcoSideNavigation._items[index]),
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: 8,
                horizontal: extended ? 16 : 12,
              ),
              child: Tooltip(
                message: widget.centerLabel,
                child: extended
                    ? SizedBox(
                        width: double.infinity,
                        child: _buildCenterButton(extended: true),
                      )
                    : _buildCenterButton(extended: false),
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterButton({required bool extended}) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _centerPressed = true),
      onTapUp: (_) {
        setState(() => _centerPressed = false);
        if (widget.onScanTap != null) {
          widget.onScanTap!();
        } else {
          widget.onTap(2);
        }
      },
      onTapCancel: () => setState(() => _centerPressed = false),
      child: AnimatedScale(
        scale: _centerPressed ? 0.96 : 1.0,
        duration: _duration,
        curve: _kAnimCurve,
        child: extended
            ? FilledButton.icon(
                onPressed: null, // GestureDetector handles tap
                icon: SolarIcon(widget.centerIcon),
                label: Text(widget.centerLabel),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size.fromHeight(48),
                ),
              )
            : IconButton.filled(
                onPressed: null,
                icon: SolarIcon(widget.centerIcon),
                color: Colors.white,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size(48, 48),
                ),
              ),
      ),
    );
  }

  Widget _buildItem(int index, (SolarIconData, SolarIconData, String) item) {
    final selected = widget.currentIndex == index;
    final isPressed = _pressedIndex == index;
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    final navIndex = index < 2 ? index : index + 1;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: widget.extended ? 12 : 8,
        vertical: 3,
      ),
      child: Tooltip(
        message: item.$3,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTapDown: (_) => setState(() => _pressedIndex = index),
            onTapUp: (_) {
              setState(() => _pressedIndex = null);
              widget.onTap(navIndex);
            },
            onTapCancel: () => setState(() => _pressedIndex = null),
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: _duration,
              curve: _kAnimCurve,
              height: 52,
              decoration: BoxDecoration(
                color: selected ? AppColors.primaryLight : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AnimatedScale(
                scale: isPressed ? 0.97 : 1.0,
                duration: _duration,
                curve: _kAnimCurve,
                child: Row(
                  mainAxisAlignment: widget.extended
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 14),
                    AnimatedSwitcher(
                      duration: _duration,
                      switchInCurve: _kAnimCurve,
                      switchOutCurve: _kAnimCurve,
                      transitionBuilder: (child, animation) {
                        return FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.85, end: 1.0)
                                .animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: SolarIcon(
                        selected ? item.$2 : item.$1,
                        key: ValueKey(selected),
                        color: color,
                        size: 23,
                      ),
                    ),
                    if (widget.extended) ...[
                      const SizedBox(width: 14),
                      AnimatedDefaultTextStyle(
                        duration: _duration,
                        curve: _kAnimCurve,
                        style: AppTypography.bodyMedium(color: color).copyWith(
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        child: Text(item.$3),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
