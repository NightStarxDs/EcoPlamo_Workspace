import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/dlh_service.dart';
import '../../services/notifikasi_service.dart';
import '../../services/realtime_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_notif_bell.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../../widgets/eco_skeleton.dart';
import '../../widgets/eco_snackbar.dart';


String _kg(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble()
      ? '${d.toInt()} Kg'
      : '${d.toStringAsFixed(1)} Kg';
}

const List<String> _namaBulan = [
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

BoxDecoration _flatCardDecoration() => BoxDecoration(
      color: AppColors.cardBg,
      borderRadius: BorderRadius.circular(AppRadius.card),
      border: Border.all(color: AppColors.line),
    );

class DlhDashboard extends StatefulWidget {
  const DlhDashboard({super.key});

  @override
  State<DlhDashboard> createState() => _DlhDashboardState();
}

class _DlhDashboardState extends State<DlhDashboard>
    with TickerProviderStateMixin {
  final AuthService _authService = AuthService();
  final DlhService _dlhService = DlhService();
  Map<String, dynamic>? _currentUser;
  bool _isLoading = true;
  bool _isSubmitting = false;
  int _currentNavIndex = 0;

  late int _selectedBulan;
  late int _selectedTahun;
  bool _semuaPeriode = false;

  late final AnimationController _entranceController;
  late final Animation<double> _bodyFade;
  late final Animation<Offset> _bodySlide;
  bool _animStarted = false;

  Map<String, dynamic> _overview = {
    'total_rt_rw': 0,
    'total_warga': 0,
    'total_sampah_kg': 0,
    'total_nilai_rp': 0,
    'total_dicairkan_rp': 0,
    'co2_reduced_kg': 0,
  };
  Map<String, dynamic> _verifikasiPeriode = {'status': 'menunggu'};
  List<Map<String, dynamic>> _rincianKategori = [];
  List<Map<String, dynamic>> _riwayatVerifikasi = [];
  String _periodeLabel = '-';

  String get _displayName => _isLoading
      ? 'Memuat...'
      : (_currentUser?['nama_lengkap'] ?? 'Pegawai DLH');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedBulan = now.month;
    _selectedTahun = now.year;
    _initAnimations();
    _loadData();
    RealtimeService.instance.ensureConnected();
  }

  void _initAnimations() {
    _entranceController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _bodyFade = CurvedAnimation(
      parent: _entranceController,
      curve: Curves.easeOut,
    );
    _bodySlide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Cubic(0.16, 1, 0.3, 1),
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

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    NotifikasiService().refreshUnreadCount();
    final results = await Future.wait([
      _authService.getCurrentUser(),
      _dlhService.getDlhDashboard(
        bulan: _selectedBulan,
        tahun: _selectedTahun,
        semuaPeriode: _semuaPeriode,
      ),
      _dlhService.getDlhVerifikasiList(),
    ]);

    if (!mounted) return;
    final user = results[0] as Map<String, dynamic>?;
    final dash = results[1] as Map<String, dynamic>?;
    final riwayat = results[2] as List<Map<String, dynamic>>;

    setState(() {
      _currentUser = user;
      if (dash != null) {
        _periodeLabel = dash['periode']?['label']?.toString() ?? '-';
        if (dash['overview'] != null) {
          _overview = Map<String, dynamic>.from(dash['overview']);
        }
        if (dash['verifikasi_periode'] != null) {
          _verifikasiPeriode =
              Map<String, dynamic>.from(dash['verifikasi_periode']);
        }
        if (dash['rincian_kategori'] is List) {
          _rincianKategori = (dash['rincian_kategori'] as List)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
      _riwayatVerifikasi = riwayat;
      _isLoading = false;
    });
  }

  Future<void> _handleVerifikasi({int? bulan, int? tahun}) async {
    final targetBulan = bulan ?? _selectedBulan;
    final targetTahun = tahun ?? _selectedTahun;
    final catatanCtrl = TextEditingController();
    final label = '${_namaBulan[targetBulan - 1]} $targetTahun';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Verifikasi Laporan $label', style: AppTypography.h3()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tandai bahwa sampah fisik telah diterima DLH dan dana tunai telah diserahkan kepada pengurus.',
              style: AppTypography.bodyMedium(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: catatanCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Catatan pemeriksaan (opsional)',
                hintText: 'Contoh: Timbangan sesuai rekapitulasi sistem.',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                ),
              ),
            ),
          ],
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
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(140, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.input),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sahkan Laporan'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _isSubmitting = true);
    final res = await _dlhService.simpanDlhVerifikasi(
      bulan: targetBulan,
      tahun: targetTahun,
      status: 'diverifikasi',
      catatan: catatanCtrl.text,
    );
    catatanCtrl.dispose();
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    showEcoSnack(
      context,
      res['message']?.toString() ?? 'Verifikasi diproses.',
      kind: res['success'] == true ? EcoSnackKind.success : EcoSnackKind.error,
    );
    if (res['success'] == true) {
      await _loadData();
    }
  }

  Future<void> _exportFile(String type, {int? bulan, int? tahun}) async {
    final url = await _dlhService.getDlhExportUrl(
      type,
      bulan: bulan ?? _selectedBulan,
      tahun: tahun ?? _selectedTahun,
      semuaPeriode: bulan == null && _semuaPeriode,
    );
    if (!mounted) return;
    if (url == null) {
      showEcoSnack(
        context,
        'Sesi login tidak ditemukan. Silakan login ulang.',
        kind: EcoSnackKind.error,
      );
      return;
    }
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      showEcoSnack(
        context,
        'Tidak dapat membuka tautan ekspor.',
        kind: EcoSnackKind.error,
      );
    }
  }

  Future<void> _handleLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Keluar Akun', style: AppTypography.h3()),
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
              foregroundColor: Colors.white,
              minimumSize: const Size(96, 48),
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
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void onNavTap(int index) {
      HapticFeedback.selectionClick();
      setState(() => _currentNavIndex = index);
      if (index == 4) {
        Navigator.pushNamed(context, '/profile');
      } else if (index == 3) {
        Navigator.pushNamed(context, '/info');
      } else if (index == 1) {
        Navigator.pushNamed(context, '/katalog');
      }
    }

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: _buildAppBar(),
      body: EcoResponsiveBody(
        currentIndex: _currentNavIndex,
        onTap: onNavTap,
        onScanTap: () => EcoScanModal.show(context),
        centerLabel: 'QR',
        centerIcon: Icons.qr_code_rounded,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _loadData,
          child: FadeTransition(
            opacity: _bodyFade,
            child: SlideTransition(
              position: _bodySlide,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                children: [
                  EcoReveal(child: _buildHeaderGreeting()),
                  const SizedBox(height: 16),
                  EcoReveal(delayMs: 60, child: _buildPeriodFilter()),
                  const SizedBox(height: 16),
                  EcoReveal(delayMs: 120, child: _buildHeroAgregatCard()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 180, child: _buildKpiGrid()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 240, child: _buildExportActions()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 300, child: _buildKategoriSection()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 360, child: _buildRiwayatVerifikasiSection()),
                  const SizedBox(height: 24),
                  EcoReveal(delayMs: 420, child: _buildWebPortalBanner()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    final nip = _currentUser?['role_data']?['nip_pegawai'] ?? '-';
    return AppBar(
      backgroundColor: Colors.transparent,
      flexibleSpace: Container(
        decoration: BoxDecoration(gradient: AppColors.heroGradient),
      ),
      foregroundColor: Colors.white,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leadingWidth: 64,
      leading: Padding(
        padding: const EdgeInsets.only(left: 20, top: 8, bottom: 8),
        child: Image.asset(
          'assets/images/Logo-Without-BG.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) =>
              const Icon(Icons.eco_rounded, color: Colors.white, size: 28),
        ),
      ),
      titleSpacing: 6,
      title: Text('Eco Plamo', style: AppTypography.h2(color: Colors.white)),
      actions: [
        IconButton(
          tooltip: 'Muat ulang',
          onPressed: _loadData,
          icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 24),
        ),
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
                    Text('Petugas DLH · NIP $nip', style: AppTypography.caption()),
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

  Widget _buildHeaderGreeting() {
    final nip = _currentUser?['role_data']?['nip_pegawai'] ?? '-';
    return Column(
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
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            'Petugas DLH · NIP: $nip',
            style: AppTypography.caption(color: AppColors.primary)
                .copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodFilter() {
    final currentYear = DateTime.now().year;
    final years = List.generate(4, (i) => currentYear - i);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _flatCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedBulan,
                  decoration: InputDecoration(
                    labelText: 'Bulan',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                    ),
                  ),
                  items: List.generate(12, (i) {
                    return DropdownMenuItem(
                      value: i + 1,
                      child: Text(_namaBulan[i]),
                    );
                  }),
                  onChanged: _semuaPeriode
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _selectedBulan = v);
                          _loadData();
                        },
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedTahun,
                  decoration: InputDecoration(
                    labelText: 'Tahun',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.input),
                    ),
                  ),
                  items: years
                      .map((y) => DropdownMenuItem(value: y, child: Text('$y')))
                      .toList(),
                  onChanged: _semuaPeriode
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _selectedTahun = v);
                          _loadData();
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () {
              setState(() => _semuaPeriode = !_semuaPeriode);
              _loadData();
            },
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Checkbox(
                    value: _semuaPeriode,
                    activeColor: AppColors.primary,
                    onChanged: (v) {
                      setState(() => _semuaPeriode = v ?? false);
                      _loadData();
                    },
                  ),
                  Text(
                    'Tampilkan agregat semua periode',
                    style: AppTypography.bodyMedium(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroAgregatCard() {
    final totalKg = (_overview['total_sampah_kg'] as num?) ?? 0;
    final totalRp = (_overview['total_nilai_rp'] as num?) ?? 0;
    final verified = _verifikasiPeriode['status'] == 'diverifikasi';
    final waktu = _verifikasiPeriode['tanggal_verifikasi']?.toString();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.heroFrom, AppColors.heroTo],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Agregat · $_periodeLabel',
                style: AppTypography.bodyMedium(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: verified
                      ? AppColors.accentLight
                      : Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  verified ? 'Terverifikasi' : 'Menunggu Verifikasi',
                  style: AppTypography.caption(
                    color: verified ? AppColors.textPrimary : Colors.white,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            _kg(totalKg),
            style: AppTypography.displayBold(color: Colors.white),
          ),
          const SizedBox(height: 4),
          Text(
            'Nilai Konversi / Dana Tunai: ${formatRupiah(totalRp)}',
            style: AppTypography.bodyLarge(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          if (verified && waktu != null) ...[
            const SizedBox(height: 6),
            Text(
              'Diverifikasi pada: $waktu',
              style: AppTypography.caption(
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.25),
                disabledForegroundColor: Colors.white.withValues(alpha: 0.85),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
              ),
              onPressed: (_semuaPeriode || verified || _isSubmitting)
                  ? null
                  : () => _handleVerifikasi(),
              icon: Icon(
                verified ? Icons.verified_rounded : Icons.task_alt_rounded,
                size: 20,
              ),
              label: Text(
                _semuaPeriode
                    ? 'Pilih Bulan untuk Verifikasi'
                    : (verified
                        ? 'Laporan Sudah Terverifikasi'
                        : (_isSubmitting
                            ? 'Menyimpan...'
                            : 'Verifikasi Laporan')),
                style: AppTypography.button(
                  color: (_semuaPeriode || verified)
                      ? Colors.white
                      : AppColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid() {
    final dicairkan = (_overview['total_dicairkan_rp'] as num?) ?? 0;
    final warga = (_overview['total_warga'] as num?) ?? 0;
    final co2 = (_overview['co2_reduced_kg'] as num?) ?? 0;
    final posko = (_overview['total_rt_rw'] as num?) ?? 0;

    return Container(
      decoration: _flatCardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              _kpiCell(
                'Dana Dicairkan Warga',
                formatRupiah(dicairkan),
                'Disetujui periode ini',
              ),
              Container(width: 1, height: 84, color: AppColors.line),
              _kpiCell(
                'Nasabah Aktif',
                '$warga Warga',
                '$posko Posko RT/RW',
              ),
            ],
          ),
          const Divider(height: 1, color: AppColors.line),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Estimasi Reduksi CO₂', style: AppTypography.bodyMedium()),
                Text(_kg(co2), style: AppTypography.h3()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiCell(String label, String value, String sub) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.caption()),
            const SizedBox(height: 4),
            Text(value, style: AppTypography.h3()),
            const SizedBox(height: 2),
            Text(sub, style: AppTypography.caption()),
          ],
        ),
      ),
    );
  }

  Widget _buildExportActions() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                ),
              ),
              onPressed: () => _exportFile('berita-acara'),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
              label: const Text('Ekspor PDF'),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.input),
                ),
              ),
              onPressed: () => _exportFile('excel'),
              icon: const Icon(Icons.table_view_outlined, size: 20),
              label: const Text('Ekspor Excel'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, {required IconData icon}) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: AppColors.primaryLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: AppColors.primary, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(title, style: AppTypography.h3())),
      ],
    );
  }

  IconData _kategoriIcon(String nama) {
    final lower = nama.toLowerCase();
    if (lower.contains('plastik')) return Icons.local_drink_rounded;
    if (lower.contains('kertas') || lower.contains('kardus')) {
      return Icons.inventory_2_rounded;
    }
    if (lower.contains('logam') || lower.contains('kaleng')) {
      return Icons.build_circle_rounded;
    }
    if (lower.contains('minyak') || lower.contains('jelantah')) {
      return Icons.water_drop_rounded;
    }
    return Icons.recycling_rounded;
  }

  Widget _buildKategoriSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Rincian per Kategori', icon: Icons.category_rounded),
        const SizedBox(height: 6),
        Text(
          'Cocokkan berat fisik sampah yang disetor pengurus dengan data di bawah ini.',
          style: AppTypography.bodyMedium(),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: _flatCardDecoration(),
          child: _isLoading
              ? ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 5,
                  separatorBuilder: (_, _) =>
                      const Divider(height: 1, color: AppColors.line),
                  itemBuilder: (context, index) => const _SkeletonKategoriRow(),
                )
              : _rincianKategori.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          const EcoIllustration(
                            asset: 'no-data_ig65',
                            size: 90,
                            fallbackIcon: Icons.bar_chart_rounded,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada transaksi setoran pada periode ini.',
                            style: AppTypography.bodyMedium(),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (int i = 0; i < _rincianKategori.length; i++) ...[
                          if (i > 0)
                            const Divider(height: 1, color: AppColors.line),
                          _kategoriRow(_rincianKategori[i]),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _kategoriRow(Map<String, dynamic> row) {
    final nama = row['nama_kategori']?.toString() ?? '-';
    final trx = row['jumlah_transaksi'] ?? 0;
    final jmlItem = row['jumlah_item'] ?? 1;
    final berat = (row['total_berat_kg'] as num?) ?? 0;
    final nilai = (row['total_nilai_rp'] as num?) ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_kategoriIcon(nama), color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  style: AppTypography.bodyLarge()
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '$trx setoran · $jmlItem jenis item',
                  style: AppTypography.caption(),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _kg(berat),
                style: AppTypography.bodyLarge()
                    .copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                formatRupiah(nilai),
                style: AppTypography.caption(color: AppColors.link)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRiwayatVerifikasiSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Riwayat Verifikasi Laporan',
          icon: Icons.verified_rounded,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: _flatCardDecoration(),
          child: _riwayatVerifikasi.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    children: [
                      const EcoIllustration(
                        asset: 'no-data_ig65',
                        size: 90,
                        fallbackIcon: Icons.verified_rounded,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Belum ada catatan verifikasi laporan.',
                        style: AppTypography.bodyMedium(),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (int i = 0; i < _riwayatVerifikasi.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: AppColors.line),
                      _riwayatRow(_riwayatVerifikasi[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _riwayatRow(Map<String, dynamic> item) {
    final isVerified = item['status'] == 'diverifikasi';
    final periode = item['periode']?.toString() ?? '-';
    final vol = (item['total_volume_kg'] as num?) ?? 0;
    final rp = (item['total_insentif_rp'] as num?) ?? 0;
    final waktu = item['tanggal_verifikasi']?.toString();

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  periode,
                  style: AppTypography.bodyLarge()
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isVerified
                      ? AppColors.primaryLight
                      : const Color(0xFFFFF4DD),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isVerified ? 'Terverifikasi' : 'Menunggu',
                  style: AppTypography.caption(
                    color: isVerified
                        ? AppColors.link
                        : const Color(0xFF724A00),
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${_kg(vol)} · ${formatRupiah(rp)}${waktu != null ? ' · $waktu' : ''}',
            style: AppTypography.caption(),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!isVerified) ...[
                SizedBox(
                  height: 40,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(100, 40),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () => _handleVerifikasi(
                      bulan: item['bulan'] as int?,
                      tahun: item['tahun'] as int?,
                    ),
                    child: const Text('Verifikasi'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              TextButton(
                onPressed: () => _exportFile(
                  'berita-acara',
                  bulan: item['bulan'] as int?,
                  tahun: item['tahun'] as int?,
                ),
                child: const Text('PDF'),
              ),
              TextButton(
                onPressed: () => _exportFile(
                  'excel',
                  bulan: item['bulan'] as int?,
                  tahun: item['tahun'] as int?,
                ),
                child: const Text('Excel'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWebPortalBanner() {
    return InkWell(
      onTap: () async {
        final uri = Uri.parse(ApiClient.getDlhWebUrl());
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          children: [
            const Icon(Icons.open_in_browser_rounded, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Buka Portal Web DLH',
                    style: AppTypography.bodyLarge()
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Tampilan layar penuh desktop untuk cetak & audit',
                    style: AppTypography.caption(),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// Skeleton baris rincian kategori — meniru [_DlhDashboardState._kategoriRow]:
/// kotak ikon 40 + dua baris teks kiri + dua baris teks kanan.
class _SkeletonKategoriRow extends StatelessWidget {
  const _SkeletonKategoriRow();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          EcoSkeleton(
            width: 40,
            height: 40,
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EcoSkeleton(height: 14, width: 140),
                SizedBox(height: 6),
                EcoSkeleton(height: 12, width: 110),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              EcoSkeleton(height: 14, width: 60),
              SizedBox(height: 6),
              EcoSkeleton(height: 12, width: 80),
            ],
          ),
        ],
      ),
    );
  }
}
