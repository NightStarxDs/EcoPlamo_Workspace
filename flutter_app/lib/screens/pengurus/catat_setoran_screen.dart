import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_client.dart';
import '../../services/pengurus_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_action_pair.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_load_more.dart';
import '../../widgets/eco_snackbar.dart';
import '../../utils/kategori_icon.dart';
import 'catat_setoran_langsung_screen.dart';

const Duration _kAnimBase = Duration(milliseconds: 240);
const Curve _kAnimCurve = Curves.easeOutCubic;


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
  final PengurusService _pengurusService = PengurusService();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _activeStatus = 'menunggu';
  String _hunianFilter = 'Semua';
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  int _total = 0;
  double _totalBerat = 0;
  double _totalNilai = 0;
  String? _errorMessage;
  List<Map<String, dynamic>> _items = [];

  static const int _perPage = 20;

  static const _tabs = [
    ('menunggu', 'Menunggu'),
    ('disetujui', 'Disetujui'),
    ('ditolak', 'Ditolak'),
  ];

  static const _hunianChips = ['Semua', 'Rumah', 'Ruko', 'Kos', 'Kontrakan'];

  /// Label tampilan untuk nilai `tipe_hunian` mentah dari backend.
  static String _hunianLabel(String raw) => switch (raw.toLowerCase()) {
        'rumah' || 'rumah_biasa' => 'Rumah',
        'ruko' => 'Ruko',
        'kos' || 'rumah_kos' || 'kos_kontrakan' => 'Kos',
        'kontrakan' => 'Kontrakan',
        _ => raw.isEmpty ? '-' : raw,
      };

  /// Parameter `hunian` untuk backend — chip label → nilai tipe_hunian.
  String? get _hunianParam => switch (_hunianFilter) {
        'Rumah' => 'rumah',
        'Ruko' => 'ruko',
        'Kos' => 'kos',
        'Kontrakan' => 'kontrakan',
        _ => null,
      };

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

  Future<void> _loadData({bool append = false}) async {
    if (append) {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    } else {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _page = 1;
      });
    }
    try {
      final res = await _pengurusService.getPengurusSetoranList(
        status: _activeStatus,
        q: _searchCtrl.text,
        hunian: _hunianParam,
        page: append ? _page + 1 : 1,
        perPage: _perPage,
      );
      if (!mounted) return;
      final items = (res['items'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      setState(() {
        _items = append ? [..._items, ...items] : items;
        _page = append ? _page + 1 : 1;
        _hasMore = res['hasMore'] == true;
        _total = (res['total'] as num?)?.toInt() ?? _items.length;
        _totalBerat = (res['totalBerat'] as num?)?.toDouble() ?? 0;
        _totalNilai = (res['totalNilai'] as num?)?.toDouble() ?? 0;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      final baseUrl = await ApiClient().getBaseUrl();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _errorMessage =
            'Gagal memuat pengajuan setoran ($e).\nServer: $baseUrl';
      });
    }
  }

  /// Filter hunian di client sebagai cadangan — backend baru sudah memfilter
  /// via param `hunian`, backend lama tetap berfungsi pada item ter-load.
  List<Map<String, dynamic>> get _filteredItems {
    if (_hunianFilter == 'Semua') return _items;
    return _items
        .where((e) =>
            _hunianLabel(e['tipe_hunian']?.toString() ?? '') == _hunianFilter)
        .toList();
  }

  Future<void> _prosesValidasi(
    Map<String, dynamic> item, {
    required String aksi,
  }) async {
    final idSetoran = int.tryParse(item['id_setoran']?.toString() ?? '') ?? 0;
    if (idSetoran <= 0) {
      showEcoSnack(
        context,
        'ID setoran tidak valid.',
        kind: EcoSnackKind.error,
      );
      return;
    }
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
    final res = await _pengurusService.validasiSetoran(
      idSetoran: idSetoran,
      aksi: aksi,
      catatan: catatan,
    );
    if (!mounted) return;
    final success = res['success'] == true;
    showEcoSnack(
      context,
      res['message']?.toString() ?? 'Diproses.',
      kind: success ? EcoSnackKind.success : EcoSnackKind.error,
    );
    if (success) _loadData();
  }

  IconData _kategoriIcon(String nama) => kategoriIconFor(nama);

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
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
            tooltip: 'Catat setoran langsung',
            onPressed: () {
              HapticFeedback.selectionClick();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const CatatSetoranLangsungScreen(),
                ),
              );
            },
            icon: const Icon(Icons.add_card_rounded),
          ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: () => _loadData(),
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
                        _loadData();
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
                                  onRefresh: () => _loadData(),
                                  child: ListView.builder(
                                    padding:
                                        const EdgeInsets.fromLTRB(16, 6, 16, 32),
                                    itemCount: list.length +
                                        1 +
                                        (_hasMore ? 1 : 0),
                                    itemBuilder: (_, idx) {
                                      if (idx == 0) {
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 18),
                                          child: _buildHeroQueueCard(),
                                        );
                                      }
                                      if (idx > list.length) {
                                        return EcoLoadMoreButton(
                                          isLoading: _isLoadingMore,
                                          onPressed: () => _loadData(append: true),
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

  Widget _buildHeroQueueCard() {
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
                  '$_total Pengajuan',
                  style: AppTypography.h1(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total berat: ${_kgText(_totalBerat)}',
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
                formatRupiah(_totalNilai),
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
            EcoIllustration(asset: 'for-review_coua', size: 110),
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
    final hunian = _hunianLabel(item['tipe_hunian']?.toString() ?? '');
    final isKontrakan = const ['kos', 'kontrakan', 'rumah_kos', 'kos_kontrakan']
        .contains((item['tipe_hunian']?.toString() ?? '').toLowerCase());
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
                  color: kategoriColorFor(
                    name: details[i]['nama_kategori']?.toString(),
                  ),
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
                  formatRupiah(details[i]['subtotal_rp'] ?? 0),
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Total ${_kgText((item['total_berat_kg'] as num?) ?? 0)}',
                style: AppTypography.caption(),
              ),
              Text(
                formatRupiah(item['total_nilai_rp'] ?? 0),
                style: AppTypography.h3(color: AppColors.accentGreen),
              ),
            ],
          ),
          if (isPending) ...[
            const SizedBox(height: 12),
            EcoActionPair(
              onReject: () => _prosesValidasi(item, aksi: 'tolak'),
              onApprove: () => _prosesValidasi(item, aksi: 'setujui'),
            ),
          ],
        ],
      ),
    );
  }
}
