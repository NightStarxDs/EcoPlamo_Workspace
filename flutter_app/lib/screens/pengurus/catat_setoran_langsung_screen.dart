import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/icons_d2.dart';
import '../../services/masterdata_service.dart';
import '../../services/pengurus_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../utils/kategori_icon.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_snackbar.dart';

String _kgText(num v) {
  final d = v.toDouble();
  return d == d.roundToDouble() ? '${d.toInt()} Kg' : '${d.toStringAsFixed(1)} Kg';
}

BoxDecoration _cardDecoration() => BoxDecoration(
      color: AppColors.cardBg,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.line),
    );

class _DraftItem {
  Map<String, dynamic>? kategori;
  final TextEditingController beratCtrl = TextEditingController();

  _DraftItem({this.kategori});

  double get berat =>
      double.tryParse(beratCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;

  double get subtotal {
    final harga = double.tryParse(
            '${kategori?['harga'] ?? kategori?['harga_per_kg'] ?? 0}') ??
        0.0;
    return berat * harga;
  }
}

/// Layar Catat Setoran Langsung oleh Pengurus (US-07).
/// Untuk warga yang datang ke posko tanpa mengajukan lewat aplikasi —
/// setoran langsung berstatus "Disetujui" dan saldo langsung bertambah.
class CatatSetoranLangsungScreen extends StatefulWidget {
  const CatatSetoranLangsungScreen({super.key});

  @override
  State<CatatSetoranLangsungScreen> createState() =>
      _CatatSetoranLangsungScreenState();
}

class _CatatSetoranLangsungScreenState
    extends State<CatatSetoranLangsungScreen> {
  final PengurusService _pengurusService = PengurusService();
  final MasterdataService _masterdataService = MasterdataService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _warga = [];
  List<Map<String, dynamic>> _katalog = [];
  Map<String, dynamic>? _selectedWarga;

  final List<_DraftItem> _draftItems = [];

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  static const List<double> _quickWeights = [0.5, 1.0, 2.0, 5.0];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    for (final d in _draftItems) {
      d.beratCtrl.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait([
        _pengurusService.getWargaList(),
        _masterdataService.getKatalogItems(),
      ]);
      if (!mounted) return;
      final warga = results[0];
      final katalog = results[1];
      setState(() {
        _warga = warga;
        _katalog = katalog;
        if (_draftItems.isEmpty && _katalog.isNotEmpty) {
          _draftItems.add(_DraftItem(kategori: _katalog.first));
        }
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal memuat data. Coba muat ulang.';
      });
    }
  }

  List<Map<String, dynamic>> get _filteredWarga {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = _warga.where((w) {
      // Backend menandai warga belum verifikasi — tidak bisa dicatat.
      if ((w['status_verifikasi'] ?? 'terverifikasi') != 'terverifikasi') {
        return false;
      }
      if (q.isEmpty) return true;
      return (w['nama_lengkap']?.toString().toLowerCase() ?? '')
              .contains(q) ||
          (w['alamat']?.toString().toLowerCase() ?? '').contains(q) ||
          (w['no_whatsapp']?.toString() ?? '').contains(q);
    }).toList();
    return list;
  }

  double get _totalBerat =>
      _draftItems.fold(0.0, (s, d) => s + d.berat);
  double get _totalNilai =>
      _draftItems.fold(0.0, (s, d) => s + d.subtotal);

  void _resetForm() {
    for (final d in _draftItems) {
      d.beratCtrl.dispose();
    }
    _draftItems.clear();
    if (_katalog.isNotEmpty) {
      _draftItems.add(_DraftItem(kategori: _katalog.first));
    }
    _selectedWarga = null;
  }

  Future<void> _submit() async {
    if (_selectedWarga == null) {
      showEcoSnack(context, 'Pilih warga terlebih dahulu.',
          kind: EcoSnackKind.error);
      return;
    }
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

    final idWarga = int.tryParse('${_selectedWarga!['id_warga']}') ?? 0;
    if (idWarga <= 0) {
      showEcoSnack(context, 'Data warga tidak valid.',
          kind: EcoSnackKind.error);
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);
    final res = await _pengurusService.catatSetoran(
      idWarga: idWarga,
      items: validItems,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final ok = res['success'] == true;
    showEcoSnack(
      context,
      res['message']?.toString() ?? 'Setoran dicatat.',
      kind: ok ? EcoSnackKind.success : EcoSnackKind.error,
    );
    if (ok) {
      _resetForm();
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final wargaList = _filteredWarga;
    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: AppBar(
        backgroundColor: AppColors.canvasWarm,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Catat Setoran Langsung', style: AppTypography.h2()),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loadData,
            icon: SolarIcon(SolarIcons.refreshBold),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorState()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    _buildWargaPicker(wargaList),
                    const SizedBox(height: 16),
                    _buildItemsCard(),
                    const SizedBox(height: 16),
                    _buildTotalCard(),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(50),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _submit,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : SolarIcon(SolarIcons.checkCircleBold),
                        label: Text(
                          _isSubmitting ? 'Menyimpan...' : 'Catat Setoran',
                          style: AppTypography.bodyMedium(
                            color: Colors.white,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildWargaPicker(List<Map<String, dynamic>> wargaList) {
    final selected = _selectedWarga;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Warga Penyetor', style: AppTypography.h3()),
          const SizedBox(height: 4),
          Text(
            'Hanya warga terverifikasi yang bisa dicatat.',
            style: AppTypography.caption(),
          ),
          const SizedBox(height: 12),
          if (selected != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.accentGreen),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Text(
                      (selected['nama_lengkap']?.toString() ?? 'W')
                          .trim()
                          .isNotEmpty
                          ? selected['nama_lengkap']
                              .toString()
                              .trim()[0]
                              .toUpperCase()
                          : 'W',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          selected['nama_lengkap']?.toString() ?? 'Warga',
                          style: AppTypography.bodyMedium().copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${selected['alamat'] ?? '-'} · Saldo ${formatRupiah(selected['total_saldo'] ?? 0)}',
                          style: AppTypography.caption(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ganti warga',
                    icon: SolarIcon(SolarIcons.closeBold,
                        color: AppColors.textSecondary),
                    onPressed: () => setState(() => _selectedWarga = null),
                  ),
                ],
              ),
            )
          else ...[
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: SolarIcon(SolarIcons.magnifierBold,
                    color: AppColors.textSecondary),
                hintText: 'Cari nama, alamat, atau WhatsApp...',
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: wargaList.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const EcoIllustration(
                            asset: 'people_ka7y',
                            size: 72,
                            fallbackIcon: SolarIcons.userBold,
                            fallbackColor: AppColors.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tidak ada warga terverifikasi yang cocok.',
                            style: AppTypography.bodyMedium(),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: wargaList.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final w = wargaList[i];
                        final nama =
                            w['nama_lengkap']?.toString() ?? 'Warga';
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => _selectedWarga = w),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.line),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        nama,
                                        style: AppTypography.bodyMedium()
                                            .copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${w['alamat'] ?? '-'} · ${_kgText((w['total_berat_kg'] as num?) ?? 0)} total',
                                        style: AppTypography.caption(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatRupiah(w['total_saldo'] ?? 0),
                                  style: AppTypography.caption().copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accentGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildItemsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Jenis & Berat Sampah', style: AppTypography.h3()),
              TextButton.icon(
                onPressed: () => setState(() {
                  _draftItems.add(_DraftItem(
                    kategori: _katalog.isNotEmpty ? _katalog.first : null,
                  ));
                }),
                icon: SolarIcon(SolarIcons.addBold, size: 18),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _draftItems.length; i++) _buildDraftRow(i),
        ],
      ),
    );
  }

  Widget _buildDraftRow(int index) {
    final d = _draftItems[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SolarIcon(
                kategoriIconFor(
                    d.kategori?['nama_kategori']?.toString() ?? ''),
                color: AppColors.accentGreen,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: d.kategori?['id_kategori'] is int
                      ? d.kategori!['id_kategori'] as int
                      : int.tryParse(
                          '${d.kategori?['id_kategori'] ?? ''}'),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  items: [
                    for (final k in _katalog)
                      DropdownMenuItem<int>(
                        value: int.tryParse('${k['id_kategori']}'),
                        child: Text(
                          k['nama_kategori']?.toString() ?? '-',
                          style: AppTypography.bodyMedium(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      d.kategori = _katalog.firstWhere(
                        (k) => '${k['id_kategori']}' == '$v',
                        orElse: () => _katalog.first,
                      );
                    });
                  },
                ),
              ),
              if (_draftItems.length > 1)
                IconButton(
                  tooltip: 'Hapus item',
                  icon: SolarIcon(SolarIcons.closeCircleBold,
                      color: AppColors.error, size: 20),
                  onPressed: () => setState(() {
                    d.beratCtrl.dispose();
                    _draftItems.removeAt(index);
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: d.beratCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Berat (Kg)',
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.canvasWarm,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatRupiah(d.subtotal),
                style: AppTypography.bodyMedium().copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.accentGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final w in _quickWeights)
                ActionChip(
                  label: Text(_kgText(w),
                      style: AppTypography.caption().copyWith(
                          fontWeight: FontWeight.w600)),
                  backgroundColor: AppColors.surfaceCeramic,
                  side: BorderSide.none,
                  onPressed: () =>
                      setState(() => d.beratCtrl.text = '$w'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTotalCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Total Berat',
                  style: AppTypography.caption(
                      color: Colors.white.withValues(alpha: 0.84))),
              Text(_kgText(_totalBerat),
                  style: AppTypography.h2(color: Colors.white)),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Estimasi Nilai',
                  style: AppTypography.caption(
                      color: Colors.white.withValues(alpha: 0.8))),
              Text(formatRupiah(_totalNilai),
                  style: AppTypography.h3(color: Colors.white)),
            ],
          ),
        ],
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
            SolarIcon(SolarIcons.cloudCrossBold,
                size: 44, color: AppColors.error),
            const SizedBox(height: 12),
            Text(_errorMessage ?? 'Terjadi kesalahan.',
                style: AppTypography.bodyMedium(), textAlign: TextAlign.center),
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
}
