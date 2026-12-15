import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_illustration.dart';

/// Screen Scan QR Code untuk memindai QR sampah warga
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  MobileScannerController? _controller;
  bool _hasPermission = false;
  bool _isScanning = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _requestPermission();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _requestPermission() async {
    final status = await Permission.camera.request();
    setState(() {
      _hasPermission = status.isGranted;
    });
    if (_hasPermission) {
      _startScanning();
    }
  }

  void _startScanning() {
    _controller = MobileScannerController();
    _controller?.start();
    setState(() => _isScanning = true);
  }

  void _onScanned(String code) {
    // Stop scanning saat berhasil
    _controller?.stop();
    setState(() => _isScanning = false);

    // Kembali ke screen sebelumnya dengan hasil scan
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Scan QR Sampah',
          style: AppTypography.h2(color: Colors.white),
        ),
      ),
      body: kIsWeb
          ? _buildWebUnsupported()
          : !_hasPermission
              ? _buildPermissionDenied()
              : _isScanning
                  ? _buildScanner()
                  : _buildLoading(),
    );
  }

  Widget _buildWebUnsupported() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EcoIllustration(
              asset: 'qr-code-scan_bewe',
              size: 120,
              fallbackIcon: Icons.qr_code_scanner_rounded,
              fallbackColor: Colors.white,
              semanticsLabel: 'Ilustrasi scan QR code',
            ),
            const SizedBox(height: 16),
            Text(
              'Scan QR Hanya di HP',
              style: AppTypography.h3(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Fitur pemindaian QR code hanya tersedia di aplikasi mobile (Android/iOS).',
              style: AppTypography.bodySmall(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionDenied() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EcoIllustration(
              asset: 'qr-code-scan_bewe',
              size: 120,
              fallbackIcon: Icons.qr_code_scanner_rounded,
              fallbackColor: Colors.white,
              semanticsLabel: 'Ilustrasi izin kamera',
            ),
            const SizedBox(height: 16),
            Text(
              'Izin Kamera Diperlukan',
              style: AppTypography.h3(color: Colors.white),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Aplikasi membutuhkan akses kamera untuk memindai QR code sampah.',
              style: AppTypography.bodySmall(color: Colors.white70),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _requestPermission,
              icon: const Icon(Icons.refresh),
              label: const Text('Request Permission'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: CircularProgressIndicator(color: AppColors.accentGreen),
    );
  }

  Widget _buildScanner() {
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        final barcode = capture.barcodes.first;
        if (barcode.rawValue != null) {
          _onScanned(barcode.rawValue!);
        }
      },
    );
  }
}
