import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

const double ecoResponsiveBreakpoint = 720;
const Duration _kNavAnimDuration = Duration(milliseconds: 220);
const Curve _kNavAnimCurve = Curves.easeOutCubic;

/// Bottom Navigation Bar Eco Plamo — animasi profesional & karakteristik khas.
/// - 5 Item: Home, Katalog, Ajukan Setoran (Floating Center), Info, Profile
/// - Icon transisi outline→filled dengan scale + fade
/// - Indikator aktif pill hijau dengan lebar animasi
/// - Tombol tengah floating dengan shadow & scale press
/// - Hormati preferensi reduce motion
class EcoBottomNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback? onScanTap;
  final String centerLabel;
  final SolarIconData centerIcon;

  const EcoBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.onScanTap,
    this.centerLabel = 'Ajukan',
    this.centerIcon = SolarIcons.leafBold,
  });

  @override
  State<EcoBottomNavBar> createState() => _EcoBottomNavBarState();
}

class _EcoBottomNavBarState extends State<EcoBottomNavBar> {
  int? _pressedIndex;
  bool _centerPressed = false;

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  Duration get _duration => _reduceMotion ? Duration.zero : _kNavAnimDuration;

  /// Layar HP kecil (<380px logical): nav lebih ramping agar tidak sempit.
  bool get _compact => MediaQuery.sizeOf(context).width < 380;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= ecoResponsiveBreakpoint) {
      return const SizedBox.shrink();
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.figmaSurface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: _compact ? 62 : 72,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildNavItem(0, SolarIcons.homeBold, SolarIcons.homeBold, 'Home'),
              _buildNavItem(
                1,
                SolarIcons.bookBold,
                SolarIcons.bookBold,
                'Katalog',
              ),
              _buildCenterScanButton(),
              _buildNavItem(
                3,
                SolarIcons.documentTextBold,
                SolarIcons.documentTextBold,
                'Info',
              ),
              _buildNavItem(
                4,
                SolarIcons.userBold,
                SolarIcons.userBold,
                'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    int index,
    SolarIconData outlineIcon,
    SolarIconData filledIcon,
    String label,
  ) {
    final bool isActive = widget.currentIndex == index;
    final bool isPressed = _pressedIndex == index;
    final color = isActive ? AppColors.primary : AppColors.textSecondary;

    return Expanded(
      child: GestureDetector(
        onTapDown: (_) {
          HapticFeedback.selectionClick();
          setState(() => _pressedIndex = index);
        },
        onTapUp: (_) {
          setState(() => _pressedIndex = null);
          widget.onTap(index);
        },
        onTapCancel: () => setState(() => _pressedIndex = null),
        child: AnimatedScale(
          scale: isPressed ? 0.94 : 1.0,
          duration: _duration,
          curve: _kNavAnimCurve,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon dengan transisi outline → filled
              SizedBox(
                height: _compact ? 22 : 26,
                child: AnimatedSwitcher(
                  duration: _duration,
                  switchInCurve: _kNavAnimCurve,
                  switchOutCurve: _kNavAnimCurve,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(begin: 0.85, end: 1.0).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: SolarIcon(
                    isActive ? filledIcon : outlineIcon,
                    key: ValueKey(isActive),
                    color: color,
                    size: _compact ? 22 : 24,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              // Label dengan animasi warna & weight
              AnimatedDefaultTextStyle(
                duration: _duration,
                curve: _kNavAnimCurve,
                style: AppTypography.caption(color: color).copyWith(
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  fontSize: _compact ? 10 : 11,
                ),
                child: Text(label),
              ),
              const SizedBox(height: 4),
              // Indikator aktif pill hijau dengan animasi lebar
              AnimatedContainer(
                duration: _duration,
                curve: _kNavAnimCurve,
                height: 3,
                width: isActive ? (_compact ? 16 : 22) : 0,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterScanButton() {
    return Expanded(
      child: GestureDetector(
        onTapDown: (_) {
          HapticFeedback.mediumImpact();
          setState(() => _centerPressed = true);
        },
        onTapUp: (_) {
          setState(() => _centerPressed = false);
          if (widget.onScanTap != null) {
            widget.onScanTap!();
          } else {
            widget.onTap(2);
          }
        },
        onTapCancel: () => setState(() => _centerPressed = false),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Tombol floating dengan shadow & scale animasi
            AnimatedScale(
              scale: _centerPressed ? 0.92 : 1.0,
              duration: _duration,
              curve: _kNavAnimCurve,
              child: AnimatedContainer(
                duration: _duration,
                curve: _kNavAnimCurve,
                width: _compact ? 46 : 52,
                height: _compact ? 46 : 52,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.accentGreen, AppColors.primary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(
                        alpha: _centerPressed ? 0.5 : 0.35,
                      ),
                      blurRadius: _centerPressed ? 12 : 8,
                      offset: Offset(0, _centerPressed ? 2 : 3),
                    ),
                  ],
                ),
                child: SolarIcon(
                  widget.centerIcon,
                  color: Colors.white,
                  size: _compact ? 23 : 26,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.centerLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(
                color: AppColors.primary,
              ).copyWith(fontSize: _compact ? 9 : 10, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}
