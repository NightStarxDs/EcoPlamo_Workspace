import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Skeleton Loading Widget dengan shimmer effect.
///
/// Performa: shimmer diimplementasikan sebagai animasi gradient pada
/// [BoxDecoration] (repaint saja, tanpa saveLayer), bukan ShaderMask —
/// jauh lebih ringan saat banyak skeleton dirender bersamaan.
class EcoSkeleton extends StatelessWidget {
  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  const EcoSkeleton({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return _SkeletonBox(
      width: width,
      height: height,
      borderRadius: borderRadius ?? BorderRadius.circular(8),
    );
  }
}

/// Kotak skeleton beranimasi — gradient sweep kiri→kanan via BoxDecoration.
class _SkeletonBox extends StatefulWidget {
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final bool circle;

  const _SkeletonBox({
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.circle = false,
  });

  @override
  State<_SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<_SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          // Window gradient selebar 0.8 (satuan Alignment) menyapu dari
          // luar kiri ke luar kanan. Di ujung, box menampilkan warna dasar.
          final t = reduceMotion ? 0.0 : _controller.value;
          final beginX = -1.8 + 2.8 * t;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: widget.circle ? null : widget.borderRadius,
              color: reduceMotion
                  ? AppColors.line.withValues(alpha: 0.3)
                  : null,
              gradient: reduceMotion
                  ? null
                  : LinearGradient(
                      begin: Alignment(beginX, 0),
                      end: Alignment(beginX + 0.8, 0),
                      colors: [
                        AppColors.line.withValues(alpha: 0.15),
                        AppColors.line.withValues(alpha: 0.45),
                        AppColors.line.withValues(alpha: 0.15),
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

/// Skeleton untuk list item kartu
class EcoSkeletonCard extends StatelessWidget {
  const EcoSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EcoSkeleton(height: 20, width: 120),
          const SizedBox(height: 8),
          const EcoSkeleton(height: 14, width: double.infinity),
          const SizedBox(height: 4),
          const EcoSkeleton(height: 14, width: 180),
        ],
      ),
    );
  }
}

/// Skeleton untuk avatar
class EcoSkeletonAvatar extends StatelessWidget {
  final double size;

  const EcoSkeletonAvatar({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    return _SkeletonBox(
      width: size,
      height: size,
      circle: true,
    );
  }
}

/// Skeleton untuk baris teks
class EcoSkeletonText extends StatelessWidget {
  final double width;
  final double height;

  const EcoSkeletonText({
    super.key,
    this.width = double.infinity,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    return EcoSkeleton(width: width, height: height);
  }
}
