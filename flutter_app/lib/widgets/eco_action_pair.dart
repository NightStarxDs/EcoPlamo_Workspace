import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Pasangan tombol aksi validasi — gaya kanonik dipakai semua layar
/// persetujuan (setoran, verifikasi warga, pencairan):
///
/// - Kiri : [Tolak]  — OutlinedButton icon close, warna error, flex 1
/// - Kanan: [Setujui] — ElevatedButton icon check, accentGreen, flex 2
/// - Tinggi 46, radius 12, label 1 baris (ellipsis bila sempit)
/// - [isProcessing] men-disable keduanya dan menampilkan spinner di icon
class EcoActionPair extends StatelessWidget {
  final VoidCallback? onReject;
  final VoidCallback? onApprove;
  final bool isProcessing;
  final String rejectLabel;
  final String approveLabel;

  const EcoActionPair({
    super.key,
    this.onReject,
    this.onApprove,
    this.isProcessing = false,
    this.rejectLabel = 'Tolak',
    this.approveLabel = 'Setujui',
  });

  static Widget _spinner(Color color) => SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );

  @override
  Widget build(BuildContext context) {
    final reject = onReject == null
        ? null
        : Expanded(
            child: OutlinedButton.icon(
              onPressed: isProcessing ? null : onReject,
              icon: isProcessing
                  ? _spinner(AppColors.error)
                  : const SolarIcon(SolarIcons.closeBold, size: 18),
              label: Text(
                rejectLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button(color: AppColors.error),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                minimumSize: const Size.fromHeight(46),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          );

    final approve = onApprove == null
        ? null
        : Expanded(
            flex: onReject == null ? 1 : 2,
            child: ElevatedButton.icon(
              onPressed: isProcessing ? null : onApprove,
              icon: isProcessing
                  ? _spinner(Colors.white)
                  : const SolarIcon(SolarIcons.checkBold, size: 18),
              label: Text(
                approveLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.button(color: Colors.white),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
                foregroundColor: Colors.white,
                elevation: 0,
                minimumSize: const Size.fromHeight(46),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          );

    if (reject == null && approve == null) {
      return const SizedBox.shrink();
    }

    return Row(
      children: [
        if (reject != null) ...[reject, const SizedBox(width: 10)],
        ?approve,
      ],
    );
  }
}
