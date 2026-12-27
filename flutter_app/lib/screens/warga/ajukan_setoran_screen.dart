import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../services/masterdata_service.dart';
import '../../services/warga_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_load_more.dart';
import '../../widgets/eco_snackbar.dart';
import '../../utils/kategori_icon.dart';

const Duration _kAnimFast = Duration(milliseconds: 110);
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

/// Widget efek tekan taktil ala Starbucks (scale 0.96 saat ditekan, hormati reduce motion).
class _TactileScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _TactileScale({required this.child, this.onTap});

  @override
  State<_TactileScale> createState() => _TactileScaleState();
}

class _TactileScaleState extends State<_TactileScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null ? null : (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: (_pressed && !reduceMotion) ? 0.96 : 1.0,
        duration: _kAnimFast,
        curve: _kAnimCurve,
        child: widget.child,
      ),
    );
  }
}

class AjukanSetoranScreen extends StatefulWidget {
  const AjukanSetoranScreen({super.key});

  @override
  State<AjukanSetoranScreen> createState() => _AjukanSetoranScreenState();
}

class _AjukanSetoranScreenState extends State<AjukanSetoranScreen> {
  final MasterdataService _masterdataService = MasterdataService();
  final WargaService _wargaService = WargaService();

  int _activeTab = 0; // 0 = Ajukan Baru, 1 = Status Pengajuan
  String _selectedJenis = 'Semua';
  String _riwayatStatusFilter = 'Semua';
  List<Map<String, dynamic>> _katalog = [];
  List<Map<String, dynamic>> _riwayat = [];

  // ── Paginasi riwayat ──
  int _riwayatPage = 0;
  bool _riwayatHasMore = false;
  bool _riwayatLoadingMore = false;
  int _riwayatTotal = 0;
  double _riwayatTotalBerat = 0;
  double _riwayatTotalNilai = 0;
  Map<String, dynamic> _riwayatCounts = {
    'menunggu': 0,
    'disetujui': 0,
    'ditolak': 0,
  };
  static const int _riwayatPerPage = 20;
  final List<_DraftItem> _draftItems = [];
  final TextEditingController _catatanCtrl = TextEditingController();
  final ValueNotifier<int> _calcVersion = ValueNotifier<int>(0);

  bool _isLoading = true;
  String? _errorMessage;
  bool _isSubmitting = false;
  double _prevEstimasiRp = 0;

  static const List<double> _quickWeights = [0.5, 1.0, 2.0, 5.0];
  static const List<String> _jenisFilters = [
    'Semua',
    'Plastik',
    'Kertas',
    'Logam',
    'Minyak',
    'B3 / Berbahaya',
  ];

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _calcVersion.dispose();
    _catatanCtrl.dispose();
    for (final d in _draftItems) {
      d.beratCtrl.dispose();
    }
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final katalog = await _masterdataService.getKatalogItems();
      if (!mounted) return;
      setState(() {
        _katalog = katalog;
        if (_draftItems.isEmpty && _katalog.isNotEmpty) {
          _draftItems.add(_DraftItem(kategori: _katalog.first));
        }
      });
      await _loadRiwayat();
      if (!mounted) return;
      setState(() => _isLoading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Sinyal terputus. Tarik ke bawah atau coba muat ulang.';
      });
    }
  }

  /// Muat riwayat pengajuan setoran warga — terpaginasi per status filter.
  Future<void> _loadRiwayat({bool append = false}) async {
    if (append) {
      if (_riwayatLoadingMore || !_riwayatHasMore) return;
      _riwayatLoadingMore = true;
    } else {
      _riwayatPage = 0;
    }
    final statusParam =
        _riwayatStatusFilter == 'Semua' ? null : _riwayatStatusFilter;
    final res = await _wargaService.getWargaSetoranList(
      status: statusParam,
      page: _riwayatPage + 1,
      perPage: _riwayatPerPage,
    );
    if (!mounted) return;
    setState(() {
      _riwayatLoadingMore = false;
      final items = (res['items'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      _riwayat = append ? [..._riwayat, ...items] : items;
      _riwayatPage += 1;
      _riwayatHasMore = res['hasMore'] == true;
      _riwayatTotal = (res['total'] as num?)?.toInt() ?? _riwayat.length;
      _riwayatTotalBerat =
          (res['totalBerat'] as num?)?.toDouble() ?? 0;
      _riwayatTotalNilai =
          (res['totalNilai'] as num?)?.toDouble() ?? 0;
      final counts = res['counts'];
      if (counts is Map) {
        _riwayatCounts = {
          'menunggu': (counts['menunggu'] as num?)?.toInt() ?? 0,
          'disetujui': (counts['disetujui'] as num?)?.toInt() ?? 0,
          'ditolak': (counts['ditolak'] as num?)?.toInt() ?? 0,
        };
      }
    });
  }

  List<Map<String, dynamic>> get _filteredKatalog {
    if (_selectedJenis == 'Semua') return _katalog;
    final filtered = _katalog
        .where((k) =>
            (k['jenis']?.toString().toLowerCase() ?? '')
                .contains(_selectedJenis.toLowerCase()))
        .toList();
    return filtered.isEmpty ? _katalog : filtered;
  }

  double get _totalBerat {
    double sum = 0;
    for (final d in _draftItems) {
      sum += d.berat;
    }
    return sum;
  }

  double get _totalEstimasiRp {
    double sum = 0;
    for (final d in _draftItems) {
      sum += d.subtotal;
    }
    return sum;
  }

  void _addDraftRow() {
    final pool = _filteredKatalog;
    if (pool.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _draftItems.add(_DraftItem(kategori: pool.first));
    });
  }

  void _removeDraftRow(int index) {
    if (_draftItems.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      _draftItems[index].beratCtrl.dispose();
      _draftItems.removeAt(index);
    });
  }

  Future<void> _submitSetoran() async {
    final validItems = <Map<String, dynamic>>[];
    for (final d in _draftItems) {
      if (d.kategori != null && d.berat >= 0.1) {
        validItems.add({
          'id_kategori': d.kategori!['id_kategori'],
          'berat_kg': d.berat,
        });
      }
    }

    if (validItems.isEmpty) {
      showEcoSnack(
        context,
        'Pilih jenis sampah dan isi berat minimal 0.1 Kg.',
        kind: EcoSnackKind.error,
      );
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);
    final res = await _wargaService.ajukanSetoranWarga(
      items: validItems,
      catatan: _catatanCtrl.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final ok = res['success'] == true;
    if (ok) {
      final idSetoran = res['data']?['id_setoran'];
      _catatanCtrl.clear();
      for (final d in _draftItems) {
        d.beratCtrl.dispose();
      }
      _draftItems.clear();
      await _loadInitial();
      setState(() => _activeTab = 1);

      // Tampilkan QR transaksi
      if (idSetoran != null) {
        _showQrDialog(idSetoran.toString());
      }
    } else {
      showEcoSnack(
        context,
        res['message']?.toString() ?? 'Pengajuan gagal.',
        kind: EcoSnackKind.error,
      );
    }
  }

  void _showQrDialog(String idSetoran) {
    final qrData = 'SETORAN:$idSetoran';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.qr_code_2, color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: 12),
            Text('QR Transaksi', style: AppTypography.h3()),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Tunjukkan QR ini ke Pengurus untuk validasi setoran.',
              style: AppTypography.bodyMedium(),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Container(
              width: 200,
              height: 200,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAF8),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
              ),
              child: QrImageView(
                data: qrData,
                version: QrVersions.auto,
                size: 168,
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
            const SizedBox(height: 12),
            Text(
              'ID: #$idSetoran',
              style: AppTypography.caption(),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: qrData));
              HapticFeedback.lightImpact();
              showEcoSnack(
                ctx,
                'QR berhasil disalin.',
                kind: EcoSnackKind.success,
              );
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Salin'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _qrPillButton(String idSetoran) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () => _showQrDialog(idSetoran),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.qr_code_2,
                size: 18,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Text(
                'QR',
                style: AppTypography.caption(
                  color: AppColors.primary,
                ).copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfoDialog(Map<String, dynamic> r) {
    final items = (r['items'] as List?) ?? [];
    final idSetoran = r['id_setoran'];
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.info_outline, color: AppColors.primary, size: 24),
            const SizedBox(width: 8),
            Text('Detail Pengajuan', style: AppTypography.h3()),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('ID: #$idSetoran', style: AppTypography.bodyMedium().copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text('Tanggal: ${r['tanggal'] ?? '-'}', style: AppTypography.bodySmall()),
              const SizedBox(height: 12),
              const Text('Detail Sampah:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• ${item['nama_kategori']} - ${item['berat_kg']} Kg - ${formatRupiah(item['subtotal_rp'] ?? 0)}',
                    style: AppTypography.bodySmall(),
                  ),
                ),
              const SizedBox(height: 8),
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text('Total: ${_kgText((r['total_berat_kg'] as num?) ?? 0)}', style: AppTypography.bodyMedium().copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(formatRupiah(r['total_nilai_rp'] ?? 0), style: AppTypography.h3(color: AppColors.accentGreen), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(Map<String, dynamic> r) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.edit, color: AppColors.prestigeGold, size: 24),
            const SizedBox(width: 8),
            Text('Edit Pengajuan', style: AppTypography.h3()),
          ],
        ),
        content: Text(
          'Fitur edit pengajuan akan segera tersedia. Untuk saat ini, Anda dapat membatalkan pengajuan ini dan membuat pengajuan baru.',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showCancelDialog(dynamic idSetoran) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 24),
            const SizedBox(width: 8),
            Text('Batalkan Pengajuan?', style: AppTypography.h3()),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin membatalkan pengajuan setoran ini? Tindakan ini tidak dapat dibatalkan.',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _cancelSetoran(idSetoran);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelSetoran(dynamic idSetoran) async {
    // TODO: Implement cancel endpoint di backend
    showEcoSnack(
      context,
      'Fitur batalkan pengajuan akan segera tersedia.',
      kind: EcoSnackKind.warning,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount =
        (_riwayatCounts['menunggu'] as num?)?.toInt() ?? 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: AppBar(
        backgroundColor: AppColors.canvasWarm,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              Navigator.pushReplacementNamed(context, '/warga-dashboard');
            }
          },
        ),
        title: Text('Setor Sampah', style: AppTypography.h2()),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadInitial,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          // Segmented track hangat (surfaceCeramic -> pil aktif houseGreen)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Container(
              height: 48,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceCeramic,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  _segmentButton(
                    label: 'Ajukan Baru',
                    selected: _activeTab == 0,
                    onTap: () => setState(() => _activeTab = 0),
                  ),
                  _segmentButton(
                    label: pendingCount > 0
                        ? 'Status ($pendingCount)'
                        : 'Status Pengajuan',
                    selected: _activeTab == 1,
                    onTap: () => setState(() => _activeTab = 1),
                  ),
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
                          child: _activeTab == 0
                              ? KeyedSubtree(
                                  key: const ValueKey('tab-form'),
                                  child: _buildFormTab(),
                                )
                              : KeyedSubtree(
                                  key: const ValueKey('tab-riwayat'),
                                  child: _buildRiwayatTab(),
                                ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _segmentButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : _kAnimBase,
          curve: _kAnimCurve,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.houseGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: AppTypography.bodyMedium(
              color: selected ? Colors.white : AppColors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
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
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: AppRadius.leaf,
              ),
              child: const Icon(Icons.cloud_off_rounded,
                  size: 30, color: AppColors.error),
            ),
            const SizedBox(height: 14),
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
                onPressed: _loadInitial,
                child: const Text('Coba Lagi'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormTab() {
    if (_katalog.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Katalog kategori sampah belum tersedia saat ini.',
            style: AppTypography.bodyMedium(),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
      children: [
        // Hero Band Gradasi Hijau + Gold Ceremony Badge (tanpa blur berat)
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: AppColors.heroGradient,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'Estimasi Tambahan Saldo',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyMedium(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.goldLightTint,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.spa_rounded,
                          size: 14,
                          color: AppColors.prestigeGold,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '1:1 Posko',
                          style: AppTypography.caption(
                            color: AppColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              RepaintBoundary(
                child: ValueListenableBuilder<int>(
                  valueListenable: _calcVersion,
                  builder: (_, _, _) => TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                      begin: _prevEstimasiRp,
                      end: _totalEstimasiRp,
                    ),
                    duration: reduceMotion ? Duration.zero : _kAnimBase,
                    curve: _kAnimCurve,
                    onEnd: () => _prevEstimasiRp = _totalEstimasiRp,
                    builder: (_, val, _) => Text(
                      '+${formatRupiah(val)}',
                      style: AppTypography.displayBold(color: Colors.white),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Divider(height: 1, color: Colors.white24),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.eco_rounded,
                    size: 16,
                    color: AppColors.accentLight,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _calcVersion,
                      builder: (_, _, _) => Text(
                        '${_draftItems.length} item · ${_kgText(_totalBerat)} · ~${(_totalBerat * 1.5).toStringAsFixed(1)} Kg CO₂ terselamatkan',
                        style: AppTypography.caption(color: Colors.white)
                            .copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Filter Cepat Jenis Sampah (agar tidak monoton & mudah dipilih)
        Text('Pilih Kelompok Sampah', style: AppTypography.h3()),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final j in _jenisFilters) ...[
                _jenisChip(j),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        for (int i = 0; i < _draftItems.length; i++) ...[
          _buildDraftCard(i),
          const SizedBox(height: 14),
        ],

        // Tambah Item pill button
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.accentGreen,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.accentGreen),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(50),
              ),
            ),
            onPressed: _addDraftRow,
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Tambah Jenis Sampah'),
          ),
        ),
        const SizedBox(height: 20),

        TextField(
          controller: _catatanCtrl,
          maxLines: 2,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: 'Catatan untuk Pengurus (opsional)',
            hintText: 'Misal: Dikemas 2 kantong, sudah dicuci bersih.',
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: AppColors.accentGreen),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Full-Pill CTA Starbucks (#00754A, 50px radius, tactile press)
        _TactileScale(
          onTap: _isSubmitting ? null : _submitSetoran,
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentGreen,
                foregroundColor: Colors.white,
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              onPressed: _isSubmitting ? null : _submitSetoran,
              icon: const Icon(Icons.send_rounded, size: 20),
              label: Text(
                _isSubmitting
                    ? 'Mengirim Pengajuan...'
                    : 'Ajukan Setoran ke Posko',
                style: AppTypography.button(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _jenisChip(String jenis) {
    final selected = _selectedJenis == jenis;
    return ChoiceChip(
      label: Text(jenis),
      selected: selected,
      selectedColor: AppColors.houseGreen,
      backgroundColor: Colors.white,
      labelStyle: AppTypography.bodyMedium(
        color: selected ? Colors.white : AppColors.textPrimary,
      ).copyWith(fontWeight: FontWeight.w600),
      side: BorderSide(
        color: selected ? AppColors.houseGreen : AppColors.line,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() {
          _selectedJenis = jenis;
          final pool = _filteredKatalog;
          if (_draftItems.isNotEmpty && pool.isNotEmpty) {
            final curId = _draftItems.last.kategori?['id_kategori'];
            if (!pool.any((e) => e['id_kategori'] == curId)) {
              _draftItems.last.kategori = pool.first;
            }
          }
        });
      },
    );
  }

  Widget _buildDraftCard(int index) {
    final item = _draftItems[index];
    final pool = _filteredKatalog;
    final currentId = (item.kategori?['id_kategori'] as num?)?.toInt();
    final effectiveItems = pool.any((e) => (e['id_kategori'] as num?)?.toInt() == currentId)
        ? pool
        : _katalog;
    final harga =
        double.tryParse('${item.kategori?['harga'] ?? item.kategori?['harga_per_kg'] ?? 0}') ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _layeredCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Item #${index + 1}',
                style: AppTypography.caption(color: AppColors.accentGreen)
                    .copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              ValueListenableBuilder<int>(
                valueListenable: _calcVersion,
                builder: (_, _, _) => Text(
                  formatRupiah(item.subtotal),
                  style: AppTypography.h3(color: AppColors.accentGreen),
                ),
              ),
              if (_draftItems.length > 1) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Hapus item',
                  onPressed: () => _removeDraftRow(index),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ValueKey('kat-$index-$currentId'),
            initialValue: currentId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Jenis Sampah',
              filled: true,
              fillColor: AppColors.canvasWarm,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            items: effectiveItems.map((k) {
              final h = double.tryParse('${k['harga'] ?? k['harga_per_kg'] ?? 0}') ?? 0;
              final nama = (k['nama'] ?? k['nama_kategori'] ?? '-').toString();
              return DropdownMenuItem<int>(
                value: (k['id_kategori'] as num).toInt(),
                child: Text(
                  '$nama · ${formatRupiah(h)}/${k['satuan'] ?? 'Kg'}',
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val == null) return;
              final found = effectiveItems.firstWhere(
                (e) => (e['id_kategori'] as num?)?.toInt() == val,
              );
              setState(() => item.kategori = found);
            },
          ),
          const SizedBox(height: 12),
          // Pilihan cepat berat (pill chips)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in _quickWeights)
                ChoiceChip(
                  label: Text(_kgText(w)),
                  selected: (item.berat - w).abs() < 0.01,
                  selectedColor: AppColors.mintWash,
                  backgroundColor: AppColors.canvasWarm,
                  labelStyle: AppTypography.caption(
                    color: (item.berat - w).abs() < 0.01
                        ? AppColors.accentGreen
                        : AppColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.w700),
                  side: BorderSide(
                    color: (item.berat - w).abs() < 0.01
                        ? AppColors.accentGreen
                        : Colors.transparent,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(50),
                  ),
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      item.beratCtrl.text =
                          w == w.roundToDouble() ? '${w.toInt()}' : '$w';
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Input berat + stepper +/- taktil
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: item.beratCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => _calcVersion.value++,
                  decoration: InputDecoration(
                    labelText: 'Berat (Kg)',
                    hintText: '0.0',
                    suffixText: '${formatRupiah(harga)}/Kg',
                    filled: true,
                    fillColor: AppColors.canvasWarm,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _stepButton(
                icon: Icons.remove_rounded,
                onTap: () {
                  final next = (item.berat - 0.5).clamp(0.0, 999.0);
                  setState(() {
                    item.beratCtrl.text = next == 0
                        ? ''
                        : (next == next.roundToDouble()
                            ? '${next.toInt()}'
                            : next.toStringAsFixed(1));
                  });
                },
              ),
              const SizedBox(width: 6),
              _stepButton(
                icon: Icons.add_rounded,
                onTap: () {
                  final next = (item.berat + 0.5).clamp(0.5, 999.0);
                  setState(() {
                    item.beratCtrl.text = next == next.roundToDouble()
                        ? '${next.toInt()}'
                        : next.toStringAsFixed(1);
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
      color: AppColors.surfaceCeramic,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: AppColors.houseGreen, size: 20),
        ),
      ),
    );
  }

  IconData _kategoriIcon(String nama) => kategoriIconFor(nama);

  Widget _buildRiwayatTab() {
    if (_riwayat.isEmpty) {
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
                  Icons.spa_rounded,
                  color: AppColors.accentGreen,
                  size: 36,
                ),
              ),
              const SizedBox(height: 16),
              Text('Belum Ada Pengajuan', style: AppTypography.h3()),
              const SizedBox(height: 6),
              Text(
                'Yuk ajukan setoran sampah pilahanmu agar langsung diproses pengurus!',
                style: AppTypography.bodyMedium(),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    const statusOptions = [
      ('Semua', 'Semua'),
      ('menunggu', 'Menunggu'),
      ('disetujui', 'Disetujui'),
      ('ditolak', 'Ditolak'),
    ];

    // Backend baru sudah memfilter per status; filter client tetap ada
    // sebagai cadangan untuk backend lama.
    final filtered = _riwayatStatusFilter == 'Semua'
        ? _riwayat
        : _riwayat
            .where((r) => (r['status']?.toString() ?? 'menunggu') == _riwayatStatusFilter)
            .toList();

    final totalBerat = _riwayatTotalBerat;
    final totalNilai = _riwayatTotalNilai;

    final labelStatus = _riwayatStatusFilter == 'menunggu'
        ? 'Menunggu Validasi'
        : (_riwayatStatusFilter == 'disetujui'
            ? 'Setoran Disetujui'
            : (_riwayatStatusFilter == 'ditolak'
                ? 'Pengajuan Ditolak'
                : 'Ringkasan Pengajuan'));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final opt in statusOptions) ...[
                  ChoiceChip(
                    label: Text(opt.$2),
                    selected: _riwayatStatusFilter == opt.$1,
                    selectedColor: AppColors.mintWash,
                    backgroundColor: Colors.white,
                    labelStyle: AppTypography.caption(
                      color: _riwayatStatusFilter == opt.$1
                          ? AppColors.accentGreen
                          : AppColors.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w700),
                    side: BorderSide(
                      color: _riwayatStatusFilter == opt.$1
                          ? AppColors.accentGreen
                          : AppColors.line,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50),
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      if (_riwayatStatusFilter == opt.$1) return;
                      setState(() => _riwayatStatusFilter = opt.$1);
                      _loadRiwayat();
                    },
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? EcoEmptyState(
                  illustration: 'empty_4zx0',
                  title: 'Tidak Ada Data',
                  message: 'Tidak ada pengajuan dengan status ini.',
                )
              : RefreshIndicator(
                  color: AppColors.accentGreen,
                  onRefresh: _loadInitial,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                    itemCount:
                        filtered.length + 1 + (_riwayatHasMore ? 1 : 0),
                    itemBuilder: (_, idx) {
                      if (idx > filtered.length) {
                        return EcoLoadMoreButton(
                          isLoading: _riwayatLoadingMore,
                          onPressed: () => _loadRiwayat(append: true),
                        );
                      }
                      if (idx == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Container(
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
                                        '$_riwayatTotal Pengajuan',
                                        style: AppTypography.h1(color: Colors.white),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Total berat: ${_kgText(totalBerat)}',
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
                                      'Total Nilai',
                                      style: AppTypography.caption(
                                        color: Colors.white.withValues(alpha: 0.8),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      formatRupiah(totalNilai),
                                      style: AppTypography.h3(color: Colors.white),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      final r = filtered[idx - 1];
                      final status = r['status']?.toString() ?? 'menunggu';
                      final isOk = status == 'disetujui';
                      final isNo = status == 'ditolak';
                      final isPending = status == 'menunggu';
                      final items = (r['items'] as List?) ?? [];
                      final idSetoran = r['id_setoran'];

                      return Padding(
                        key: ValueKey(r['id_setoran'] ?? idx),
                        padding: EdgeInsets.only(
                          bottom: idx == filtered.length ? 0 : 14,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: _layeredCardDecoration(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 21,
                                    backgroundColor: isOk
                                        ? AppColors.mintWash
                                        : (isNo
                                            ? const Color(0xFFFEF2F2)
                                            : AppColors.goldLightTint),
                                    child: Icon(
                                      isOk
                                          ? Icons.check_circle_rounded
                                          : (isNo
                                              ? Icons.cancel_rounded
                                              : Icons.hourglass_top_rounded),
                                      size: 20,
                                      color: isOk
                                          ? AppColors.accentGreen
                                          : (isNo
                                              ? AppColors.error
                                              : AppColors.textPrimary),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isOk
                                              ? 'Disetujui'
                                              : (isNo ? 'Ditolak' : 'Menunggu Validasi'),
                                          style: AppTypography.h3(
                                            color: isOk
                                                ? AppColors.accentGreen
                                                : (isNo
                                                    ? AppColors.error
                                                    : AppColors.textPrimary),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          r['tanggal']?.toString() ?? '-',
                                          style: AppTypography.caption(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Tombol QR pill selalu tampil untuk semua status
                                  _qrPillButton(idSetoran.toString()),
                                  const SizedBox(width: 4),
                                  // Menu titik 3: aksi berbeda untuk pending vs final
                                  PopupMenuButton<String>(
                                    icon: const Icon(
                                      Icons.more_vert_rounded,
                                      color: AppColors.textSecondary,
                                      size: 20,
                                    ),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 140),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    onSelected: (aksi) {
                                      if (aksi == 'info') {
                                        _showInfoDialog(r);
                                      } else if (aksi == 'edit' && isPending) {
                                        _showEditDialog(r);
                                      } else if (aksi == 'batalkan' && isPending) {
                                        _showCancelDialog(idSetoran);
                                      }
                                    },
                                    itemBuilder: (ctx) => [
                                      PopupMenuItem(
                                        value: 'info',
                                        height: 38,
                                        child: Row(
                                          children: [
                                            const Icon(
                                              Icons.info_outline,
                                              size: 16,
                                              color: AppColors.accentGreen,
                                            ),
                                            const SizedBox(width: 10),
                                            Text('Info Detail', style: AppTypography.bodySmall()),
                                          ],
                                        ),
                                      ),
                                      if (isPending) ...[
                                        PopupMenuItem(
                                          value: 'edit',
                                          height: 38,
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.edit_outlined,
                                                size: 16,
                                                color: AppColors.prestigeGold,
                                              ),
                                              const SizedBox(width: 10),
                                              Text('Edit Pengajuan', style: AppTypography.bodySmall()),
                                            ],
                                          ),
                                        ),
                                        const PopupMenuDivider(height: 1),
                                        PopupMenuItem(
                                          value: 'batalkan',
                                          height: 38,
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.cancel_outlined,
                                                size: 16,
                                                color: AppColors.error,
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                'Batalkan',
                                                style: AppTypography.bodySmall(
                                                  color: AppColors.error,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                              const Divider(height: 24, color: AppColors.line),
                              for (int i = 0; i < items.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      _kategoriIcon(
                                          items[i]['nama_kategori']?.toString() ?? ''),
                                      size: 18,
                                      color: kategoriColorFor(
                                        name: items[i]['nama_kategori']
                                            ?.toString(),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${items[i]['nama_kategori']} · ${items[i]['berat_kg']} Kg',
                                        style: AppTypography.bodyMedium(
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      formatRupiah(items[i]['subtotal_rp'] ?? 0),
                                      style: AppTypography.bodyMedium(
                                        color: AppColors.textSecondary,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ],
                              if (r['catatan'] != null &&
                                  r['catatan'].toString().trim().isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text(
                                  'Catatan: ${r['catatan']}',
                                  style: AppTypography.caption(),
                                ),
                              ],
                              const Divider(height: 20, color: AppColors.line),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Total ${_kgText((r['total_berat_kg'] as num?) ?? 0)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyMedium(
                                        color: AppColors.textPrimary,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      formatRupiah(r['total_nilai_rp'] ?? 0),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.h3(color: AppColors.accentGreen),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _DraftItem {
  Map<String, dynamic>? kategori;
  final TextEditingController beratCtrl = TextEditingController();

  _DraftItem({this.kategori});

  double get berat =>
      double.tryParse(beratCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

  double get subtotal {
    final harga =
        double.tryParse('${kategori?['harga'] ?? kategori?['harga_per_kg'] ?? 0}') ?? 0.0;
    return berat * harga;
  }
}
