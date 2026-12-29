import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';

enum EcoSnackKind { success, error, warning, info }

/// Notifikasi standar Eco Plamo: snackbar floating dengan ikon
/// berwarna per jenis pesan. Ganti semua `SnackBar` polos agar
/// konsisten — satu tempat untuk warna, ikon, dan bentuk.
///
/// Contoh:
/// ```dart
/// showEcoSnack(context, 'Profil diperbarui.');
/// showEcoSnack(context, res['message']?.toString() ?? 'Gagal.',
///     kind: res['success'] == true ? EcoSnackKind.success : EcoSnackKind.error);
/// ```
void showEcoSnack(
  BuildContext context,
  String message, {
  EcoSnackKind kind = EcoSnackKind.info,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 3),
}) {
  showEcoSnackOn(
    ScaffoldMessenger.of(context),
    message,
    kind: kind,
    action: action,
    duration: duration,
  );
}

/// Varian untuk kasus di mana context sudah tidak valid (mis. setelah
/// pop) tetapi `ScaffoldMessengerState` sudah di-capture sebelumnya.
void showEcoSnackOn(
  ScaffoldMessengerState messenger,
  String message, {
  EcoSnackKind kind = EcoSnackKind.info,
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 3),
}) {
  final (icon, color) = switch (kind) {
    EcoSnackKind.success => (SolarIcons.checkCircleBold, AppColors.success),
    EcoSnackKind.error => (SolarIcons.dangerCircleBold, AppColors.error),
    EcoSnackKind.warning => (SolarIcons.dangerTriangleBold, AppColors.warning),
    EcoSnackKind.info => (SolarIcons.infoCircleBold, AppColors.info),
  };

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: duration,
        backgroundColor: Colors.white,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: SolarIcon(icon, size: 20, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        action: action,
      ),
    );
}
