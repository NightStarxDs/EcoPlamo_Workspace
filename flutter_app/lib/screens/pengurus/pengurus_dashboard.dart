import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../services/notifikasi_service.dart';
import '../../services/realtime_service.dart';
import '../../services/pengurus_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_bottom_nav.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_notif_bell.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../../widgets/eco_snackbar.dart';
import 'catat_setoran_screen.dart';
import 'kelola_pencairan_screen.dart';
import 'laporan_pengurus_screen.dart';
import 'pengaturan_pencairan_sheet.dart';
import 'verifikasi_warga_screen.dart';
import '../info/info_screen.dart';

// =============================================================================
// ATURAN AKSESIBILITAS / KETERBACAAN YANG DIPAKAI (sama dengan WargaDashboard)
//  • WCAG 1.4.3  kontras teks >= 4.5:1      • WCAG 1.4.11 kontras komponen >= 3:1
//  • WCAG 1.4.1  warna bukan satu-satunya penanda
//  • WCAG 1.4.4  layout tahan skala teks     • WCAG 2.5.8  target sentuh >= 48dp
//  • WCAG 3.3.1/3.3.2 galat inline + label   • WCAG 4.1.2  nama/peran/nilai semantik
//  • WCAG 2.3.3  hormati "kurangi gerakan"
// =============================================================================

/// Putih di atas hijau: alpha >= 0.85 -> kontras >= 5.1:1 terhadap #006D44.
Color _onGreen([double alpha = 0.85]) => Colors.white.withValues(alpha: alpha);

const double _kTarget = 48;

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.circular(20),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.04),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ],
);

class PengurusDashboard extends StatefulWidget {
  const PengurusDashboard({super.key});

  @override
  State<PengurusDashboard> createState() => _PengurusDashboardState();
}

class _PengurusDashboardState extends State<PengurusDashboard>
    with TickerProviderStateMixin {
  final AuthService _authService = AuthService();
  final PengurusService _pengurusService = PengurusService();
  Map<String, dynamic>? _currentUser;
  bool _isLoadingUser = true;

  late final AnimationController _entranceController;
  late final Animation<double> _bodyFade;
  late final Animation<Offset> _bodySlide;
  bool _animStarted = false;

  Map<String, dynamic> _overview = {
    'total_warga': 0,
    'total_sampah_kg': 0,
    'total_setoran': 0,
    'pencairan_menunggu': 0,
  };
  int _wargaMenungguVerifikasi = 0;
  List<Map<String, dynamic>> _aktivitas = [];
  List<Map<String, dynamic>> _kategoriStats = [];

  String get _displayName => _isLoadingUser
      ? 'Memuat...'
      : (_currentUser?['nama_lengkap'] ?? 'Pengurus RT/RW');

  int get _pencairanMenunggu =>
      (_overview['pencairan_menunggu'] as num?)?.toInt() ?? 0;

  int get _setoranMenunggu =>
      (_overview['setoran_menunggu'] as num?)?.toInt() ?? 0;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _loadUserData();
    RealtimeService.instance.ensureConnected();
  }

  void _initAnimations() {
    _entranceController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _bodyFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.05, 0.75, curve: Curves.easeOut),
    );
    _bodySlide = Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _entranceController,
            curve: const Interval(0.05, 0.75, curve: Curves.easeOutCubic),
          ),
        );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animStarted) return;
    _animStarted = true;
    // WCAG 2.3.3 — lewati animasi jika OS meminta "kurangi gerakan".
    if (MediaQuery.disableAnimationsOf(context)) {
      _entranceController.value = 1;
    } else {
      _entranceController.forward();
    }
  }

  Future<void> _loadUserData() async {
    try {
      final user = await _authService.getCurrentUser();
      final dash = await _pengurusService.getPengurusDashboard();
      NotifikasiService().refreshUnreadCount();
      final verif = await _pengurusService.getDaftarVerifikasi(status: 'menunggu');
      if (!mounted) return;
      setState(() {
        _currentUser = user;
        if (dash != null) {
          if (dash['overview'] != null) {
            _overview = Map<String, dynamic>.from(dash['overview']);
          }
          if (dash['aktivitas'] != null) {
            _aktivitas = List<Map<String, dynamic>>.from(dash['aktivitas']);
          }
          if (dash['statistik_kategori'] != null) {
            _kategoriStats = List<Map<String, dynamic>>.from(
              dash['statistik_kategori'],
            );
          }
        }
        if (verif['success'] == true && verif['counts'] != null) {
          final counts = verif['counts'] as Map<String, dynamic>;
          _wargaMenungguVerifikasi = (counts['menunggu'] as num?)?.toInt() ?? 0;
        }
        _isLoadingUser = false;
      });
    } catch (_) {
      // Sebelumnya: jika gagal, layar tertahan "Memuat..." selamanya.
      if (!mounted) return;
      setState(() => _isLoadingUser = false);
      _snack('Gagal memuat data. Tarik layar ke bawah untuk mencoba lagi.', background: AppColors.error);
    }
  }

  /// Durasi 5 detik untuk WCAG 2.2.1.
  void _snack(String message, {Color? background}) {
    showEcoSnack(
      context,
      message,
      kind: background == AppColors.error
          ? EcoSnackKind.error
          : EcoSnackKind.info,
      duration: const Duration(seconds: 5),
    );
  }

  Future<void> _handleLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const SolarIcon(
                SolarIcons.logoutBold,
                color: AppColors.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('Keluar Akun', style: AppTypography.h3())),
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
              backgroundColor: AppColors.error, // putih di atasnya 4.8:1
              minimumSize: const Size(96, _kTarget),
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
      Navigator.pushNamedAndRemoveUntil(
        context,
        '/login',
        (route) => false,
      );
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    void onNavTap(int index) {
      HapticFeedback.selectionClick();
      if (index == 0) return;
      if (index == 1) {
        Navigator.pushNamed(context, '/katalog').then((_) => _loadUserData());
      } else if (index == 2) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
        );
      } else if (index == 3) {
        Navigator.pushNamed(context, '/info').then((_) => _loadUserData());
      } else if (index == 4) {
        Navigator.pushNamed(context, '/profile').then((_) => _loadUserData());
      }
    }

    void onScanTap() {
      HapticFeedback.mediumImpact();
      EcoScanModal.showScannerOnly(context);
    }

    // AnnotatedRegion dihapus: AppBar sudah memakai SystemUiOverlayStyle.light
    // (ikon status bar terang di atas hijau). Wrapper lama menyatakan "dark".
    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: _buildAppBar(),
      body: EcoResponsiveBody(
        currentIndex: 0,
        onTap: onNavTap,
        onScanTap: onScanTap,
        centerLabel: 'Scan',
        centerIcon: SolarIcons.scannerBold,
        child: RefreshIndicator(
          color: AppColors.accentGreen,
          onRefresh: _loadUserData,
          child: FadeTransition(
            opacity: _bodyFade,
            child: SlideTransition(
              position: _bodySlide,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  EcoReveal(child: _buildHeader()),
                  const SizedBox(height: 16),
                  EcoReveal(delayMs: 60, child: _buildOverviewCard()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 120, child: _buildManagementSection()),
                  const SizedBox(height: 32),
                  EcoReveal(delayMs: 180, child: _buildActivitySection()),
                  const SizedBox(height: 32),
                  EcoReveal(delayMs: 240, child: _buildStatsSection()),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: EcoBottomNavBar(
        currentIndex: 0,
        onTap: onNavTap,
        onScanTap: onScanTap,
        centerLabel: 'Scan',
        centerIcon: SolarIcons.scannerBold,
      ),
    );
  }

  void _openCatatSetoran() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
    ).then((_) => _loadUserData());
  }

  // ---------------------------------------------------------------------------
  // TOP APP BAR (Figma Page 17)
  // ---------------------------------------------------------------------------
  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      flexibleSpace: Container(
        decoration: BoxDecoration(gradient: AppColors.heroGradient),
      ),
      foregroundColor: Colors.white, // 6.4:1
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsets.only(left: 20, top: 8, bottom: 8),
        child: Image.asset(
          'assets/images/Logo-Without-BG.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true, // dekoratif; judul sudah dibaca
          errorBuilder: (_, _, _) =>
              const SolarIcon(SolarIcons.leafBold, color: Colors.white, size: 28),
        ),
      ),
      titleSpacing: 6,
      title: Semantics(
        header: true,
        child: Text('Eco Plamo', style: AppTypography.h2(color: Colors.white)),
      ),
      actions: [
        const EcoNotifBell(iconSize: 26),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: PopupMenuButton<String>(
            tooltip: 'Menu Profil',
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onSelected: (v) {
              if (v == 'logout') _handleLogout();
            },
            icon: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.55),
                  width: 1.5,
                ),
              ),
              child: const SolarIcon(
                SolarIcons.userBold,
                color: Colors.white,
                size: 20,
              ),
            ),
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currentUser?['nama_lengkap'] ?? 'Pengurus',
                      style: AppTypography.h3(),
                    ),
                    Text(
                      _currentUser?['role_data']?['jabatan'] ?? 'Posko Warga',
                      style: AppTypography.caption(),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const SolarIcon(
                      SolarIcons.logoutBold,
                      color: AppColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Keluar',
                      style: AppTypography.bodyMedium(color: AppColors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // HEADER
  // ---------------------------------------------------------------------------
  Widget _buildHeader() {
    final jabatan = _currentUser?['role_data']?['jabatan'] ?? 'Posko Warga';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Halo, ',
                  style: AppTypography.bodyLarge(
                    color: AppColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.w400),
                ),
                TextSpan(text: '$_displayName!', style: AppTypography.h3()),
              ],
            ),
            maxLines: 2, // tidak terpotong total saat teks diperbesar
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const SolarIcon(
                SolarIcons.caseBold,
                size: 16,
                color: AppColors.accentGreen,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  jabatan,
                  style: AppTypography.caption(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // OVERVIEW CARD
  //  Hierarki: ANGKA (data) paling besar, judul kartu lebih kecil.
  //  (Sebelumnya judul 28sp lebih dominan daripada angkanya, dan label 10sp.)
  // ---------------------------------------------------------------------------
  Widget _buildOverviewCard() {
    final warga = _isLoadingUser ? '…' : '${_overview['total_warga'] ?? 0}';
    final kg = _isLoadingUser
        ? '…'
        : '${((_overview['total_sampah_kg'] as num?) ?? 0).toStringAsFixed(1)} Kg';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.houseGreen.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pengurus RT/RW',
            style: AppTypography.caption(color: _onGreen()),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text(
              'Kelola Warga & Sampah',
              style: AppTypography.h2(color: Colors.white), // 6.4–9.5:1
            ),
          ),
          const SizedBox(height: 16),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _statBadge(
                  icon: SolarIcons.usersGroupRoundedBold,
                  label: 'Warga Terdaftar',
                  value: warga,
                ),
                const SizedBox(width: 12),
                _statBadge(
                  icon: SolarIcons.trashBinTrashBold,
                  label: 'Total Sampah',
                  value: kg,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBadge({
    required SolarIconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Semantics(
        label: '$label: $value',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            // Putih di atas hitam 18% di atas hijau ≈ 8.7:1.
            color: Colors.black.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              SolarIcon(icon, size: 20, color: Colors.white),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: AppTypography.h1(color: Colors.white),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                textAlign: TextAlign.center,
                // Sebelumnya fontSize 10 (di bawah minimum 11–12sp pada design system).
                style: AppTypography.caption(
                  color: Colors.white,
                ).copyWith(fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MANAJEMEN SALDO & PENCAIRAN
  // ---------------------------------------------------------------------------
  Widget _buildManagementSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            'Manajemen Saldo & Pencairan',
            icon: SolarIcons.tuningSquareBold,
          ),
          // Row 1: Pengaturan Pencairan + Validasi Pencairan
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _manageTile(
                  icon: SolarIcons.tuningSquareBold,
                  label: 'Aturan Pencairan',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    _showPengaturanPencairanModal();
                  },
                ),
                const SizedBox(width: 12),
                _manageTile(
                  icon: SolarIcons.walletMoneyBold,
                  label: 'Validasi Pencairan',
                  badge: _pencairanMenunggu,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const KelolaPencairanScreen(),
                      ),
                    ).then((_) => _loadUserData());
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Row 2: Pengumuman Posko + Verifikasi Warga Baru
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _manageTile(
                  icon: SolarIcons.flagBold,
                  label: 'Pengumuman Posko',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const InfoScreen()),
                    ).then((_) => _loadUserData());
                  },
                ),
                const SizedBox(width: 12),
                _manageTile(
                  icon: SolarIcons.userCheckBold,
                  label: 'Verifikasi Warga',
                  badge: _wargaMenungguVerifikasi,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const VerifikasiWargaScreen(),
                      ),
                    ).then((_) => _loadUserData());
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Row 3: Validasi Setoran Warga (US-04) + Laporan & Ekspor Statistik (US-09)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _manageTile(
                  icon: SolarIcons.shieldCheckBold,
                  label: 'Validasi Setoran',
                  badge: _setoranMenunggu,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    _openCatatSetoran();
                  },
                ),
                const SizedBox(width: 12),
                _manageTile(
                  icon: SolarIcons.clipboardListBold,
                  label: 'Laporan & Ekspor',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LaporanPengurusScreen(),
                      ),
                    ).then((_) => _loadUserData());
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Pengganti FilledButton.tonalIcon. Alasan:
  ///  • Warna tonal default M3 tidak terkendali & bentrok dengan filledButtonTheme baru.
  ///  • Label panjang ("Pengaturan Pencairan") tidak muat di tombol setengah lebar.
  /// Tile: batas 3.3:1, tinggi >= 96dp, teks 14sp textPrimary (≈16:1).
  Widget _manageTile({
    required SolarIconData icon,
    required String label,
    required VoidCallback onPressed,
    int badge = 0,
    bool fullWidth = false,
  }) {
    final tile = Semantics(
      button: true,
      excludeSemantics: true,
      label: badge > 0 ? '$label, $badge menunggu' : label,
      onTap: onPressed,
      child: Stack(
        clipBehavior: Clip.none,
        fit: fullWidth ? StackFit.loose : StackFit.expand,
        children: [
          Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: AppColors.border, width: 1),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: fullWidth ? 60 : 96,
                  minWidth: fullWidth ? double.infinity : 0,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: fullWidth ? 14 : 12,
                  ),
                  child: fullWidth
                      ? Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.mintWash,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: SolarIcon(
                                icon,
                                color: AppColors.accentGreen,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                label,
                                style: AppTypography.bodyMedium(
                                  color: AppColors.textPrimary,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SolarIcon(
                              SolarIcons.arrowRightBold,
                              color: AppColors.textSecondary,
                              size: 22,
                            ),
                          ],
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.mintWash,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: SolarIcon(
                                icon,
                                color: AppColors.accentGreen,
                                size: 22,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              label,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyMedium(
                                color: AppColors.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
          if (badge > 0)
            Positioned(top: -6, right: -6, child: _countBadge(badge)),
        ],
      ),
    );
    return fullWidth ? tile : Expanded(child: tile);
  }

  Widget _countBadge(int count) {
    return Container(
      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.error, // putih di atasnya 4.8:1
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        // Sebelumnya TextStyle mentah 10sp di luar token tipografi.
        style: AppTypography.caption(
          color: Colors.white,
        ).copyWith(fontWeight: FontWeight.w700, height: 1),
      ),
    );
  }

  Widget _sectionHeader(String title, {SolarIconData? icon}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SolarIcon(icon, color: AppColors.accentGreen, size: 18),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Semantics(
              header: true, // TalkBack/VoiceOver bisa lompat antar bagian
              child: Text(title, style: AppTypography.h3()),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // AKTIVITAS TERKINI
  // ---------------------------------------------------------------------------
  Widget _buildActivitySection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader('Aktivitas Terkini', icon: SolarIcons.historyBold),
          Container(
            decoration: _cardDecoration(),
            child: _aktivitas.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        const EcoIllustration(
                          asset: 'no-data_ig65',
                          size: 80,
                          fallbackIcon: SolarIcons.historyBold,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Belum ada aktivitas baru.',
                          style: AppTypography.bodySmall(
                            color: AppColors.textSecondary,
                          ).copyWith(height: 1.5),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      for (int i = 0; i < _aktivitas.length; i++) ...[
                        _activityItem(
                          icon: _aktivitas[i]['icon'] == 'person_add'
                              ? SolarIcons.userPlusBold
                              : SolarIcons.trashBinTrashBold,
                          title: _aktivitas[i]['title'] ?? 'Aktivitas',
                          value:
                              _aktivitas[i]['description'] ??
                              _aktivitas[i]['value'] ??
                              '',
                          time: _aktivitas[i]['time'] ?? 'Baru saja',
                        ),
                        if (i != _aktivitas.length - 1)
                          const Divider(
                            height: 1,
                            indent: 68,
                            endIndent: 16,
                            color: AppColors.borderLight,
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _activityItem({
    required SolarIconData icon,
    required String title,
    required String value,
    required String time,
  }) {
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                borderRadius: BorderRadius.circular(14),
              ),
              child: SolarIcon(icon, color: AppColors.accentGreen, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    // Judul = teks terpenting baris -> textPrimary (≈16:1),
                    // bukan textSecondary seperti sebelumnya.
                    style: AppTypography.bodyMedium(
                      color: AppColors.textPrimary,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(value, style: AppTypography.caption()),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Batasi lebar agar waktu panjang tidak mendorong/overflow baris.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Text(
                time,
                textAlign: TextAlign.right,
                style: AppTypography.caption(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // STATISTIK
  // ---------------------------------------------------------------------------
  Widget _buildStatsSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sebelumnya judul ini berupa teks 14sp biasa di dalam kartu, berbeda
          // dari dua bagian lain (prinsip kesamaan/konsistensi Gestalt).
          _sectionHeader(
            'Statistik Kategori Sampah',
            icon: SolarIcons.chartSquareBold,
          ),
          Container(
            width: double.infinity,
            decoration: _cardDecoration(),
            padding: const EdgeInsets.all(16),
            child: _kategoriStats.isEmpty
                ? Column(
                    children: [
                      const EcoIllustration(
                        asset: 'no-data_ig65',
                        size: 80,
                        fallbackIcon: SolarIcons.chartSquareBold,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Belum ada data statistik.',
                        style: AppTypography.bodySmall(
                          color: AppColors.textSecondary,
                        ).copyWith(height: 1.5),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      for (int i = 0; i < _kategoriStats.length; i++) ...[
                        _statBar(
                          label:
                              '${_kategoriStats[i]['kategori']} (${(_kategoriStats[i]['total_kg'] as num?)?.toStringAsFixed(1) ?? '0'} Kg)',
                          value:
                              ((_kategoriStats[i]['persentase'] as num?)
                                          ?.toInt() ??
                                      0)
                                  .clamp(0, 100),
                          color: AppColors.accentGreen,
                        ),
                        if (i != _kategoriStats.length - 1)
                          const SizedBox(height: 16),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statBar({
    required String label,
    required int value,
    required Color color,
  }) {
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              // Label & persentase = data -> 14sp (sebelumnya caption 12sp).
              child: Text(
                label,
                style: AppTypography.bodyMedium(color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$value%', // angka tertulis -> nilai tidak hanya lewat panjang bar
              style: AppTypography.bodyMedium(
                color: color,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: value / 100,
            // Fill hijau vs track: ≈4.9:1 (≥3:1 untuk komponen UI).
            backgroundColor: AppColors.borderLight,
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 8,
            semanticsLabel: label,
            semanticsValue: '$value persen',
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PENGATURAN PENCAIRAN (bottom sheet)
  // ---------------------------------------------------------------------------
  Future<void> _showPengaturanPencairanModal() async {
    final message = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PengaturanPencairanSheet(authService: _pengurusService),
    );
    if (message != null && mounted) {
      _snack(message);
      _loadUserData();
    }
  }
}
