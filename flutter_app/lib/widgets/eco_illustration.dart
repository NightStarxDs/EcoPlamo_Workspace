import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:icons_d2/icons_d2.dart';

/// Ilustrasi SVG unDraw (license MIT, tanpa atribusi) dengan fallback ikon.
///
/// Aset grayscale di-recolor offline ke emerald brand — lihat
/// `assets/images/illustrations/`.
class EcoIllustration extends StatelessWidget {
  final String asset;
  final double size;
  final SolarIconData fallbackIcon;
  final Color? fallbackColor;
  final String? semanticsLabel;

  const EcoIllustration({
    super.key,
    required this.asset,
    this.size = 140,
    this.fallbackIcon = SolarIcons.galleryWideBold,
    this.fallbackColor,
    this.semanticsLabel,
  });

  /// Nama file di assets/images/illustrations/ (tanpa prefix path).
  static const String _dir = 'assets/images/illustrations';

  static String assetOf(String file) => '$_dir/$file.svg';

  Widget _fallback() => SolarIcon(
        fallbackIcon,
        size: size * 0.6,
        color: fallbackColor ?? const Color(0xFF10B981),
      );

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      assetOf(asset),
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticsLabel: semanticsLabel,
      placeholderBuilder: (_) => _fallback(),
      errorBuilder: (_, _, _) => _fallback(),
    );
  }
}

/// Empty state standar: ilustrasi + judul + deskripsi opsional.
/// Dipakai menggantikan ikon kosong polos di semua layar.
class EcoEmptyState extends StatelessWidget {
  final String illustration;
  final String title;
  final String? message;
  final double illustrationSize;

  const EcoEmptyState({
    super.key,
    required this.illustration,
    required this.title,
    this.message,
    this.illustrationSize = 120,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EcoIllustration(asset: illustration, size: illustrationSize),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.black54,
                      height: 1.5,
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Animasi masuk ringan: fade + slide-up satu kali saat widget tampil.
///
/// - `delay` untuk efek stagger antar section.
/// - Hormati `MediaQuery.disableAnimations` (reduce motion) — langsung
///   menampilkan state akhir tanpa animasi.
/// - Pakai untuk section/card level, BUKAN item list (jank di HP jadul).
class EcoReveal extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final Duration duration;
  final double offsetY;

  const EcoReveal({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.duration = const Duration(milliseconds: 450),
    this.offsetY = 24,
  });

  @override
  State<EcoReveal> createState() => _EcoRevealState();
}

class _EcoRevealState extends State<EcoReveal> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _visible ? 1 : 0),
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
