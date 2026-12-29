import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/motion_service.dart';
import '../../services/warga_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_bottom_nav.dart';
import '../../widgets/eco_button.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../../widgets/eco_skeleton.dart';
import '../../widgets/eco_snackbar.dart';
import '../../widgets/eco_text_field.dart';

/// Halaman Profil Saya (Figma Halaman 13, 19, 20)
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final WargaService _wargaService = WargaService();

  Map<String, dynamic>? _user;
  Map<String, dynamic>? _dashboardData;
  bool _isLoading = true;
  bool _contactVisible = false;
  bool _balanceVisible = false;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    setState(() => _isLoading = true);
    // refreshCurrentUser memanggil /me lalu fallback ke cache — sekaligus
    // memperbaiki cache lama yang mungkin tersimpan dalam shape salah.
    final user = await _authService.refreshCurrentUser();
    // Dashboard saldo hanya ada untuk warga — role lain mendapat 403.
    final role = (user?['role'] ?? user?['peran'])?.toString().toLowerCase();
    final dash = role == 'warga'
        ? await _wargaService.getWargaDashboard()
        : null;
    if (!mounted) return;
    setState(() {
      _user = user;
      _dashboardData = dash;
      _isLoading = false;
    });
  }

  String get _role =>
      (_user?['role'] ?? _user?['peran'] ?? 'warga').toString().toLowerCase();

  bool get _isPengurus =>
      _role == 'pengurus' ||
      _user?['pengurus'] != null ||
      (_user?['role_data'] != null && _user?['role_data']['jabatan'] != null);

  bool get _isDlh => _role == 'dlh';

  bool get _isWarga => _role == 'warga';

  String _mask(String s) => '*' * s.length.clamp(4, 16);

  void _toggleContact() {
    HapticFeedback.selectionClick();
    setState(() => _contactVisible = !_contactVisible);
  }

  void _toggleBalance() {
    HapticFeedback.selectionClick();
    setState(() => _balanceVisible = !_balanceVisible);
  }

  void _onNavTap(int index) {
    HapticFeedback.selectionClick();
    if (index == 4) return;

    final isPengurus = _isPengurus;
    final homeRoute = _isDlh
        ? '/dlh-dashboard'
        : (isPengurus ? '/pengurus-dashboard' : '/warga-dashboard');

    if (index == 0) {
      Navigator.pushNamed(context, homeRoute);
    } else if (index == 1) {
      Navigator.pushNamed(context, '/katalog');
    } else if (index == 2) {
      if (isPengurus || _isDlh) {
        Navigator.pushNamed(context, homeRoute);
      } else {
        EcoScanModal.show(context);
      }
    } else if (index == 3) {
      Navigator.pushNamed(context, '/info');
    }
  }

  /// Aksi tombol tengah bottom nav — menyesuaikan role:
  /// warga → ajukan setoran, pengurus → scan QR, DLH → QR profil.
  void _onCenterTap() {
    HapticFeedback.mediumImpact();
    if (_isPengurus) {
      EcoScanModal.showScannerOnly(context);
    } else if (_isDlh) {
      EcoScanModal.show(context);
    } else {
      Navigator.pushNamed(context, '/warga/ajukan-setoran');
    }
  }

  String get _centerLabel => _isPengurus
      ? 'Scan'
      : (_isDlh ? 'QR' : 'Ajukan');

  IconData get _centerIcon => _isPengurus
      ? Icons.qr_code_scanner
      : (_isDlh ? Icons.qr_code_rounded : Icons.recycling_rounded);

  Future<void> _handleLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: AppColors.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Text('Keluar Akun', style: AppTypography.h3()),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin keluar dari akun Eco Plamo?',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Batal',
              style: AppTypography.button(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              minimumSize: const Size(96, 42),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (shouldLogout == true && mounted) {
      await _authService.logout();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(context, '/login', (route) => false);
    }
  }

  void _showEditProfileSheet() {
    final namaController = TextEditingController(
      text: _user?['nama_lengkap'] ?? '',
    );
    final alamatController = TextEditingController(
      text: _user?['role_data']?['alamat'] ?? '',
    );
    bool isSaving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            decoration: const BoxDecoration(
              color: AppColors.canvasWarm,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D5DD),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Edit Profil',
                          style: AppTypography.h2().copyWith(fontSize: 19),
                        ),
                      ),
                      const EcoIllustration(
                        asset: 'personal-settings_8xv3',
                        size: 44,
                        fallbackIcon: Icons.manage_accounts_outlined,
                        fallbackColor: AppColors.accentGreen,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Perbarui informasi data diri akun warga Anda.',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        errorMsg!,
                        style: AppTypography.caption(color: AppColors.error),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  EcoTextField(
                    label: 'Nama Lengkap',
                    hintText: 'Masukkan nama lengkap',
                    controller: namaController,
                    prefixIcon: const Icon(
                      Icons.person_outline_rounded,
                      color: AppColors.textHint,
                    ),
                    isRequired: true,
                    maxLength: 100,
                  ),
                  if (_isWarga) ...[
                    const SizedBox(height: 16),
                    EcoTextField(
                      label: 'Alamat (Blok & No. Rumah)',
                      hintText: 'Contoh: Blok A2 / No. 14',
                      controller: alamatController,
                      prefixIcon: const Icon(
                        Icons.home_outlined,
                        color: AppColors.textHint,
                      ),
                      isRequired: false,
                      maxLength: 200,
                    ),
                  ],
                  const SizedBox(height: 24),
                  EcoPrimaryButton(
                    text: 'Simpan Perubahan',
                    isLoading: isSaving,
                    onPressed: () async {
                      if (namaController.text.trim().isEmpty) {
                        setSheetState(
                          () => errorMsg = 'Nama lengkap wajib diisi.',
                        );
                        return;
                      }
                      setSheetState(() {
                        isSaving = true;
                        errorMsg = null;
                      });

                      final navigator = Navigator.of(ctx);
                      final messenger = ScaffoldMessenger.of(context);

                      final res = await _authService.updateProfile(
                        namaLengkap: namaController.text.trim(),
                        alamat: alamatController.text.trim(),
                      );
                      if (!mounted) return;
                      if (res['success'] == true) {
                        navigator.pop();
                        showEcoSnackOn(
                          messenger,
                          res['message'] ?? 'Profil diperbarui.',
                          kind: EcoSnackKind.success,
                        );
                        _loadProfileData();
                      } else {
                        setSheetState(() {
                          isSaving = false;
                          errorMsg =
                              res['message'] ?? 'Gagal memperbarui profil.';
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showChangePasswordSheet() {
    final curController = TextEditingController();
    final newController = TextEditingController();
    final confirmController = TextEditingController();
    bool isSaving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            decoration: const BoxDecoration(
              color: AppColors.canvasWarm,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD0D5DD),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Ganti Kata Sandi',
                        style: AppTypography.h2().copyWith(fontSize: 19),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Kata sandi baru minimal 8 karakter.',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        errorMsg!,
                        style: AppTypography.caption(color: AppColors.error),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  EcoTextField(
                    label: 'Kata Sandi Saat Ini',
                    hintText: 'Masukkan kata sandi lama',
                    obscureText: true,
                    controller: curController,
                    prefixIcon: const Icon(
                      Icons.lock_outline_rounded,
                      color: AppColors.textHint,
                    ),
                    isRequired: true,
                    maxLength: 128,
                  ),
                  const SizedBox(height: 14),
                  EcoTextField(
                    label: 'Kata Sandi Baru',
                    hintText: 'Minimal 8 karakter',
                    obscureText: true,
                    controller: newController,
                    prefixIcon: const Icon(
                      Icons.vpn_key_outlined,
                      color: AppColors.textHint,
                    ),
                    isRequired: true,
                    maxLength: 128,
                  ),
                  const SizedBox(height: 14),
                  EcoTextField(
                    label: 'Konfirmasi Kata Sandi Baru',
                    hintText: 'Ulangi kata sandi baru',
                    obscureText: true,
                    controller: confirmController,
                    prefixIcon: const Icon(
                      Icons.check_circle_outline_rounded,
                      color: AppColors.textHint,
                    ),
                    isRequired: true,
                    maxLength: 128,
                  ),
                  const SizedBox(height: 24),
                  EcoPrimaryButton(
                    text: 'Perbarui Kata Sandi',
                    isLoading: isSaving,
                    onPressed: () async {
                      if (curController.text.isEmpty ||
                          newController.text.isEmpty) {
                        setSheetState(
                          () =>
                              errorMsg = 'Semua bidang kata sandi wajib diisi.',
                        );
                        return;
                      }
                      if (newController.text.length < 8) {
                        setSheetState(
                          () =>
                              errorMsg = 'Kata sandi baru minimal 8 karakter.',
                        );
                        return;
                      }
                      if (newController.text != confirmController.text) {
                        setSheetState(
                          () => errorMsg = 'Konfirmasi kata sandi tidak cocok.',
                        );
                        return;
                      }

                      setSheetState(() {
                        isSaving = true;
                        errorMsg = null;
                      });

                      final navigator = Navigator.of(ctx);
                      final messenger = ScaffoldMessenger.of(context);

                      final res = await _authService.changePassword(
                        currentPassword: curController.text,
                        newPassword: newController.text,
                      );
                      if (!mounted) return;
                      if (res['success'] == true) {
                        navigator.pop();
                        showEcoSnackOn(
                          messenger,
                          res['message'] ?? 'Kata sandi berhasil diubah.',
                          kind: EcoSnackKind.success,
                        );
                      } else {
                        setSheetState(() {
                          isSaving = false;
                          errorMsg =
                              res['message'] ?? 'Gagal mengubah kata sandi.';
                        });
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showFaqSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.sizeOf(ctx).height * 0.72,
        decoration: const BoxDecoration(
          color: AppColors.canvasWarm,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Pusat Bantuan & FAQ',
                    style: AppTypography.h2().copyWith(fontSize: 18),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  _buildFaqItem(
                    'Bagaimana cara setor sampah di posko?',
                    'Bawa sampah terpilah ke Posko Eco Plamo. Buka menu Scan & QR Saya di aplikasi lalu tunjukkan kepada petugas posko.',
                  ),
                  _buildFaqItem(
                    'Berapa minimal saldo untuk pencairan?',
                    'Pencairan tabungan minimal Rp 50.000 dan dapat diajukan langsung melalui Dashboard Warga.',
                  ),
                  _buildFaqItem(
                    'Kapan jadwal posko penimbangan dibuka?',
                    'Posko buka setiap hari Sabtu pukul 08:00 - 11:00 WIB di Balai Warga RT 05 / RW 03.',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ExpansionTile(
        title: Text(
          question,
          style: AppTypography.bodyMedium().copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        iconColor: AppColors.accentGreen,
        collapsedIconColor: AppColors.textSecondary,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Text(
            answer,
            style: AppTypography.bodySmall(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  void _showServerSettingsSheet() {
    final urlController = TextEditingController();
    ApiClient().getBaseUrl().then((url) {
      urlController.text = url;
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 12,
          bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
        ),
        decoration: const BoxDecoration(
          color: AppColors.canvasWarm,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD0D5DD),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text('Pengaturan Server', style: AppTypography.h2()),
            const SizedBox(height: 8),
            Text(
              'Ubah alamat server backend untuk testing lokal atau production.',
              style: AppTypography.bodySmall(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Base URL API',
                hintText: 'https://ecoplamo.my.id/api',
                prefixIcon: const Icon(Icons.link),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      await ApiClient().resetBaseUrl();
                      if (ctx.mounted) Navigator.pop(ctx);
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text('Server dikembalikan ke default.'),
                          backgroundColor: AppColors.accentGreen,
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Reset'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: () async {
                      final url = urlController.text.trim();
                      if (url.isEmpty) return;
                      final messenger = ScaffoldMessenger.of(context);
                      await ApiClient().setBaseUrl(url);
                      if (ctx.mounted) Navigator.pop(ctx);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Server diubah ke $url'),
                          backgroundColor: AppColors.accentGreen,
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Simpan'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Contoh lokal: http://127.0.0.1:8000/api\nContoh production: https://ecoplamo.my.id/api',
                style: AppTypography.caption(color: AppColors.textHint),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: AppColors.canvasWarm,
        body: EcoResponsiveBody(
          currentIndex: 4,
          onTap: _onNavTap,
          onScanTap: _onCenterTap,
          centerLabel: _centerLabel,
          centerIcon: _centerIcon,
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              children: [
                // Header gradien — meniru header profil yang asli
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.only(
                    top: MediaQuery.paddingOf(context).top + 20,
                    bottom: 28,
                    left: 20,
                    right: 20,
                  ),
                  decoration: const BoxDecoration(
                    gradient: AppColors.heroGradient,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: Container(
                          width: 90,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: 140,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 180,
                        height: 14,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: 170,
                        height: 26,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                // Kartu ringkasan saldo/identitas
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        EcoSkeleton(height: 12, width: 110),
                        SizedBox(height: 8),
                        EcoSkeleton(height: 20, width: 160),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Baris menu pengaturan
                for (var i = 0; i < 3; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const EcoSkeleton(
                          width: 40,
                          height: 40,
                          borderRadius: BorderRadius.all(Radius.circular(12)),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: EcoSkeleton(height: 14, width: double.infinity),
                        ),
                        const SizedBox(width: 8),
                        EcoSkeleton(
                          height: 14,
                          width: 16,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    final nama = _user?['nama_lengkap'] as String? ?? 'Pengguna Eco Plamo';
    final wa = _user?['no_whatsapp'] as String? ?? '-';
    final roleData = _user?['role_data'] as Map<String, dynamic>?;
    // Baris info sekunder: alamat hanya untuk warga; DLH pakai NIP,
    // pengurus pakai jabatan. Tidak ada lagi fallback alamat karangan.
    final alamat = _isWarga
        ? (roleData?['alamat'] as String? ?? '-')
        : _isDlh
            ? (roleData?['nip_pegawai']?.toString() ?? '-')
            : (roleData?['jabatan']?.toString() ?? '-');
    final initial = nama.isNotEmpty ? nama[0].toUpperCase() : 'E';

    final saldo = (_dashboardData?['saldo'] as num?)?.toDouble();
    final totalSampah =
        (_dashboardData?['kontribusi']?['total_sampah_kg'] as num?)
            ?.toDouble();

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      body: EcoResponsiveBody(
        currentIndex: 4,
        onTap: _onNavTap,
        onScanTap: _onCenterTap,
        centerLabel: _centerLabel,
        centerIcon: _centerIcon,
        child: RefreshIndicator(
          color: AppColors.accentGreen,
          onRefresh: _loadProfileData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            child: Column(
              children: [
                // Header Profil Emerald Green
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.only(
                    top: MediaQuery.paddingOf(context).top + 20,
                    bottom: 28,
                    left: 20,
                    right: 20,
                  ),
                  decoration: const BoxDecoration(
                    gradient: AppColors.heroGradient,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Profil Saya',
                            style: AppTypography.h2(
                              color: Colors.white,
                            ).copyWith(fontSize: 20),
                          ),
                          if (_isWarga)
                            IconButton(
                              icon: const Icon(
                                Icons.qr_code_rounded,
                                color: Colors.white,
                              ),
                              tooltip: 'QR Code Saya',
                              onPressed: () => EcoScanModal.show(context),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(alpha: 0.2),
                              border: Border.all(color: Colors.white, width: 3),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              initial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _showEditProfileSheet,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        nama,
                        style: AppTypography.h2(
                          color: Colors.white,
                        ).copyWith(fontSize: 20),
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
                                      ? '$wa • $alamat'
                                      : '${_mask(wa)} • ${_mask(alamat)}',
                                  style: AppTypography.bodySmall(
                                    color: Colors.white.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                _contactVisible
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: Colors.white.withValues(alpha: 0.85),
                                size: 16,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified_user_rounded,
                              color: Color(0xFF5EE3A0),
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isPengurus
                                  ? (_user?['role_data']?['jabatan'] ??
                                        'Pengurus Posko RT 05 / RW 03')
                                  : _isDlh
                                      ? 'Petugas DLH'
                                      : 'Warga Posko RT 05 / RW 03',
                              style: AppTypography.caption(
                                color: Colors.white,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Pocket Summary Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isPengurus
                                    ? 'Hak Akses Sistem'
                                    : _isDlh
                                        ? 'Identitas'
                                        : 'Saldo Tabungan',
                                style: AppTypography.caption(
                                  color: AppColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _isPengurus
                                          ? 'Pengurus Posko'
                                          : _isDlh
                                              ? (roleData?['nip_pegawai']
                                                        ?.toString() ??
                                                    '—')
                                              : saldo == null
                                                  ? '—'
                                                  : (_balanceVisible
                                                        ? formatRupiah(saldo)
                                                        : 'Rp ******'),
                                      style: AppTypography.h2(
                                        color: AppColors.accentGreen,
                                      ).copyWith(fontSize: 18),
                                    ),
                                  ),
                                  if (_isWarga && saldo != null) ...[
                                    const SizedBox(width: 4),
                                    Semantics(
                                      button: true,
                                      label: _balanceVisible
                                          ? 'Saldo ${formatRupiah(saldo)}. Ketuk untuk menyembunyikan saldo'
                                          : 'Saldo disembunyikan. Ketuk untuk menampilkan saldo',
                                      onTap: _toggleBalance,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: _toggleBalance,
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Icon(
                                            _balanceVisible
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                            color: AppColors.textMuted,
                                            size: 18,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 36,
                          color: AppColors.borderLight,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isPengurus
                                      ? 'Area Tugas'
                                      : _isDlh
                                          ? 'Unit Kerja'
                                          : 'Total Setoran',
                                  style: AppTypography.caption(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _isPengurus
                                      ? 'RT 05 / RW 03'
                                      : _isDlh
                                          ? 'Dinas Lingkungan Hidup'
                                          : _dashboardData == null
                                              ? '—'
                                              : '${(totalSampah ?? 0).toStringAsFixed(1)} Kg',
                                  style: AppTypography.h3().copyWith(
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Group 1: Akun & Keamanan
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Akun & Keamanan',
                        style: AppTypography.sectionTitle(),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildMenuItem(
                              icon: Icons.person_outline_rounded,
                              title: 'Edit Data Profil',
                              subtitle: _isWarga
                                  ? 'Perbarui nama lengkap dan blok rumah'
                                  : 'Perbarui nama lengkap akun',
                              onTap: _showEditProfileSheet,
                            ),
                            _buildDivider(),
                            _buildMenuItem(
                              icon: Icons.lock_outline_rounded,
                              title: 'Keamanan & Kata Sandi',
                              subtitle: 'Ubah kata sandi akun Eco Plamo',
                              onTap: _showChangePasswordSheet,
                            ),
                            if (_isWarga) ...[
                              _buildDivider(),
                              _buildMenuItem(
                                icon: Icons.qr_code_2_rounded,
                                title: 'Tampilkan QR Code Saya',
                                subtitle:
                                    'ID Warga digital untuk penimbangan posko',
                                onTap: () => EcoScanModal.show(context),
                              ),
                            ],
                            _buildDivider(),
                            _buildMotionToggle(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Group 2: Posko & Bantuan
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Informasi & Posko',
                        style: AppTypography.sectionTitle(),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _buildMenuItem(
                              icon: Icons.menu_book_outlined,
                              title: 'Katalog Harga Sampah',
                              subtitle:
                                  'Daftar harga kategori sampah terupdate',
                              onTap: () => Navigator.pushNamed(
                                context,
                                '/katalog',
                              ),
                            ),
                            _buildDivider(),
                            _buildMenuItem(
                              icon: Icons.campaign_outlined,
                              title: 'Informasi & Pengumuman',
                              subtitle: 'Kabar dan agenda penimbangan posko',
                              onTap: () => Navigator.pushNamed(
                                context,
                                '/info',
                              ),
                            ),
                            _buildDivider(),
                            _buildMenuItem(
                              icon: Icons.help_outline_rounded,
                              title: 'Pusat Bantuan & FAQ',
                              subtitle: 'Panduan memilah dan jadwal posko',
                              onTap: _showFaqSheet,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Group 3: Pengaturan Server — hanya untuk pengurus dan DLH
                // (warga tidak boleh mengalihkan base URL backend)
                if (_isPengurus || _isDlh)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pengaturan',
                        style: AppTypography.sectionTitle(),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: _buildMenuItem(
                          icon: Icons.dns_outlined,
                          title: 'Server / API',
                          subtitle: 'Ubah alamat server backend',
                          onTap: _showServerSettingsSheet,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Logout Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _handleLogout,
                      icon: const Icon(
                        Icons.logout_rounded,
                        color: AppColors.error,
                        size: 20,
                      ),
                      label: Text(
                        'Keluar dari Akun',
                        style: AppTypography.button(
                          color: AppColors.error,
                        ).copyWith(fontSize: 14),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.error),
                        backgroundColor: AppColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                  ),
                ),

                // Footer: ilustrasi + versi aplikasi
                Center(
                  child: Column(
                    children: [
                      EcoIllustration(
                        asset: 'welcome-aboard_y4e9',
                        size: 96,
                        fallbackIcon: Icons.eco_outlined,
                        semanticsLabel: 'Ilustrasi Eco Plamo',
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Eco Plamo • Bank Sampah Digital',
                        style: AppTypography.caption(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: EcoBottomNavBar(
        currentIndex: 4,
        onTap: _onNavTap,
        onScanTap: _onCenterTap,
        centerLabel: _centerLabel,
        centerIcon: _centerIcon,
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.mintWash,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.accentGreen, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.bodyMedium().copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.caption(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textHint,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMotionToggle() {
    return ValueListenableBuilder<bool>(
      valueListenable: MotionService().reduceMotion,
      builder: (context, reduceMotion, _) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.mintWash,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.animation_rounded,
                  color: AppColors.accentGreen,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Kurangi Animasi',
                      style: AppTypography.bodyMedium().copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      'Matikan efek gerak untuk kenyamanan',
                      style: AppTypography.caption(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: reduceMotion,
                activeTrackColor: AppColors.accentGreen,
                onChanged: (v) => MotionService().setReduceMotion(v),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      indent: 68,
      endIndent: 16,
      color: AppColors.borderLight,
    );
  }
}
