import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';

const Duration _kAnimFast = Duration(milliseconds: 110);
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
    final reduceMotion = MediaQuery.of(context).disableAnimations;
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
  final AuthService _authService = AuthService();

  int _activeTab = 0; // 0 = Ajukan Baru, 1 = Status Pengajuan
  String _selectedJenis = 'Semua';
  String _riwayatStatusFilter = 'Semua';
  List<Map<String, dynamic>> _katalog = [];
  List<Map<String, dynamic>> _riwayat = [];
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
      final res = await Future.wait([
        _authService.getKatalogItems(),
        _authService.getWargaSetoranList(),
      ]);
      if (!mounted) return;
      setState(() {
        _katalog = res[0];
        _riwayat = res[1];
        if (_draftItems.isEmpty && _katalog.isNotEmpty) {
          _draftItems.add(_DraftItem(kategori: _katalog.first));
        }
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Sinyal terputus. Tarik ke bawah atau coba muat ulang.';
      });
    }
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih jenis sampah dan isi berat minimal 0.1 Kg.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _isSubmitting = true);
    final res = await _authService.ajukanSetoranWarga(
      items: validItems,
      catatan: _catatanCtrl.text,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final ok = res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? 'Pengajuan diproses.'),
        backgroundColor: ok ? AppColors.accentGreen : AppColors.error,
      ),
    );
    if (ok) {
      _catatanCtrl.clear();
      for (final d in _draftItems) {
        d.beratCtrl.dispose();
      }
      _draftItems.clear();
      await _loadInitial();
      setState(() => _activeTab = 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount =
        _riwayat.where((r) => r['status'] == 'menunggu').length;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: AppBar(
        backgroundColor: AppColors.canvasWarm,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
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
          duration: MediaQuery.of(context).disableAnimations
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

    final reduceMotion = MediaQuery.of(context).disableAnimations;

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
                  Text(
                    'Estimasi Tambahan Saldo',
                    style: AppTypography.bodyMedium(
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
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
                      '+${_rupiah(val)}',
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
                  _rupiah(item.subtotal),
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
                  '$nama · ${_rupiah(h)}/${k['satuan'] ?? 'Kg'}',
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
                    suffixText: '${_rupiah(harga)}/Kg',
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

    final filtered = _riwayatStatusFilter == 'Semua'
        ? _riwayat
        : _riwayat
            .where((r) => (r['status']?.toString() ?? 'menunggu') == _riwayatStatusFilter)
            .toList();

    final totalBerat = filtered.fold<double>(
      0,
      (sum, e) => sum + ((e['total_berat_kg'] as num?)?.toDouble() ?? 0),
    );
    final totalNilai = filtered.fold<double>(
      0,
      (sum, e) => sum + ((e['total_nilai_rp'] as num?)?.toDouble() ?? 0),
    );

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
                      setState(() => _riwayatStatusFilter = opt.$1);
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
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Tidak ada pengajuan dengan status ini.',
                      style: AppTypography.bodyMedium(),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.accentGreen,
                  onRefresh: _loadInitial,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
                    itemCount: filtered.length + 1,
                    itemBuilder: (_, idx) {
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
                                        '${filtered.length} Pengajuan',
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
                                      _rupiah(totalNilai),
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
                      final items = (r['items'] as List?) ?? [];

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
                                  Text(
                                    '${items.length} jenis',
                                    style: AppTypography.caption(),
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
                                      color: AppColors.accentGreen,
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
                                      _rupiah(items[i]['subtotal_rp'] ?? 0),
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
                                  Text(
                                    'Total ${_kgText((r['total_berat_kg'] as num?) ?? 0)}',
                                    style: AppTypography.bodyMedium(
                                      color: AppColors.textPrimary,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  Text(
                                    _rupiah(r['total_nilai_rp'] ?? 0),
                                    style: AppTypography.h3(color: AppColors.accentGreen),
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
