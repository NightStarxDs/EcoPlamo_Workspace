import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

const Duration _kAnimBase = Duration(milliseconds: 240);
const Curve _kAnimCurve = Curves.easeOutCubic;

String _rupiah(num v) =>
    'Rp ${v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

String _kgText(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble() ? '${d.toInt()} Kg' : '${d.toStringAsFixed(1)} Kg';
}

BoxDecoration _layeredCardDecoration() => BoxDecoration(
      color: AppColors.cardBg,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.line),
    );

/// Layar Validasi Pengajuan Setoran Warga (US-04 · Warm & Alive Flagship).
class CatatSetoranScreen extends StatefulWidget {
  const CatatSetoranScreen({super.key});

  @override
  State<CatatSetoranScreen> createState() => _CatatSetoranScreenState();
}

class _CatatSetoranScreenState extends State<CatatSetoranScreen> {
  final AuthService _authService = AuthService();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _activeStatus = 'menunggu';
  String _hunianFilter = 'Semua';
  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _items = [];

  static const _tabs = [
    ('menunggu', 'Menunggu'),
    ('disetujui', 'Disetujui'),
    ('ditolak', 'Ditolak'),
  ];

  static const _hunianChips = ['Semua', 'Rumah Biasa', 'Kontrakan'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await _authService.getPengurusSetoranList(
        status: _activeStatus,
        q: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _items = list;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal memuat pengajuan setoran. Periksa koneksi Anda.';
      });
    }
  }

  List<Map<String, dynamic>> get _filteredItems {
    if (_hunianFilter == 'Semua') return _items;
    return _items
        .where((e) => (e['tipe_hunian']?.toString().toLowerCase() ?? '')
            .contains(_hunianFilter.toLowerCase()))
        .toList();
  }

  double get _totalBeratAntrean => _filteredItems.fold<double>(
        0,
        (sum, e) => sum + ((e['total_berat_kg'] as num?)?.toDouble() ?? 0),
      );

  double get _totalNilaiAntrean => _filteredItems.fold<double>(
        0,
        (sum, e) => sum + ((e['total_nilai_rp'] as num?)?.toDouble() ?? 0),
      );

  Future<void> _prosesValidasi(
    Map<String, dynamic> item, {
    required String aksi,
  }) async {
    final idSetoran = item['id_setoran'] as int;
    String? catatan;

    if (aksi == 'tolak') {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.canvasWarm,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Tolak Setoran Warga', style: AppTypography.h3()),
          content: TextField(
            controller: ctrl,
            maxLines: 3,
            maxLength: 255,
            decoration: InputDecoration(
              labelText: 'Alasan penolakan (opsional)',
              hintText: 'Misal: Berat fisik berbeda atau sampah masih tercampur.',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tolak'),
            ),
          ],
        ),
      );
      catatan = ctrl.text;
      ctrl.dispose();
      if (ok != true || !mounted) return;
    }

    HapticFeedback.mediumImpact();
    final res = await _authService.validasiSetoran(
      idSetoran: idSetoran,
      aksi: aksi,
      catatan: catatan,
    );
    if (!mounted) return;
    final success = res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Diproses.'),
        backgroundColor: success ? AppColors.accentGreen : AppColors.error,
      ),
    );
    if (success) _loadData();
  }

  IconData _kategoriIcon(String nama) {
    final lower = nama.toLowerCase();
    if (lower.contains('plastik') || lower.contains('cup') || lower.contains('botol')) {
      return Icons.local_drink_rounded;
    }
    if (lower.contains('kertas') || lower.contains('kardus') || lower.contains('hvs')) {
      return Icons.inventory_2_rounded;
    }
    if (lower.contains('logam') || lower.contains('kaleng') || lower.contains('besi')) {
      return Icons.build_circle_rounded;
    }
    if (lower.contains('minyak') || lower.contains('jelantah')) {
      return Icons.water_drop_rounded;
    }
    return Icons.recycling_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final list = _filteredItems;

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: AppBar(
        backgroundColor: AppColors.canvasWarm,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Validasi Setoran', style: AppTypography.h2()),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          // Segmented status track hangat
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Container(
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceCeramic,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  for (final t in _tabs)
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          if (_activeStatus == t.$1) return;
                          HapticFeedback.selectionClick();
                          setState(() => _activeStatus = t.$1);
                          _loadData();
                        },
                        child: AnimatedContainer(
                          duration: reduceMotion ? Duration.zero : _kAnimBase,
                          curve: _kAnimCurve,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _activeStatus == t.$1
                                ? AppColors.houseGreen
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            t.$2,
                            style: AppTypography.bodyMedium(
                              color: _activeStatus == t.$1
                                  ? Colors.white
                                  : AppColors.textSecondary,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Search bar + filter hunian
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce =
                    Timer(const Duration(milliseconds: 400), _loadData);
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
                hintText: 'Cari nama, alamat, pintu, atau kode QR...',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final h in _hunianChips) ...[
                    ChoiceChip(
                      label: Text(h),
                      selected: _hunianFilter == h,
                      selectedColor: AppColors.mintWash,
                      backgroundColor: Colors.white,
                      labelStyle: AppTypography.caption(
                        color: _hunianFilter == h
                            ? AppColors.accentGreen
                            : AppColors.textSecondary,
                      ).copyWith(fontWeight: FontWeight.w700),
                      side: BorderSide(
                        color: _hunianFilter == h
                            ? AppColors.accentGreen
                            : Colors.transparent,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(50),
                      ),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _hunianFilter = h);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? _buildErrorState()
                    : RepaintBoundary(
                        child: AnimatedSwitcher(
                          duration: reduceMotion ? Duration.zero : _kAnimBase,
                          switchInCurve: _kAnimCurve,
                          switchOutCurve: _kAnimCurve,
                          child: list.isEmpty
                              ? KeyedSubtree(
                                  key: ValueKey('empty-$_activeStatus-$_hunianFilter'),
                                  child: _buildEmptyState(),
                                )
                              : RefreshIndicator(
                                  key: ValueKey('list-$_activeStatus-$_hunianFilter'),
                                  color: AppColors.accentGreen,
                                  onRefresh: _loadData,
                                  child: ListView.builder(
                                    padding:
                                        const EdgeInsets.fromLTRB(16, 6, 16, 32),
                                    itemCount: list.length + 1,
                                    itemBuilder: (_, idx) {
                                      if (idx == 0) {
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 18),
                                          child: _buildHeroQueueCard(list.length),
                                        );
                                      }
                                      final item = list[idx - 1];
                                      return Padding(
                                        key: ValueKey(item['id_setoran']),
                                        padding: EdgeInsets.only(
                                          bottom: idx == list.length ? 0 : 14,
                                        ),
                                        child: _buildCard(item),
                                      );
                                    },
                                  ),
                                ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroQueueCard(int count) {
    final labelStatus = _activeStatus == 'menunggu'
        ? 'Antrean Pemeriksaan Posko'
        : (_activeStatus == 'disetujui'
            ? 'Total Setoran Disetujui'
            : 'Total Pengajuan Ditolak');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  labelStatus,
                  style: AppTypography.caption(
                    color: Colors.white.withValues(alpha: 0.84),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$count Pengajuan',
                  style: AppTypography.h1(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total berat: ${_kgText(_totalBeratAntrean)}',
                  style: AppTypography.bodyMedium(
                    color: AppColors.accentLight,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 40,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: Colors.white24,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Nilai Konversi',
                style: AppTypography.caption(
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _rupiah(_totalNilaiAntrean),
                style: AppTypography.h3(color: Colors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                borderRadius: AppRadius.leaf,
              ),
              child: const Icon(
                Icons.inbox_outlined,
                color: AppColors.accentGreen,
                size: 36,
              ),
            ),
            const SizedBox(height: 16),
            Text('Antrean Bersih', style: AppTypography.h3()),
            const SizedBox(height: 6),
            Text(
              'Tidak ada pengajuan setoran dengan status $_activeStatus saat ini.',
              style: AppTypography.bodyMedium(),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 44, color: AppColors.error),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Terjadi kesalahan.',
              style: AppTypography.bodyMedium(),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentGreen,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
                onPressed: _loadData,
                child: const Text('Coba Lagi'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> item) {
    final status = item['status']?.toString() ?? 'menunggu';
    final isPending = status == 'menunggu';
    final details = (item['items'] as List?) ?? [];
    final namaWarga = item['nama_warga']?.toString() ?? 'Warga';
    final initial =
        namaWarga.isNotEmpty ? namaWarga.trim()[0].toUpperCase() : 'W';
    final hunian = item['tipe_hunian']?.toString() ?? 'Rumah Biasa';
    final isKontrakan = hunian.toLowerCase().contains('kontrakan');
    final pintu = item['nomor_hunian']?.toString();
    final hunianTag =
        pintu != null && pintu.isNotEmpty ? '$hunian · Pintu $pintu' : hunian;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _layeredCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor:
                    isKontrakan ? AppColors.goldLightTint : AppColors.mintWash,
                child: Text(
                  initial,
                  style: AppTypography.h3(
                    color: isKontrakan
                        ? AppColors.textPrimary
                        : AppColors.accentGreen,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(namaWarga, style: AppTypography.h3()),
                        ),
                        Icon(
                          status == 'disetujui'
                              ? Icons.check_circle_rounded
                              : (status == 'ditolak'
                                  ? Icons.cancel_rounded
                                  : Icons.hourglass_top_rounded),
                          size: 20,
                          color: status == 'disetujui'
                              ? AppColors.accentGreen
                              : (status == 'ditolak'
                                  ? AppColors.error
                                  : AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$hunianTag · ${item['alamat']?.toString() ?? '-'}',
                      style: AppTypography.caption(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Text(
                item['tanggal']?.toString() ?? '-',
                style: AppTypography.caption(),
              ),
            ],
          ),
          const Divider(height: 24, color: AppColors.line),
          for (int i = 0; i < details.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  _kategoriIcon(
                      details[i]['nama_kategori']?.toString() ?? ''),
                  size: 18,
                  color: AppColors.accentGreen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${details[i]['nama_kategori']} · ${details[i]['berat_kg']} Kg',
                    style: AppTypography.bodyMedium(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Text(
                  _rupiah(details[i]['subtotal_rp'] ?? 0),
                  style: AppTypography.bodyMedium(
                    color: AppColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],

          if (item['catatan'] != null &&
              item['catatan'].toString().trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Catatan: ${item['catatan']}',
              style: AppTypography.caption(),
            ),
          ],

          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total ${_kgText((item['total_berat_kg'] as num?) ?? 0)}',
                      style: AppTypography.caption(),
                    ),
                    Text(
                      _rupiah(item['total_nilai_rp'] ?? 0),
                      style: AppTypography.h3(color: AppColors.accentGreen),
                    ),
                  ],
                ),
              ),
              if (isPending) ...[
                SizedBox(
                  height: 46,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    onPressed: () => _prosesValidasi(item, aksi: 'tolak'),
                    child: const Text('Tolak'),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(50),
                      ),
                    ),
                    onPressed: () => _prosesValidasi(item, aksi: 'setujui'),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Setujui'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
