import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Tombol "Muat Lebih Banyak" untuk paginasi incremental (show more).
/// Dipakai di akhir ListView saat backend masih punya halaman berikutnya.
class EcoLoadMoreButton extends StatelessWidget {
  const EcoLoadMoreButton({
    super.key,
    required this.isLoading,
    required this.onPressed,
    this.label = 'Muat Lebih Banyak',
  });

  final bool isLoading;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton.icon(
          onPressed: isLoading ? null : onPressed,
          icon: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accentGreen,
                  ),
                )
              : const SolarIcon(SolarIcons.altArrowDownBold, size: 20),
          label: Text(
            isLoading ? 'Memuat…' : label,
            style: AppTypography.button(color: AppColors.accentGreen),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: AppColors.accentGreen,
            side: const BorderSide(color: AppColors.accentGreen),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indikator loading otomatis untuk infinite scroll
class EcoInfiniteScrollLoader extends StatelessWidget {
  const EcoInfiniteScrollLoader({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.accentGreen,
          ),
        ),
      ),
    );
  }
}
