import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../services/notifikasi_service.dart';
import '../../services/realtime_service.dart';
import '../../services/warga_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_bottom_nav.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_notif_bell.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../../widgets/eco_snackbar.dart';
import '../../utils/kategori_icon.dart';
import '../../utils/qr_payload.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'ajukan_setoran_screen.dart';
import 'riwayat_mutasi_screen.dart';

// =============================================================================
// ACCESSIBILITY / READABILITY RULES USED IN THIS FILE
//  • WCAG 1.4.3  Text contrast  >= 4.5:1 (normal text), 3:1 (large text)
//  • WCAG 1.4.11 Non-text contrast >= 3:1 (input borders, chips, icons)
//  • WCAG 1.4.1  Colour is never the only carrier of meaning
//  • WCAG 1.4.4  Layout survives text scaling up to 200%
//  • WCAG 2.5.8 / Material / Apple HIG: touch targets >= 48dp
//  • WCAG 3.3.1  Errors are shown inline as text, not only in a transient snackbar
//  • WCAG 4.1.2 / 1.3.1  Names, roles, values and headings exposed to TalkBack/VoiceOver
//  • WCAG 2.3.3  Honour "reduce motion" (MediaQuery.disableAnimations)
// =============================================================================


/// Putih di atas hijau: alpha >= 0.85 -> kontras >= 5.1:1 terhadap #006D44.
Color _onGreen([double alpha = 0.85]) => Colors.white.withValues(alpha: alpha);

/// Fill progress di atas hijau: 4.2:1 terhadap #006D44 (min. 3:1 untuk komponen UI).
const Color _progressFill = Color(0xFF6EE7B7);

/// Ukuran target sentuh minimum (WCAG 2.5.8 / Material 48dp).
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

class WargaDashboard extends StatefulWidget {
  const WargaDashboard({super.key});

  @override
  State<WargaDashboard> createState() => _WargaDashboardState();
}

class _WargaDashboardState extends State<WargaDashboard>
    with TickerProviderStateMixin {
  static const String _fallbackName = 'Warga';

  final AuthService _authService = AuthService();
  final WargaService _wargaService = WargaService();
  Map<String, dynamic>? _currentUser;
  bool _isLoadingUser = true;
  bool _isLoadingDashboard = false;
  bool _balanceVisible = true;
  bool _isSubmittingPencairan = false;
  int? _selectedPencairanNominal;
  final TextEditingController _pencairanNominalCtrl = TextEditingController();

  // --- State fields (diisi dari API) ----------------------------------------
  int _saldo = 0;
  int _minPencairan = 50000;
  int _maksimalPerWarga = 0;
  bool _jadwalAktif = false;
  String _nextRedeem = '-';
  String _tanggalMulai = '-';
  String _tanggalSelesai = '-';
  Map<String, dynamic>? _pencairanMenunggu;
  Map<String, dynamic> _kontribusiData = {};
  List<_AktivitasData> _aktivitasList = [];
  List<_LeaderboardItem> _klasemenList = [];

  double get _progress =>
      _minPencairan > 0 ? (_saldo / _minPencairan).clamp(0.0, 1.0) : 0.0;

  static const List<int> _presetStandar = [50000, 100000, 150000];

  /// Chip nominal cepat: preset standar + batas maksimal per warga
  /// (bila belum termasuk preset), diurutkan naik.
  List<int> get _nominalChips {
    final chips = List<int>.from(_presetStandar)
        .where((v) => _maksimalPerWarga <= 0 || v <= _maksimalPerWarga)
        .toList();
    if (_maksimalPerWarga > 0 && !_presetStandar.contains(_maksimalPerWarga)) {
      chips.add(_maksimalPerWarga);
    }
    chips.sort();
    // Batasi maksimal 4 chip agar muat satu baris
    return chips.length > 4 ? chips.sublist(chips.length - 4) : chips;
  }

  static const Map<int, Color> _medal = {
    1: AppColors.prestigeGold, // Gold untuk peringkat #1
    2: AppColors.upliftSlate, // Slate untuk peringkat #2
    3: AppColors.accentDark, // Dark green untuk peringkat #3
  };

  late final AnimationController _entranceController;
  late final Animation<double> _bodyFade;
  late final Animation<Offset> _bodySlide;
  late final AnimationController _progressController;
  late final Animation<double> _progressValue;
  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  String get _displayName => _isLoadingUser
      ? 'Memuat...'
      : (_currentUser?['nama_lengkap'] ?? _fallbackName);

  String get _balanceText => _isLoadingUser ? 'Memuat…' : formatRupiah(_saldo);

  String get _nextRedeemLabel {
    if (_tanggalMulai == '-' || _tanggalSelesai == '-') {
      return 'Belum dijadwalkan';
    }
    return '${_formatDate(_tanggalMulai)} s/d ${_formatDate(_tanggalSelesai)}';
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
        'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    } catch (_) {
      return dateStr;
    }
  }

  String get _bulanTahunAktif {
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    final now = DateTime.now();
    return '${months[now.month - 1]} ${now.year}';
  }

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _loadAllData();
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
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    );
    _progressValue = Tween<double>(begin: 0, end: 1.0).animate(
      CurvedAnimation(parent: _progressController, curve: Curves.easeOutCubic),
    );
    _entranceController.forward();
  }

  Future<void> _loadAllData() async {
    _loadUserData();
    NotifikasiService().refreshUnreadCount();
  }

  void _playProgress() {
    if (!mounted) return;
    _progressController.reset();
    if (_reduceMotion) {
      _progressController.value = 1.0;
    } else {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) _progressController.forward();
      });
    }
  }

  Future<void> _loadUserData() async {
    final user = await _authService.refreshCurrentUser();
    if (!mounted) return;
    setState(() {
      _currentUser = user;
      if (user != null && user['role_data'] != null) {
        final roleData = user['role_data'];
        if (roleData['total_saldo'] != null) {
          _saldo = (roleData['total_saldo'] as num).toInt();
        }
      }
    });

    try {
      final dash = await _wargaService.getWargaDashboard();
      if (!mounted) return;
      setState(() {
        if (dash != null) {
          if (dash['user'] != null) {
            _currentUser = {...?_currentUser, ...dash['user']};
          }
          _saldo = (dash['saldo'] as num?)?.toInt() ?? _saldo;
          _minPencairan = (dash['min_pencairan'] as num?)?.toInt() ?? 50000;
          final pp = dash['pengaturan_pencairan'];
          if (pp != null) {
            _maksimalPerWarga = (pp['maksimal_per_warga'] as num?)?.toInt() ?? 0;
            _jadwalAktif = pp['is_active'] == true;
            _tanggalMulai = pp['tanggal_mulai']?.toString() ?? '-';
            _tanggalSelesai = pp['tanggal_selesai']?.toString() ?? '-';
          }
          _nextRedeem = dash['next_redeem'] ?? '-';
          _pencairanMenunggu = dash['pencairan_menunggu'];
          if (dash['kontribusi'] != null) {
            _kontribusiData = Map<String, dynamic>.from(dash['kontribusi']);
          }
          if (dash['aktivitas'] != null) {
            _aktivitasList = (dash['aktivitas'] as List).map((a) {
              return _AktivitasData(
                title: a['title'] ?? 'Setoran',
                weight: a['weight'] ?? '0 Kg',
                date: a['date'] ?? '-',
                nominal: a['nominal'] ?? '+Rp 0',
                icon: kategoriIconFor(
                  a['title']?.toString() ?? a['icon']?.toString(),
                ),
                color: kategoriColorFor(
                  name: a['title']?.toString(),
                  jenis: a['jenis']?.toString(),
                ),
              );
            }).toList();
          }
          if (dash['klasemen'] != null) {
            _klasemenList = (dash['klasemen'] as List).map((k) {
              return _LeaderboardItem(
                rank: (k['rank'] as num?)?.toInt() ?? 1,
                name: k['nama'] ?? 'Warga',
                weight:
                    '${(k['total_kg'] as num?)?.toStringAsFixed(1) ?? '0'} Kg',
                isMe: k['is_current_user'] == true,
              );
            }).toList();
          }
          _playProgress();
        }
        _isLoadingUser = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingUser = false);
    }
  }

  void _toggleBalance() {
    HapticFeedback.selectionClick();
    setState(() => _balanceVisible = !_balanceVisible);
  }

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    setState(() => _isLoadingDashboard = true);
    final data = await _wargaService.getWargaDashboard();
    if (!mounted) return;
    setState(() {
      if (data != null) {
        _saldo = (data['saldo'] as num?)?.toInt() ?? _saldo;
        _minPencairan = (data['min_pencairan'] as num?)?.toInt() ?? _minPencairan;
        final pp = data['pengaturan_pencairan'];
        if (pp != null) {
          _maksimalPerWarga = (pp['maksimal_per_warga'] as num?)?.toInt() ?? 0;
          _jadwalAktif = pp['is_active'] == true;
          _tanggalMulai = pp['tanggal_mulai']?.toString() ?? '-';
          _tanggalSelesai = pp['tanggal_selesai']?.toString() ?? '-';
        }
        _nextRedeem = data['next_redeem'] ?? _nextRedeem;
        _pencairanMenunggu = data['pencairan_menunggu'];
      }
      _isLoadingDashboard = false;
    });
    _progressController.reset();
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _progressController.forward();
    });
  }

  Future<void> _handleLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: AppColors.error,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text('Keluar Akun', style: AppTypography.h3())),
          ],
        ),
        content: Text(
          'Apakah kamu yakin ingin keluar dari akun Eco Plamo?',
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
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
    _progressController.dispose();
    _pencairanNominalCtrl.dispose();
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
        Navigator.pushNamed(context, '/katalog');
      } else if (index == 2) {
        EcoScanModal.show(context);
      } else if (index == 3) {
        Navigator.pushNamed(context, '/info');
      } else if (index == 4) {
        Navigator.pushNamed(context, '/profile');
      }
    }

    void onScanTap() {
      Navigator.pushNamed(context, '/warga/ajukan-setoran');
    }

    // AnnotatedRegion dihapus: AppBar sudah mengatur systemOverlayStyle.light
    // (ikon status bar terang di atas hijau). Wrapper lama menyatakan "dark"
    // sehingga membingungkan dan berisiko ikon gelap di atas hijau.
    final roleData = _currentUser?['role_data'];
    final statusVerifikasi = roleData is Map
        ? roleData['status_verifikasi']?.toString()
        : null;
    final isPendingVerification = statusVerifikasi == 'menunggu';

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: _buildAppBar(),
      body: EcoResponsiveBody(
        currentIndex: 0,
        onTap: onNavTap,
        onScanTap: onScanTap,
        child: isPendingVerification
            ? _buildPendingVerification()
            : RefreshIndicator(
          color: AppColors.accentGreen,
          onRefresh: _loadAllData,
          child: FadeTransition(
            opacity: _bodyFade,
            child: SlideTransition(
              position: _bodySlide,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _StickyGreetingDelegate(
                      builder: _buildGreeting,
                      color: AppColors.canvasWarm,
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: 32),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        EcoReveal(delayMs: 60, child: _buildPocketCard()),
                        const SizedBox(height: 16),
                        EcoReveal(delayMs: 120, child: _buildCta()),
                        const SizedBox(height: 32),
                        EcoReveal(delayMs: 180, child: _buildKontribusi()),
                        const SizedBox(height: 32),
                        EcoReveal(delayMs: 240, child: _buildAktivitas()),
                        const SizedBox(height: 32),
                        EcoReveal(delayMs: 300, child: _buildKlasemen()),
                      ]),
                    ),
                  ),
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
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PENDING VERIFICATION — warga 'menunggu' hanya bisa melihat status & QR
  // registrasi; semua fitur diblokir (juga ditegakkan di backend).
  // ---------------------------------------------------------------------------
  Widget _buildPendingVerification() {
    final roleData = _currentUser?['role_data'];
    final roleMap = roleData is Map ? roleData : const {};
    final idPengguna = _currentUser?['id_pengguna']?.toString() ?? '';
    final nomorTiket = roleMap['nomor_tiket']?.toString() ?? '-';
    final nama = _currentUser?['nama_lengkap']?.toString() ?? _fallbackName;
    final payload = buildWargaQrPayload(
      idPengguna: idPengguna,
      nomorTiket: nomorTiket == '-' ? null : nomorTiket,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.borderLight, width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.goldLightTint.withValues(alpha: 0.25),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.prestigeGold.withValues(alpha: 0.6),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  color: AppColors.prestigeGold,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Menunggu Verifikasi',
                style: AppTypography.h3().copyWith(fontSize: 18),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Halo $nama, akun Anda sudah terdaftar tetapi belum '
                'diaktifkan oleh pengurus. Tunjukkan QR di bawah ini '
                'kepada pengurus di posko untuk verifikasi domisili.',
                style: AppTypography.bodySmall(
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.brandEmerald.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: QrImageView(
                  data: payload,
                  version: QrVersions.auto,
                  size: 180,
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: AppColors.brandEmerald,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.brandEmerald,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.mintWash,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'No. Tiket: $nomorTiket',
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brandEmerald,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await AuthService().logout();
                    if (!mounted) return;
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      '/login',
                      (route) => false,
                    );
                  },
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Keluar'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Setelah pengurus memverifikasi akun Anda, semua fitur '
          'Eco Plamo akan terbuka otomatis.',
          style: AppTypography.bodySmall(color: AppColors.textSecondary),
          textAlign: TextAlign.center,
        ),
      ],
    );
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
          excludeFromSemantics:
              true, // dekoratif; judul "Eco Plamo" sudah dibaca
          errorBuilder: (_, _, _) =>
              const Icon(Icons.eco_rounded, color: Colors.white, size: 28),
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
              if (v == 'profile') {
                Navigator.pushNamed(context, '/profile');
              } else if (v == 'logout') {
                _handleLogout();
              }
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
              child: const Icon(
                Icons.person_rounded,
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
                    Text(_displayName, style: AppTypography.h3()),
                    Text(
                      _currentUser?['no_whatsapp'] ?? '',
                      style: AppTypography.caption(),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'profile',
                child: Row(
                  children: [
                    const Icon(
                      Icons.person_outline_rounded,
                      color: AppColors.accentGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Profil Saya',
                      style: AppTypography.bodyMedium(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    const Icon(
                      Icons.logout_rounded,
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
  // GREETING
  // ---------------------------------------------------------------------------
  Widget _buildGreeting() {
    final String blok =
        _currentUser?['role_data']?['alamat'] ??
        _currentUser?['role_data']?['blok_rumah'] ??
        _currentUser?['alamat'] ??
        _currentUser?['blok_rumah'] ??
        '-';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Row(
        children: [
          Expanded(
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
                      TextSpan(
                        text: '$_displayName!',
                        style: AppTypography.h3(),
                      ),
                    ],
                  ),
                  // 2 baris: nama panjang / teks diperbesar tidak terpotong total.
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.home_outlined,
                          size: 18,
                          color: AppColors.accentGreen,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            blok,
                            style: AppTypography.caption(color: AppColors.textSecondary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const EcoIllustration(
            asset: 'eco-conscious_oqny',
            size: 72,
            fallbackIcon: Icons.eco_rounded,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // POCKET CARD
  // ---------------------------------------------------------------------------
  Widget _buildPocketCard() {
    final pct = (_progress * 100).round();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.houseGreen.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrap (bukan Row+Spacer): tidak overflow saat teks diperbesar.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 8,
            spacing: 8,
            children: [
              _pocketBadge(
                icon: Icons.workspace_premium_rounded,
                iconColor:
                    AppColors.prestigeGold, // Gold untuk tier/rewards
                label: 'Peringkat ${_kontribusiData['peringkat'] ?? '#1'}',
              ),
              _pocketBadge(
                icon: Icons.recycling_rounded,
                iconColor: _onGreen(0.9),
                label:
                    '${((_kontribusiData['total_sampah_kg'] as num?) ?? 0).toStringAsFixed(1)} Kg terkumpul',
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Balance
          Text('In Pocket', style: AppTypography.caption(color: _onGreen())),
          const SizedBox(height: 4),
          Semantics(
            button: true,
            excludeSemantics:
                true, // bacakan label ini, bukan "titik titik titik"
            label: _balanceVisible
                ? 'Saldo ${formatRupiah(_saldo)}. Ketuk untuk menyembunyikan saldo'
                : 'Saldo disembunyikan. Ketuk untuk menampilkan saldo',
            onTap: _toggleBalance,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleBalance,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: _kTarget),
                child: Row(
                  children: [
                    Flexible(
                      child: AnimatedSwitcher(
                        duration: _reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        child: FittedBox(
                          key: ValueKey(_balanceVisible),
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _balanceVisible
                                ? _balanceText
                                : 'Rp ******',
                            style: AppTypography.displayBold(
                              color: Colors.white, // 6.4–9.5:1
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      _balanceVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: _onGreen(0.9),
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Progress
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'Minimum pencairan ($pct%)',
                  style: AppTypography.caption(color: _onGreen()),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatRupiah(_minPencairan),
                style: AppTypography.caption(
                  color: Colors.white,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AnimatedBuilder(
              animation: _progressController,
              builder: (_, _) => LinearProgressIndicator(
                value: _progressValue.value * _progress,
                backgroundColor: _onGreen(0.15),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accentLight),
                minHeight: 10,
                semanticsLabel: 'Progres menuju minimum pencairan',
                semanticsValue: '$pct persen',
              ),
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: _onGreen(0.14)),
          const SizedBox(height: 16),

          // Tanggal Redeem
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: _onGreen(0.9),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Tanggal Redeem: ',
                        style: AppTypography.caption(color: _onGreen()),
                      ),
                      TextSpan(
                        text: _nextRedeemLabel,
                        style: AppTypography.caption(
                          color: Colors.white,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pocketBadge({
    required IconData icon,
    required Color iconColor,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: AppTypography.caption(
                color: Colors.white,
              ).copyWith(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CTA — 1 aksi utama (full width) + 2 aksi sekunder berlabel
  //  • Hierarki visual jelas (primer vs sekunder), muat di layar 360dp
  //  • Tidak ada tombol ikon-saja (Nielsen #6: recognition rather than recall)
  //  • Status "menunggu" jadi banner permanen, bukan snackbar 2 detik
  // ---------------------------------------------------------------------------
  Widget _buildCta() {
    final pending = _pencairanMenunggu != null;
    final pendingNominal =
        (_pencairanMenunggu?['nominal'] as num?)?.toInt() ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (pending) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.warningDark.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.hourglass_empty_rounded,
                    color: AppColors.warningDark,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Pengajuan pencairan ${formatRupiah(pendingNominal)} sedang menunggu validasi pengurus.',
                      style: AppTypography.bodyMedium(
                        color: AppColors.textPrimary,
                      ).copyWith(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                elevation: 0,
              ),
              icon: Icon(
                pending
                    ? Icons.hourglass_empty_rounded
                    : !_jadwalAktif
                        ? Icons.event_busy_rounded
                        : (_minPencairan > _saldo)
                        ? Icons.lock_outline_rounded
                        : Icons.account_balance_wallet_outlined,
                size: 22,
              ),
              label: Text(
                pending
                    ? 'Menunggu Validasi'
                    : !_jadwalAktif
                        ? 'Jadwal Tidak Aktif'
                        : (_minPencairan > _saldo)
                        ? 'Saldo Kurang'
                        : 'Cairkan Saldo',
              ),
              onPressed: pending
                  ? null
                  : (!_jadwalAktif || _minPencairan > _saldo)
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      _showPencairanBottomSheet();
                    },
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accentGreen,
                side: const BorderSide(color: AppColors.accentGreen, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                backgroundColor: Colors.transparent,
              ),
              icon: const Icon(Icons.recycling_rounded, size: 22),
              label: const Text('Ajukan Setor Sampah'),
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const AjukanSetoranScreen(),
                  ),
                ).then((_) => _loadUserData());
              },
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _secondaryAction(
                  icon: Icons.qr_code_rounded,
                  label: 'QR Warga',
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    _showWargaQrModal();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _secondaryAction(
                  icon: Icons.receipt_long_rounded,
                  label: 'Riwayat',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const RiwayatMutasiScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _secondaryAction({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      // Border hijau 6.4:1 (≥3:1 untuk batas komponen), teks hijau 6.4:1.
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: AppColors.accentGreen, width: 2),
        foregroundColor: AppColors.accentGreen,
        minimumSize: const Size(0, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        textStyle: AppTypography.button().copyWith(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      icon: Icon(icon, size: 22),
      label: Text(label),
      onPressed: onPressed,
    );
  }

  void _showWargaQrModal() {
    final userId = _currentUser?['id_pengguna']?.toString() ?? '1';
    final nama = _currentUser?['nama_lengkap']?.toString() ?? _fallbackName;
    final wa = _currentUser?['no_whatsapp']?.toString() ?? '-';
    final blok =
        _currentUser?['role_data']?['alamat'] ??
        _currentUser?['role_data']?['blok_rumah'] ??
        _currentUser?['alamat'] ??
        '-';

    // QR Payload Format: ECOPLAMO:WARGA:<id>:<no_whatsapp>
    final qrPayload = 'ECOPLAMO:WARGA:$userId:$wa';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.border, // 3.3:1 (sebelumnya grey.shade300 ≈1.5:1)
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.mintWash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.qr_code_2_rounded,
                        color: AppColors.accentGreen,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Kartu QR Warga',
                              style: AppTypography.h3(),
                            ),
                          ),
                          Text(
                            'Tunjukkan QR ini ke Pengurus Posko',
                            style: AppTypography.caption(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.canvasWarm,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.borderLight),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderLight),
                        ),
                        child: Semantics(
                          image: true,
                          label: 'Kode QR milik $nama, ID $userId',
                          excludeSemantics: true,
                          child: QrImageView(
                            data: qrPayload,
                            version: QrVersions.auto,
                            size: 220.0,
                            eyeStyle: const QrEyeStyle(
                              eyeShape: QrEyeShape.square,
                              color: AppColors.accentGreen,
                            ),
                            dataModuleStyle: const QrDataModuleStyle(
                              dataModuleShape: QrDataModuleShape.square,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        nama,
                        style: AppTypography.h3(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '$blok  •  $wa',
                        style: AppTypography.caption(
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.mintWash,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'ID: #$userId',
                          style: AppTypography.caption(
                            color: AppColors.accentGreen,
                          ).copyWith(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Pengurus dapat memindai kode ini langsung saat menimbang sampah untuk input tanpa ketik manual.',
                  // Paragraf: line-height 1.5 (WCAG 1.4.12) & warna 8.4:1.
                  style: AppTypography.bodySmall(
                    color: AppColors.textSecondary,
                  ).copyWith(height: 1.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accentGreen,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 56),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Tutup'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION HEADER
  // ---------------------------------------------------------------------------
  Widget _sectionHeader(
    String title, {
    String? subtitle,
    Widget? trailing,
    TextStyle? style,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.accentGreen, size: 20),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // header: true -> pengguna TalkBack/VoiceOver bisa lompat antar bagian.
                Semantics(
                  header: true,
                  child: Text(title, style: style ?? AppTypography.h3()),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppTypography.caption(color: AppColors.textSecondary)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // KONTRIBUSI — grid 2x2 (1 kolom bila teks diperbesar > 130%)
  // ---------------------------------------------------------------------------
  Widget _buildKontribusi() {
    final totalKg =
        (_kontribusiData['total_sampah_kg'] as num?)?.toStringAsFixed(1) ?? '0';
    final totalCair =
        (_kontribusiData['total_dicairkan_rp'] as num?)?.toInt() ?? 0;
    final totalSetor =
        (_kontribusiData['jumlah_setoran'] as num?)?.toInt() ?? 0;
    final rank = _kontribusiData['peringkat']?.toString() ?? '#1';

    final items = [
      _KontribusiItem(
        icon: Icons.delete_outline_rounded,
        title: 'Total Sampah',
        value: totalKg,
        unit: 'Kilogram',
        accent: AppColors.accentGreen,
      ),
      _KontribusiItem(
        icon: Icons.payments_outlined,
        title: 'Total Dicairkan',
        value: formatRupiah(totalCair),
        unit: 'Keseluruhan',
        accent: AppColors.infoDark,
      ),
      _KontribusiItem(
        icon: Icons.swap_horiz_rounded,
        title: 'Jumlah Setoran',
        value: '$totalSetor',
        unit: 'Transaksi',
        accent: AppColors.accentDark,
      ),
      _KontribusiItem(
        icon: Icons.emoji_events_outlined,
        title: 'Peringkat Saat Ini',
        value: rank,
        unit: 'Bulan Ini',
        accent: AppColors.prestigeGold,
      ),
    ];

    // WCAG 1.4.4 — tinggi sel mengikuti skala teks sistem (sebelumnya fixed 110).
    final double factor = (MediaQuery.textScalerOf(context).scale(14) / 14)
        .clamp(1.0, 2.0)
        .toDouble();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Kontribusi Kamu',
          icon: Icons.volunteer_activism_rounded,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceCeramic,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(_bulanTahunAktif, style: AppTypography.caption(color: AppColors.textSecondary)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: factor > 1.3 ? 1 : 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              mainAxisExtent: 112 * factor,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final item = items[i];
              return Semantics(
                container: true,
                excludeSemantics: true,
                label: '${item.title}: ${item.value} ${item.unit}',
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: _cardDecoration(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: item.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              item.icon,
                              color: item.accent,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.title,
                              style: AppTypography.caption(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(item.value, style: AppTypography.h2()),
                          ),
                          Text(item.unit, style: AppTypography.caption()),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // AKTIVITAS TERAKHIR
  // ---------------------------------------------------------------------------
  Widget _buildAktivitas() {
    final activities = _aktivitasList;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Aktivitas Terakhir',
          // Sebelumnya GestureDetector + teks 12sp (≈15dp tinggi, tanpa semantik).
          trailing: TextButton(
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accentGreen,
              minimumSize: const Size(_kTarget, _kTarget),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const RiwayatMutasiScreen()),
              );
            },
            child: Text(
              'Lihat Semua',
              style: AppTypography.bodyMedium(
                color: AppColors.accentGreen,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            decoration: _cardDecoration(),
            child: activities.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        const EcoIllustration(
                          asset: 'plants_md5c',
                          size: 90,
                          fallbackIcon: Icons.eco_rounded,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Belum ada setoran. Saldo dan riwayat akan muncul setelah pengurus mencatat timbangan.',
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
                      for (int i = 0; i < activities.length; i++) ...[
                        MergeSemantics(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 14,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: activities[i]
                                        .color
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    activities[i].icon,
                                    color: activities[i].color,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        activities[i].title,
                                        style: AppTypography.bodyMedium(
                                          color: AppColors.textPrimary,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${activities[i].weight}  \u00B7  ${activities[i].date}',
                                        style: AppTypography.caption(color: AppColors.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Nominal = data terpenting baris ini -> 14sp bold
                                // (sebelumnya 12sp). Tanda "+" membawa makna selain warna.
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.mintWash,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    activities[i].nominal,
                                    style: AppTypography.bodyMedium(
                                      color: AppColors.accentGreen,
                                    ).copyWith(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (i != activities.length - 1)
                          const Divider(
                            height: 1,
                            indent: 76,
                            endIndent: 18,
                            color: AppColors.borderLight,
                          ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // KLASEMEN PLAMO GARDEN
  // ---------------------------------------------------------------------------
  Widget _rankBadge(int rank) {
    final color = _medal[rank];
    // Nomor ditampilkan di semua peringkat; medali hanya MENAMBAH warna.
    // (Sebelumnya 3 ikon identik dibedakan oleh warna saja -> gagal WCAG 1.4.1.)
    // Peringkat #1 mendapat bentuk daun (leaf shape) sesuai DESIGN_SYSTEM v3.
    if (rank == 1) {
      return SizedBox(
        width: 32,
        height: 32,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.prestigeGold,
            borderRadius: AppRadius.leaf,
          ),
          child: Center(
            child: Text(
              '$rank',
              style: AppTypography.caption(
                color: Colors.white,
              ).copyWith(fontWeight: FontWeight.w700, height: 1, fontSize: 14),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: 28,
      height: 28,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Center(
          child: Text(
            '$rank',
            style: AppTypography.caption(
              color: color != null ? Colors.white : AppColors.textMuted,
            ).copyWith(fontWeight: FontWeight.w700, height: 1),
          ),
        ),
      ),
    );
  }

  Widget _buildKlasemen() {
    final entries = _klasemenList.isNotEmpty
        ? _klasemenList
        : [
            _LeaderboardItem(
              rank: 1,
              name: _displayName,
              weight: '0 Kg',
              isMe: true,
            ),
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Klasemen Plamo Garden',
          subtitle: _bulanTahunAktif,
          style: AppTypography.sectionTitle(),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.mintWash,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Top 5',
              style: AppTypography.caption(
                color: AppColors.accentGreen,
              ).copyWith(fontWeight: FontWeight.w600, fontSize: 12),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: _cardDecoration(),
            child: Column(
              children: [
                for (int i = 0; i < entries.length; i++) ...[
                  MergeSemantics(
                    child: Container(
                      color: entries[i].isMe
                          ? AppColors.mintWash.withValues(alpha: 0.6)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Semantics(
                            label: 'Peringkat ${entries[i].rank}',
                            excludeSemantics: true,
                            child: _rankBadge(entries[i].rank),
                          ),
                          const SizedBox(width: 14),
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: entries[i].isMe
                                ? AppColors.accentGreen
                                : AppColors.mintWash,
                            child: Text(
                              _initial(
                                entries[i].name,
                              ), // aman untuk nama kosong
                              style: AppTypography.caption(
                                color: entries[i].isMe
                                    ? Colors.white
                                    : AppColors.accentGreen,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    entries[i].name,
                                    style:
                                        AppTypography.bodyMedium(
                                          color: AppColors.textPrimary,
                                        ).copyWith(
                                          fontWeight: entries[i].isMe
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (entries[i].isMe) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.accentGreen,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'Saya',
                                      style: AppTypography.caption(
                                        color: Colors.white,
                                      ).copyWith(fontWeight: FontWeight.w700, fontSize: 11),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            entries[i].weight,
                            style: AppTypography.bodyMedium(
                              color: AppColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (i != entries.length - 1)
                    const Divider(
                      height: 1,
                      indent: 68,
                      color: AppColors.borderLight,
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _initial(String name) {
    final t = name.trim();
    return t.isEmpty ? '?' : t.characters.first.toUpperCase();
  }

  // ---------------------------------------------------------------------------
  // PENCAIRAN BOTTOM SHEET (Figma Halaman 10 & 11)
  // ---------------------------------------------------------------------------
  void _showPencairanBottomSheet() {
    final int kurang = (_minPencairan - _saldo).clamp(0, _minPencairan);
    final int persen = (_progress * 100).round();
    final bool jadwalTutup = !_jadwalAktif;
    final bool saldomKurang = kurang > 0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setModalState) => Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pencairan Tunai',
                              style: AppTypography.h2(),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Ajukan saldo tabungan ke kas posko',
                              style: AppTypography.bodyMedium(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const EcoIllustration(
                        asset: 'saving-money_wzaa',
                        size: 64,
                        fallbackIcon: Icons.savings_outlined,
                        fallbackColor: AppColors.accentGreen,
                        semanticsLabel: 'Ilustrasi penarikan tabungan',
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── Banner jadwal tutup ──────────────────────────────────
                  if (jadwalTutup) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_busy_rounded,
                            color: AppColors.error,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              !_jadwalAktif
                                  ? 'Jadwal pencairan sedang ditutup atau belum dimulai.'
                                  : 'Pencairan tidak tersedia saat jadwal tutup',
                              style: AppTypography.caption(
                                color: AppColors.textSecondary,
                              ).copyWith(height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Saldo card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: AppColors.heroGradient,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.wallet_outlined,
                                  color: _onGreen(),
                                  size: 16,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Saldo tersedia',
                                  style: AppTypography.caption(color: _onGreen()),
                                ),
                              ],
                            ),
                            if (kurang > 0)
                              Text(
                                'Kurang ${formatRupiah(kurang)}',
                                style: AppTypography.caption(color: Colors.white),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        _isLoadingDashboard
                            ? Container(
                                height: 32,
                                width: 120,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              )
                            : Text(
                                formatRupiah(_saldo),
                                style: AppTypography.h1(color: Colors.white),
                              ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: Text(
                                '$persen% dari minimum',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.caption(color: _onGreen()),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Min. ${formatRupiah(_minPencairan)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: AppTypography.caption(color: _onGreen()),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _progress,
                            backgroundColor: _onGreen(0.2),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              _progressFill,
                            ),
                            minHeight: 6,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // ── Batas maksimal per warga ─────────────────────────────
                  if (_maksimalPerWarga > 0) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mintWash.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_outlined,
                            color: AppColors.accentGreen,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Maks. pencairan: ${formatRupiah(_maksimalPerWarga)} per warga',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption(
                                color: AppColors.accentGreen,
                              ).copyWith(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (saldomKurang) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_rounded,
                            color: AppColors.warningDark,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Saldo belum cukup. Kumpulkan ${formatRupiah(kurang)} lagi untuk mengajukan pencairan.',
                              style: AppTypography.caption(
                                color: AppColors.textSecondary,
                              ).copyWith(height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),
                  Text('Nominal Pencairan', style: AppTypography.formLabel()),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0;
                          i < _nominalChips.length;
                          i++) ...[
                        Expanded(
                          child: _NominalChip(
                            label: _nominalChips[i] == _maksimalPerWarga &&
                                    !_presetStandar.contains(_maksimalPerWarga)
                                ? 'Maks.'
                                : formatRupiah(_nominalChips[i]),
                            selected:
                                _selectedPencairanNominal == _nominalChips[i],
                            enabled: !jadwalTutup && kurang == 0,
                            onTap: () {
                              setModalState(() {
                                _selectedPencairanNominal = _nominalChips[i];
                                _pencairanNominalCtrl.clear();
                              });
                            },
                          ),
                        ),
                        if (i < _nominalChips.length - 1)
                          const SizedBox(width: 8),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pencairanNominalCtrl,
                    keyboardType: TextInputType.number,
                    enabled: !jadwalTutup && kurang == 0,
                    decoration: InputDecoration(
                      labelText: 'Atau input nominal lain',
                      hintText: 'Contoh: 75000',
                      prefixIcon: const Icon(Icons.payments_outlined),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: (value) {
                      setModalState(() {
                        _selectedPencairanNominal = null;
                      });
                    },
                  ),
                  const SizedBox(height: 16),

                  // Metode
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.canvasWarm,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.mintWash,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.account_balance_rounded,
                            color: AppColors.accentGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Metode Pencairan',
                                style: AppTypography.caption(color: AppColors.textSecondary),
                              ),
                              Text(
                                'Ambil ke Posko Plamo Garden',
                                style: AppTypography.bodyMedium(
                                  color: AppColors.textPrimary,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── CTA Ajukan ───────────────────────────────────────────
                  Builder(
                    builder: (context) {
                      final nominal = _getPencairanNominal();
                      final bool canSubmit = !jadwalTutup &&
                          kurang == 0 &&
                          !_isSubmittingPencairan &&
                          nominal != null &&
                          nominal >= _minPencairan &&
                          nominal <= _saldo &&
                          (_maksimalPerWarga == 0 || nominal <= _maksimalPerWarga);

                      return Column(
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accentGreen,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(double.infinity, 56),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                              elevation: 0,
                            ),
                            icon: _isSubmittingPencairan
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    jadwalTutup
                                        ? Icons.event_busy_rounded
                                        : kurang > 0
                                        ? Icons.lock_outline_rounded
                                        : Icons.check_rounded,
                                    size: 20,
                                  ),
                            label: Text(
                              _isSubmittingPencairan
                                  ? 'Mengajukan...'
                                  : nominal != null
                                  ? 'Ajukan ${formatRupiah(nominal)}'
                                  : 'Ajukan Pencairan',
                            ),
                            onPressed: canSubmit
                                ? () async {
                                    setModalState(
                                      () => _isSubmittingPencairan = true,
                                    );
                                    final messenger = ScaffoldMessenger.of(context);
                                    final result = await _wargaService.ajukanPencairan(
                                      nominal: nominal.toDouble(),
                                    );
                                    setModalState(
                                      () => _isSubmittingPencairan = false,
                                    );
                                    if (!ctx2.mounted) return;
                                    Navigator.pop(ctx2);
                                    final success = result['success'] == true;
                                    showEcoSnackOn(
                                      messenger,
                                      result['message'] ??
                                          (success
                                              ? 'Pengajuan pencairan berhasil dikirim!'
                                              : 'Gagal mengajukan pencairan.'),
                                      kind: success
                                          ? EcoSnackKind.success
                                          : EcoSnackKind.error,
                                    );
                                    if (success) _loadDashboardData();
                                  }
                                : null,
                          ),
                          if (kurang > 0 || jadwalTutup || nominal == null) ...[
                            const SizedBox(height: 8),
                            Center(
                              child: Text(
                                !_jadwalAktif
                                    ? 'Pencairan tidak tersedia - jadwal sedang ditutup'
                                    : kurang > 0
                                    ? 'Tombol aktif setelah saldo mencapai ${formatRupiah(_minPencairan)}'
                                    : nominal == null
                                    ? 'Pilih nominal atau input jumlah pencairan'
                                    : 'Nominal harus antara ${formatRupiah(_minPencairan)} dan ${formatRupiah(_saldo)}',
                                style: AppTypography.caption(),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  int? _getPencairanNominal() {
    if (_selectedPencairanNominal != null) {
      return _selectedPencairanNominal;
    }
    final text = _pencairanNominalCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }
}

// =============================================================================
// Reusable chip nominal — kontrol ≥48dp, batas 3.3:1, status tidak hanya warna
// =============================================================================
class _NominalChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _NominalChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color fg = !enabled
        ? AppColors.textHint
        : selected
        ? AppColors.accentGreen // 6.4:1 di atas mintWash
        : AppColors.textSecondary; // 8.4:1 di atas putih
    final Color border = !enabled
        ? AppColors.borderLight
        : selected
        ? AppColors.accentGreen
        : AppColors.border; // 3.3:1 (WCAG 1.4.11)

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: Material(
        color: selected ? AppColors.mintWash : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _kTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Ikon centang: status terpilih tidak bergantung pada warna saja.
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium(color: fg).copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Data models
// =============================================================================

class _KontribusiItem {
  final IconData icon;
  final String title;
  final String value;
  final String unit;
  final Color accent;

  const _KontribusiItem({
    required this.icon,
    required this.title,
    required this.value,
    required this.unit,
    required this.accent,
  });
}

/// Header greeting yang menempel (pinned) saat scroll — tinggi tetap
/// agar tidak ada gap; kelebihan extent hanya mengenai padding bawah.
class _StickyGreetingDelegate extends SliverPersistentHeaderDelegate {
  _StickyGreetingDelegate({
    required this.builder,
    required this.color,
  });

  final Widget Function() builder;
  final Color color;

  static const double _extent = 132;

  @override
  double get minExtent => _extent;

  @override
  double get maxExtent => _extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: color,
      alignment: Alignment.topCenter,
      child: builder(),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyGreetingDelegate oldDelegate) => true;
}

class _AktivitasData {
  final String title;
  final String weight;
  final String date;
  final String nominal;
  final IconData icon;
  final Color color;

  const _AktivitasData({
    required this.title,
    required this.weight,
    required this.date,
    required this.nominal,
    required this.icon,
    required this.color,
  });
}

class _LeaderboardItem {
  final int rank;
  final String name;
  final String weight;
  final bool isMe;

  const _LeaderboardItem({
    required this.rank,
    required this.name,
    required this.weight,
    this.isMe = false,
  });
}
