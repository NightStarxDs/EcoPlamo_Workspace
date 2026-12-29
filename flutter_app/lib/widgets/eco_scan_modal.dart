import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:icons_d2/icons_d2.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../utils/qr_payload.dart';
import '../screens/pengurus/verifikasi_warga_screen.dart';
import 'eco_illustration.dart';
import 'eco_snackbar.dart';

/// Modal Sheet QR Saya (Figma Halaman 14 - 15)
/// Menampilkan QR Code identitas user — untuk Warga, Pengurus, dan DLH.
class EcoScanModal extends StatefulWidget {
  const EcoScanModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const EcoScanModal(),
    );
  }

  /// Modal scanner QR khusus Pengurus — langsung buka kamera.
  /// Mendukung QR transaksi setoran dan QR akun warga.
  static Future<void> showScannerOnly(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ScannerSheet(),
    );
  }

  @override
  State<EcoScanModal> createState() => _EcoScanModalState();
}

class _EcoScanModalState extends State<EcoScanModal> {
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _contactVisible = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    final user = await AuthService().getCurrentUser();
    if (mounted) {
      setState(() {
        _user = user;
        _isLoading = false;
      });
    }
  }

  String _mask(String s) => '*' * s.length.clamp(4, 16);

  void _toggleContact() {
    HapticFeedback.selectionClick();
    setState(() => _contactVisible = !_contactVisible);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.78,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD0D5DD),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header & Tab Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Scan & QR Code',
                    style: AppTypography.h2().copyWith(fontSize: 18),
                  ),
                ),
                IconButton(
                  icon: SolarIcon(SolarIcons.closeBold, color: AppColors.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Expanded(child: _buildMyQrTab()),
        ],
      ),
    );
  }

  Widget _buildMyQrTab() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    final nama = _user?['nama_lengkap']?.toString() ?? 'Warga Eco Plamo';
    final wa = _user?['no_whatsapp']?.toString() ?? '-';
    final alamat = _user?['role_data']?['alamat']?.toString() ?? 'Blok Posko';
    final userId = _user?['id_pengguna']?.toString() ?? '1';
    final nomorTiket = _user?['role_data']?['nomor_tiket']?.toString();
    final qrPayload = buildWargaQrPayload(
      idPengguna: userId,
      nomorTiket: nomorTiket,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          // QR Card Container
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.borderLight, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // QR Code asli — bisa dipindai pengurus
                Container(
                  width: 200,
                  height: 200,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAF8),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: QrImageView(
                    data: qrPayload,
                    version: QrVersions.auto,
                    size: 176,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: AppColors.primary,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  nama,
                  style: AppTypography.h3().copyWith(fontSize: 17),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Semantics(
                  button: true,
                  label: _contactVisible
                      ? 'Nomor WhatsApp $wa dan alamat $alamat. Ketuk untuk menyembunyikan'
                      : 'Data kontak disembunyikan. Ketuk untuk menampilkan',
                  onTap: _toggleContact,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleContact,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _contactVisible
                                ? 'No. WA: $wa • $alamat'
                                : 'No. WA: ${_mask(wa)} • ${_mask(alamat)}',
                            style: AppTypography.caption(
                              color: AppColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                        const SizedBox(width: 6),
                        SolarIcon(
                          _contactVisible
                              ? SolarIcons.eyeBold
                              : SolarIcons.eyeClosedBold,
                          color: AppColors.textSecondary,
                          size: 16,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'ID Warga: #ECP-$userId',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SolarIcon(SolarIcons.scannerBold, size: 16, color: AppColors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Tunjukkan QR ini ke Pengurus saat setor sampah',
                  style: AppTypography.bodySmall(color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: qrPayload));
              HapticFeedback.lightImpact();
              showEcoSnack(
                context,
                'ID Warga berhasil disalin.',
                kind: EcoSnackKind.success,
              );
            },
            icon: SolarIcon(SolarIcons.copyBold, size: 18),
            label: const Text('Salin ID Warga'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

}

/// Overlay scanner: area gelap di luar jendela scan, corner bracket,
/// dan garis scan animasi naik-turun.
class _ScanOverlay extends StatefulWidget {
  final double side;

  const _ScanOverlay({required this.side});

  @override
  State<_ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<_ScanOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _ScanOverlayPainter(
            progress: _controller.value,
            side: widget.side,
          ),
        ),
      ),
    );
  }
}

class _ScanOverlayPainter extends CustomPainter {
  final double progress;
  final double side;

  _ScanOverlayPainter({required this.progress, required this.side});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );

    // Area gelap di luar jendela scan
    final dim = Paint()..color = Colors.black.withValues(alpha: 0.55);
    canvas
      ..drawRect(Rect.fromLTRB(0, 0, size.width, rect.top), dim)
      ..drawRect(Rect.fromLTRB(0, rect.bottom, size.width, size.height), dim)
      ..drawRect(Rect.fromLTRB(0, rect.top, rect.left, rect.bottom), dim)
      ..drawRect(Rect.fromLTRB(rect.right, rect.top, size.width, rect.bottom), dim);

    // Corner bracket
    final corner = Paint()
      ..color = AppColors.accentGreen
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    const len = 22.0;
    final l = rect.left, t = rect.top, r = rect.right, b = rect.bottom;
    // top-left
    canvas
      ..drawLine(Offset(l, t + len), Offset(l, t), corner)
      ..drawLine(Offset(l, t), Offset(l + len, t), corner);
    // top-right
    canvas
      ..drawLine(Offset(r - len, t), Offset(r, t), corner)
      ..drawLine(Offset(r, t), Offset(r, t + len), corner);
    // bottom-left
    canvas
      ..drawLine(Offset(l, b - len), Offset(l, b), corner)
      ..drawLine(Offset(l, b), Offset(l + len, b), corner);
    // bottom-right
    canvas
      ..drawLine(Offset(r - len, b), Offset(r, b), corner)
      ..drawLine(Offset(r, b), Offset(r, b - len), corner);

    // Garis scan animasi dengan gradient fade di kedua ujung
    final lineY = rect.top + 6 + progress * (rect.height - 12);
    final lineRect = Rect.fromLTWH(rect.left + 8, lineY - 1, rect.width - 16, 2);
    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          AppColors.accentGreen.withValues(alpha: 0),
          AppColors.accentGreen.withValues(alpha: 0.95),
          AppColors.accentGreen.withValues(alpha: 0),
        ],
      ).createShader(lineRect)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(rect.left + 8, lineY),
      Offset(rect.right - 8, lineY),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(_ScanOverlayPainter old) =>
      old.progress != progress || old.side != side;
}

/// Aksi setelah QR berhasil dipindai scanner Pengurus.
/// - `SETORAN:{id}` → halaman validasi setoran
/// - `ECP|W|{id}|{tiket}` / `ECOPLAMO:WARGA:{id}:{wa}` → verifikasi warga
void handleEcoScanResult(BuildContext context, String code) {
  final nav = Navigator.of(context);
  if (code.startsWith('SETORAN:')) {
    nav.pop();
    nav.pushNamed('/pengurus/catat-setoran');
    return;
  }

  // QR akun warga → buka verifikasi dengan search nomor tiket / no WA
  String? search;
  if (code.startsWith('ECP|W|')) {
    final parts = code.split('|');
    if (parts.length > 3 && parts[3] != '-') search = parts[3];
  } else if (code.startsWith('ECOPLAMO:WARGA:')) {
    final parts = code.split(':');
    if (parts.length > 3 && parts[3].isNotEmpty) search = parts[3];
  }

  nav.pop();
  nav.push(
    MaterialPageRoute(
      builder: (_) => VerifikasiWargaScreen(initialSearch: search),
    ),
  );
}

/// Modal scanner QR khusus Pengurus — kamera full dengan overlay scan.
class _ScannerSheet extends StatefulWidget {
  const _ScannerSheet();

  @override
  State<_ScannerSheet> createState() => _ScannerSheetState();
}

class _ScannerSheetState extends State<_ScannerSheet> {
  final MobileScannerController _controller = MobileScannerController();
  bool _handled = false;
  DateTime _lastErrorAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _isSupported(String code) =>
      code.startsWith('SETORAN:') ||
      code.startsWith('ECP|W|') ||
      code.startsWith('ECOPLAMO:WARGA:');

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code == null) continue;
      if (_isSupported(code)) {
        _handled = true;
        HapticFeedback.mediumImpact();
        handleEcoScanResult(context, code);
        return;
      }
      // Throttle snackbar agar tidak spam tiap frame
      final now = DateTime.now();
      if (now.difference(_lastErrorAt).inSeconds >= 2) {
        _lastErrorAt = now;
        showEcoSnack(
          context,
          'QR tidak dikenali. Scan QR transaksi setoran atau QR warga.',
          kind: EcoSnackKind.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.88,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text('Scan QR', style: AppTypography.h2()),
                ),
                IconButton(
                  icon: SolarIcon(
                    SolarIcons.closeBold,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: kIsWeb
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const EcoIllustration(
                            asset: 'qr-code-scan_bewe',
                            size: 110,
                            fallbackIcon: SolarIcons.scannerBold,
                            fallbackColor: AppColors.textSecondary,
                            semanticsLabel: 'Ilustrasi pemindai QR code',
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Scanner tidak tersedia di browser',
                            style: AppTypography.bodyMedium(
                              color: AppColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Gunakan aplikasi mobile untuk scan QR code.',
                            style: AppTypography.caption(
                              color: AppColors.textHint,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final side = math
                              .min(constraints.maxWidth, constraints.maxHeight) *
                          0.72;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          MobileScanner(
                            controller: _controller,
                            onDetect: _onDetect,
                          ),
                          _ScanOverlay(side: side),
                          // Tombol senter
                          Positioned(
                            top: 12,
                            right: 12,
                            child: ValueListenableBuilder<MobileScannerState>(
                              valueListenable: _controller,
                              builder: (context, state, _) {
                                final torchOn =
                                    state.torchState == TorchState.on;
                                final torchUnavailable =
                                    state.torchState == TorchState.unavailable;
                                return IconButton.filled(
                                  onPressed: torchUnavailable
                                      ? null
                                      : _controller.toggleTorch,
                                  icon: SolarIcon(
                                    torchOn
                                        ? SolarIcons.flashlightOnBold
                                        : SolarIcons.flashlightBold,
                                  ),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.black45,
                                    foregroundColor: Colors.white,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
              'Scan QR transaksi setoran atau QR akun warga',
              style: AppTypography.bodyMedium(color: AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
