import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_illustration.dart';

String _rupiah(num v) =>
    'Rp ${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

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

class LaporanPengurusScreen extends StatefulWidget {
  const LaporanPengurusScreen({super.key});

  @override
  State<LaporanPengurusScreen> createState() => _LaporanPengurusScreenState();
}

class _LaporanPengurusScreenState extends State<LaporanPengurusScreen> {
  final AuthService _authService = AuthService();

  late int _selectedBulan;
  late int _selectedTahun;
  bool _isLoading = true;
  bool _isSending = false;

  String _namaPeriode = '-';
  Map<String, dynamic> _ringkasan = {
    'total_transaksi': 0,
    'total_berat_kg': 0,
    'total_nilai_rp': 0,
    'total_pencairan_rp': 0,
  };
  Map<String, dynamic> _statusVerifikasiDlh = {
    'status': 'belum_dikirim',
    'label': 'Belum Dikirim ke DLH',
    'tanggal_verifikasi': null,
  };
  List<Map<String, dynamic>> _rincianKategori = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedBulan = now.month;
    _selectedTahun = now.year;
    _loadLaporan();
  }

  Future<void> _loadLaporan() async {
    setState(() => _isLoading = true);
    final data = await _authService.getPengurusLaporan(
      bulan: _selectedBulan,
      tahun: _selectedTahun,
    );
    if (!mounted) return;
    setState(() {
      if (data != null) {
        _namaPeriode = data['periode']?['nama_bulan']?.toString() ?? '-';
        if (data['ringkasan'] != null) {
          _ringkasan = Map<String, dynamic>.from(data['ringkasan']);
        }
        if (data['status_verifikasi_dlh'] != null) {
          _statusVerifikasiDlh =
              Map<String, dynamic>.from(data['status_verifikasi_dlh']);
        }
        if (data['rincian_kategori'] is List) {
          _rincianKategori = (data['rincian_kategori'] as List)
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        } else {
          _rincianKategori = [];
        }
      }
      _isLoading = false;
    });
  }

  Future<void> _exportFile(String type) async {
    HapticFeedback.lightImpact();
    final url = await _authService.getPengurusExportUrl(
      type,
      bulan: _selectedBulan,
      tahun: _selectedTahun,
    );
    if (!mounted) return;
    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sesi login tidak ditemukan. Silakan login ulang.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }
    final launched = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak dapat membuka tautan ekspor.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _kirimKeDlh() async {
    HapticFeedback.lightImpact();
    setState(() => _isSending = true);
    final res = await _authService.kirimLaporanPengurus(
      bulan: _selectedBulan,
      tahun: _selectedTahun,
    );
    if (!mounted) return;
    setState(() => _isSending = false);
    final ok = res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Laporan diproses.'),
        backgroundColor: ok ? AppColors.accentGreen : AppColors.error,
      ),
    );
    if (ok) await _loadLaporan();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: BoxDecoration(gradient: AppColors.heroGradient),
        ),
        foregroundColor: Colors.white,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text(
          'Laporan & Ekspor',
          style: AppTypography.h2(color: Colors.white),
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadLaporan,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.accentGreen,
        onRefresh: _loadLaporan,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            _buildPeriodFilter(),
            const SizedBox(height: 16),
            _buildHeroSummaryCard(),
            const SizedBox(height: 16),
            _buildKpiStrip(),
            const SizedBox(height: 20),
            _buildKirimLaporanSection(),
            const SizedBox(height: 20),
            _buildExportButtons(),
            const SizedBox(height: 24),
            _buildChartSection(),
            const SizedBox(height: 24),
            _buildTableSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildPeriodFilter() {
    final currentYear = DateTime.now().year;
    final years = List.generate(4, (i) => currentYear - i);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _flatCardDecoration(),
      child: Row(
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
              onChanged: (v) {
                if (v == null) return;
                setState(() => _selectedBulan = v);
                _loadLaporan();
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
              onChanged: (v) {
                if (v == null) return;
                setState(() => _selectedTahun = v);
                _loadLaporan();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroSummaryCard() {
    final totalKg = (_ringkasan['total_berat_kg'] as num?) ?? 0;
    final totalNilai = (_ringkasan['total_nilai_rp'] as num?) ?? 0;
    final isVerified = _statusVerifikasiDlh['status'] == 'diverifikasi';
    final statusLabel =
        _statusVerifikasiDlh['label']?.toString() ?? 'Menunggu Verifikasi DLH';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rekap · $_namaPeriode',
                style: AppTypography.bodyMedium(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isVerified
                      ? AppColors.mintWash
                      : Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isVerified ? 'Terverifikasi DLH' : statusLabel,
                  style: AppTypography.caption(
                    color: isVerified ? AppColors.accentGreen : Colors.white,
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
            'Total Nilai Konversi (1:1 DLH): ${_rupiah(totalNilai)}',
            style: AppTypography.bodyLarge(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiStrip() {
    final totalCair = (_ringkasan['total_pencairan_rp'] as num?) ?? 0;
    final totalTrx = (_ringkasan['total_transaksi'] as num?) ?? 0;

    return Container(
      decoration: _flatCardDecoration(),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total Klaim Cair', style: AppTypography.caption()),
                  const SizedBox(height: 4),
                  Text(_rupiah(totalCair), style: AppTypography.h3()),
                  const SizedBox(height: 2),
                  Text('Disetujui bulan ini', style: AppTypography.caption()),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 84, color: AppColors.line),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Transaksi Setoran', style: AppTypography.caption()),
                  const SizedBox(height: 4),
                  Text('$totalTrx Setoran', style: AppTypography.h3()),
                  const SizedBox(height: 2),
                  Text('Tercatat di posko', style: AppTypography.caption()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKirimLaporanSection() {
    final status = _statusVerifikasiDlh['status']?.toString() ?? 'belum_dikirim';
    final isVerified = status == 'diverifikasi';
    final isSent = status == 'menunggu';

    if (isVerified || isSent) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accentGreen,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
        ),
        onPressed: _isSending ? null : _kirimKeDlh,
        icon: const Icon(Icons.send_rounded, size: 22),
        label: Text(
          _isSending ? 'Mengirim...' : 'Kirim Laporan ke DLH',
        ),
      ),
    );
  }

  Widget _buildExportButtons() {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 56,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              onPressed: () => _exportFile('pdf'),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 22),
              label: const Text('Ekspor PDF'),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: SizedBox(
            height: 56,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accentGreen,
                side: const BorderSide(color: AppColors.accentGreen, width: 2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              onPressed: () => _exportFile('excel'),
              icon: const Icon(Icons.table_view_rounded, size: 22),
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
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.mintWash,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.accentGreen, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: AppTypography.h3())),
      ],
    );
  }

  Widget _buildChartSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Grafik Berat per Kategori',
          icon: Icons.bar_chart_rounded,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: _flatCardDecoration(),
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _rincianKategori.isEmpty
                  ? Column(
                      children: [
                        const EcoIllustration(
                          asset: 'no-data_ig65',
                          size: 90,
                          fallbackIcon: Icons.bar_chart_rounded,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Belum ada transaksi setoran pada periode $_namaPeriode.',
                          style: AppTypography.bodyMedium(),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        for (int i = 0; i < _rincianKategori.length; i++) ...[
                          _chartBarRow(_rincianKategori[i]),
                          if (i != _rincianKategori.length - 1)
                            const SizedBox(height: 14),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _chartBarRow(Map<String, dynamic> row) {
    final nama = row['nama_kategori']?.toString() ?? '-';
    final berat = (row['total_berat_kg'] as num?) ?? 0;
    final persen = ((row['persentase'] as num?)?.toInt() ?? 0).clamp(0, 100);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              nama,
              style: AppTypography.bodyMedium(color: AppColors.textPrimary)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              '${_kg(berat)} ($persen%)',
              style: AppTypography.caption(color: AppColors.accentGreen)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: persen / 100,
            minHeight: 8,
            backgroundColor: AppColors.mintWash,
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accentGreen),
          ),
        ),
      ],
    );
  }

  Widget _buildTableSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          'Tabel Rekapitulasi Kategori',
          icon: Icons.table_rows_rounded,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: _flatCardDecoration(),
          child: _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _rincianKategori.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        children: [
                          const EcoIllustration(
                            asset: 'no-data_ig65',
                            size: 90,
                            fallbackIcon: Icons.table_rows_rounded,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada data kategori pada periode ini.',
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
                          _tableRow(_rincianKategori[i]),
                        ],
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _tableRow(Map<String, dynamic> row) {
    final nama = row['nama_kategori']?.toString() ?? '-';
    final trx = row['jumlah_transaksi'] ?? 0;
    final itemCount = row['jumlah_item'] ?? 1;
    final berat = (row['total_berat_kg'] as num?) ?? 0;
    final nilai = (row['total_nilai_rp'] as num?) ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mintWash,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(_kategoriIcon(nama), color: AppColors.accentGreen, size: 24),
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
                  '$trx setoran · $itemCount jenis item',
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
                _rupiah(nilai),
                style: AppTypography.caption(color: AppColors.link)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
