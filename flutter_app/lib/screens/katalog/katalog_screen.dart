import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/katalog_item.dart';
import '../../services/auth_service.dart';
import '../../services/katalog_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_bottom_nav.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../pengurus/catat_setoran_screen.dart';

/// Pilihan urutan di tombol filter.
enum _Urutan { bawaan, termurah, termahal }

const Duration _kAnimBase = Duration(milliseconds: 240);
const Curve _kAnimCurve = Curves.easeOutCubic;

/// Screen: Katalog Harga Sampah
/// - Untuk Warga: Melihat daftar harga sampah aktif
/// - Untuk Pengurus: Mengelola kategori sampah dengan tata letak rapi, cepat, dan modern
class KatalogScreen extends StatefulWidget {
  const KatalogScreen({super.key});

  @override
  State<KatalogScreen> createState() => _KatalogScreenState();
}

class _KatalogScreenState extends State<KatalogScreen> {
  final _katalogService = KatalogService();
  final _authService = AuthService();
  final _searchController = TextEditingController();

  List<KatalogItem> _items = [];
  bool _isLoading = true;
  String? _errorMessage;
  bool _isPengurus = false;

  String _keyword = '';
  String _kategoriAktif = 'Semua';
  _Urutan _urutan = _Urutan.bawaan;

  @override
  void initState() {
    super.initState();
    _checkRoleAndLoad();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------- Data ----------------

  Future<void> _checkRoleAndLoad() async {
    final isPengurus = await _authService.isPengurus();
    if (!mounted) return;
    setState(() => _isPengurus = isPengurus);
    await _loadKatalog();
  }

  Future<void> _loadKatalog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final items = await _katalogService.fetchKatalog(all: _isPengurus);
      if (!mounted) return;
      setState(() => _items = items);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> get _daftarKategori {
    final jenis =
        _items
            .map((item) => item.jenis)
            .whereType<String>()
            .where((j) => j.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return ['Semua', ...jenis];
  }

  int _countKategori(String kategori) {
    if (kategori == 'Semua') return _items.length;
    return _items.where((item) => item.jenis == kategori).length;
  }

  List<KatalogItem> get _itemsTampil {
    final keyword = _keyword.trim().toLowerCase();

    final hasil = _items.where((item) {
      final cocokKategori =
          _kategoriAktif == 'Semua' || item.jenis == _kategoriAktif;
      final cocokKeyword =
          keyword.isEmpty ||
          item.nama.toLowerCase().contains(keyword) ||
          item.kode.toLowerCase().contains(keyword);
      return cocokKategori && cocokKeyword;
    }).toList();

    if (_urutan == _Urutan.termurah) {
      hasil.sort((a, b) => a.harga.compareTo(b.harga));
    } else if (_urutan == _Urutan.termahal) {
      hasil.sort((a, b) => b.harga.compareTo(a.harga));
    }
    return hasil;
  }

  // ---------------- Aksi Pengurus (Tambah / Edit / Nonaktifkan / Hapus) ----------------

  bool _isBerbahaya(KatalogItem item) {
    final j = (item.jenis ?? '').toLowerCase();
    final n = item.nama.toLowerCase();
    return j.contains('b3') ||
        j.contains('berbahaya') ||
        n.contains('aki') ||
        n.contains('baterai');
  }

  /// Warna aksen identitas material
  Color _kodeColor(KatalogItem item) {
    if (_isBerbahaya(item)) return AppColors.error;
    final jenis = (item.jenis ?? '').toLowerCase();
    final prefix = item.kode.isEmpty ? '' : item.kode[0].toUpperCase();
    if (jenis.contains('plastik') || prefix == 'P') {
      return const Color(0xFF0284C7); // Plastik – Ocean Cyan
    }
    if (jenis.contains('logam') || prefix == 'C') {
      return const Color(0xFFD97706); // Logam/Kaleng – Warm Amber
    }
    if (jenis.contains('kertas') || prefix == 'K') {
      return AppColors.accentGreen; // Kertas – Forest Emerald
    }
    if (jenis.contains('minyak') || prefix == 'M') {
      return const Color(0xFFCA8A04); // Minyak – Golden Ochre
    }
    return AppColors.textSecondary;
  }

  /// Ikon spesifik sesuai jenis/nama sampah agar tidak seragam logo daur ulang
  IconData _kategoriIcon(KatalogItem item) {
    if (_isBerbahaya(item)) return Icons.battery_alert_rounded;
    final n = item.nama.toLowerCase();
    final j = (item.jenis ?? '').toLowerCase();

    if (n.contains('minyak') || n.contains('jelantah') || j.contains('minyak')) {
      return Icons.water_drop_rounded;
    }
    if (n.contains('buku')) return Icons.menu_book_rounded;
    if (n.contains('koran')) return Icons.newspaper_rounded;
    if (n.contains('kardus')) return Icons.inventory_2_rounded;
    if (n.contains('hvs') || n.contains('kertas') || n.contains('telur') || j.contains('kertas')) {
      return Icons.description_rounded;
    }
    if (n.contains('cd') || n.contains('kaset')) return Icons.album_rounded;
    if (n.contains('asoy') || n.contains('kantong')) return Icons.shopping_bag_rounded;
    if (n.contains('botol') || n.contains('cup') || n.contains('gelas') || n.contains('tutup')) {
      return Icons.local_drink_rounded;
    }
    if (n.contains('ember') || n.contains('hdpe') || j.contains('plastik')) {
      return Icons.cleaning_services_rounded;
    }
    if (n.contains('panci') || n.contains('alma') || n.contains('dapur')) {
      return Icons.soup_kitchen_rounded;
    }
    if (n.contains('kaleng') || n.contains('alka')) {
      return Icons.local_cafe_rounded;
    }
    if (n.contains('besi') || n.contains('aluminium') || j.contains('logam')) {
      return Icons.build_circle_rounded;
    }
    return Icons.category_rounded;
  }

  void _tambahKategoriModal() {
    _formKategoriModal(null);
  }

  void _editKategoriModal(KatalogItem item) {
    _formKategoriModal(item);
  }

  void _formKategoriModal(KatalogItem? item) {
    final isEdit = item != null;
    final kodeCtrl = TextEditingController(text: item?.kode ?? '');
    final namaCtrl = TextEditingController(text: item?.nama ?? '');
    final hargaCtrl = TextEditingController(
      text: item != null ? item.harga.toStringAsFixed(0) : '',
    );
    final satuanCtrl = TextEditingController(text: item?.satuan ?? 'kg');
    final jenisCtrl = TextEditingController(text: item?.jenis ?? 'Plastik');
    final deskripsiCtrl = TextEditingController(text: item?.deskripsi ?? '');
    bool isSaving = false;

    InputDecoration inputDec({required String label, required String hint}) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: AppTypography.caption(color: AppColors.textSecondary),
        hintStyle: AppTypography.caption(color: AppColors.textHint),
        filled: true,
        fillColor: AppColors.surfaceCeramic.withValues(alpha: 0.35),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.brandEmerald, width: 1.5),
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setMState) => Container(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 14,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderLight,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isEdit ? Icons.edit_note_rounded : Icons.add_circle_outline_rounded,
                        color: AppColors.brandEmerald,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEdit
                                ? 'Edit Kategori Sampah'
                                : 'Tambah Kategori Baru',
                            style: AppTypography.h3(color: AppColors.textPrimary),
                          ),
                          Text(
                            isEdit
                                ? 'Perbarui harga atau rincian spesifikasi sampah'
                                : 'Daftarkan jenis sampah baru ke katalog posko',
                            style: AppTypography.caption(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    SizedBox(
                      width: 95,
                      child: TextField(
                        controller: kodeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        style: AppTypography.bodyMedium().copyWith(fontWeight: FontWeight.w600),
                        decoration: inputDec(label: 'Kode', hint: 'P1, C1'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: namaCtrl,
                        style: AppTypography.bodyMedium(),
                        decoration: inputDec(
                          label: 'Nama Sampah',
                          hint: 'Contoh: Kardus Tebal',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: hargaCtrl,
                        keyboardType: TextInputType.number,
                        style: AppTypography.bodyMedium().copyWith(fontWeight: FontWeight.w600),
                        decoration: inputDec(
                          label: 'Harga per Satuan (Rp)',
                          hint: '3000',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: satuanCtrl,
                        style: AppTypography.bodyMedium(),
                        decoration: inputDec(label: 'Satuan', hint: 'kg / liter'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: jenisCtrl,
                  style: AppTypography.bodyMedium(),
                  decoration: inputDec(
                    label: 'Kelompok Kategori',
                    hint: 'Plastik / Kertas / Logam / Minyak / B3 / Berbahaya',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      'Plastik',
                      'Kertas',
                      'Logam',
                      'Minyak',
                      'B3 / Berbahaya',
                    ])
                      ActionChip(
                        label: Text(preset),
                        backgroundColor: AppColors.canvasWarm,
                        side: const BorderSide(color: AppColors.line),
                        labelStyle: AppTypography.caption(
                          color: AppColors.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                        onPressed: () => setMState(() => jenisCtrl.text = preset),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: deskripsiCtrl,
                  maxLines: 2,
                  style: AppTypography.bodyMedium(),
                  decoration: inputDec(
                    label: 'Deskripsi / Kondisi',
                    hint: 'Bersih, kering, tidak tercampur minyak atau tanah',
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandEmerald,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(50), // Starbucks signature full-pill
                      ),
                    ),
                    onPressed: isSaving
                        ? null
                        : () async {
                            final nama = namaCtrl.text.trim();
                            final harga =
                                double.tryParse(hargaCtrl.text.trim()) ?? 0;
                            if (nama.isEmpty || harga <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Nama dan harga valid wajib diisi.',
                                  ),
                                ),
                              );
                              return;
                            }
                            final messenger = ScaffoldMessenger.of(context);
                            final nav = Navigator.of(ctx);
                            setMState(() => isSaving = true);
                            Map<String, dynamic> res;
                            if (isEdit) {
                              res = await _authService.updateKategoriSampah(
                                id: item.id,
                                kode: kodeCtrl.text.trim(),
                                nama: nama,
                                harga: harga,
                                satuan: satuanCtrl.text,
                                jenis: jenisCtrl.text,
                                deskripsi: deskripsiCtrl.text,
                              );
                            } else {
                              res = await _authService.tambahKategoriSampah(
                                kode: kodeCtrl.text.trim(),
                                nama: nama,
                                harga: harga,
                                satuan: satuanCtrl.text,
                                jenis: jenisCtrl.text,
                                deskripsi: deskripsiCtrl.text,
                              );
                            }
                            if (!mounted) return;
                            nav.pop();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  res['message']?.toString() ?? 'Selesai.',
                                ),
                                backgroundColor: res['success'] == true
                                    ? AppColors.primary
                                    : AppColors.error,
                              ),
                            );
                            if (res['success'] == true) _loadKatalog();
                          },
                    child: isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            isEdit ? 'Simpan Perubahan' : 'Tambah Sekarang',
                            style: AppTypography.button(color: Colors.white),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleStatus(KatalogItem item) async {
    final nextStatus = item.status == 'aktif' ? 'nonaktif' : 'aktif';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          item.status == 'aktif'
              ? 'Nonaktifkan Kategori?'
              : 'Aktifkan Kategori?',
          style: AppTypography.h3(),
        ),
        content: Text(
          'Ubah status "${item.nama}" menjadi $nextStatus? Kategori nonaktif tidak akan muncul di katalog warga.',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: AppTypography.button(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: item.status == 'aktif' ? AppColors.warningDark : AppColors.brandEmerald,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(item.status == 'aktif' ? 'Nonaktifkan' : 'Aktifkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final res = await _authService.toggleStatusKategoriSampah(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? ''),
        backgroundColor: res['success'] == true
            ? AppColors.primary
            : AppColors.error,
      ),
    );
    if (res['success'] == true) _loadKatalog();
  }

  Future<void> _hapusKategori(KatalogItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Hapus Kategori Sampah?', style: AppTypography.h3()),
        content: Text(
          'Apakah Anda yakin ingin menghapus "${item.nama}" secara permanen?',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: AppTypography.button(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.figmaError,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Permanen'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final res = await _authService.hapusKategoriSampah(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res['message']?.toString() ?? ''),
        backgroundColor: res['success'] == true
            ? AppColors.primary
            : AppColors.error,
      ),
    );
    if (res['success'] == true) _loadKatalog();
  }

  // ---------------- Navigasi ----------------

  void _onNavTap(int index) {
    HapticFeedback.selectionClick();
    if (index == 1) return;
    if (index == 0) {
      Navigator.pushReplacementNamed(
        context,
        _isPengurus ? '/pengurus-dashboard' : '/warga-dashboard',
      );
    } else if (index == 2) {
      if (_isPengurus) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
        );
      } else {
        EcoScanModal.show(context);
      }
    } else if (index == 3) {
      Navigator.pushReplacementNamed(context, '/info');
    } else if (index == 4) {
      Navigator.pushReplacementNamed(context, '/profile');
    }
  }

  PreferredSizeWidget _buildAppBar() {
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
      title: Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Eco Plamo', style: AppTypography.h2(color: Colors.white)),
            Text(
              'Katalog Sampah',
              style: AppTypography.caption(
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Segarkan',
          icon: const Icon(Icons.refresh_rounded, color: Colors.white, size: 22),
          onPressed: _loadKatalog,
        ),
      ],
    );
  }

  void _bukaFilter() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        Widget opsi(_Urutan nilai, String label) {
          return ListTile(
            title: Text(label, style: AppTypography.bodyLarge()),
            trailing: Icon(
              _urutan == nilai ? Icons.check_circle_rounded : Icons.circle_outlined,
              color: _urutan == nilai ? AppColors.brandEmerald : AppColors.border,
            ),
            onTap: () {
              setState(() => _urutan = nilai);
              Navigator.pop(ctx);
            },
          );
        }

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                child: Text('Urutkan Berdasarkan Harga', style: AppTypography.h3()),
              ),
              opsi(_Urutan.bawaan, 'Bawaan / Abjad'),
              opsi(_Urutan.termurah, 'Harga terendah ke tertinggi'),
              opsi(_Urutan.termahal, 'Harga tertinggi ke terendah'),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  // ---------------- Tampilan ----------------

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: _buildAppBar(),
      floatingActionButton: _isPengurus
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.accentGreen,
              foregroundColor: Colors.white,
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(50), // Starbucks signature full-pill
              ),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: Text(
                'Tambah Sampah',
                style: AppTypography.button(color: Colors.white).copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              onPressed: _tambahKategoriModal,
            )
          : null,
      body: EcoResponsiveBody(
        currentIndex: 1,
        onTap: _onNavTap,
        onScanTap: () {
          if (_isPengurus) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
            );
          } else {
            EcoScanModal.show(context);
          }
        },
        child: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: RefreshIndicator(
                  color: AppColors.brandEmerald,
                  onRefresh: _loadKatalog,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildHeroSummary(),
                            _buildPencarian(),
                            const SizedBox(height: 12),
                            _buildChipKategori(),
                            if (_kategoriAktif.toLowerCase().contains('b3') ||
                                _kategoriAktif.toLowerCase().contains('berbahaya'))
                              _buildHazardousBanner(),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                      ..._buildIsi(reduceMotion),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: EcoBottomNavBar(
        currentIndex: 1,
        onTap: _onNavTap,
        onScanTap: () {
          if (_isPengurus) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
            );
          } else {
            EcoScanModal.show(context);
          }
        },
      ),
    );
  }

  /// Hero band Gradasi Hijau
  Widget _buildHeroSummary() {
    final total = _items.length;
    final aktif = _items.where((i) => i.status == 'aktif').length;
    final nonaktif = total - aktif;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(22),
      ),
      child: _isPengurus
          ? Row(
              children: [
                Expanded(
                  child: _heroStatItem(
                    label: 'Total Jenis',
                    value: '$total',
                    valueColor: Colors.white,
                  ),
                ),
                Container(width: 1, height: 34, color: Colors.white24),
                Expanded(
                  child: _heroStatItem(
                    label: 'Status Aktif',
                    value: '$aktif',
                    valueColor: AppColors.accentLight,
                  ),
                ),
                Container(width: 1, height: 34, color: Colors.white24),
                Expanded(
                  child: _heroStatItem(
                    label: 'Nonaktif',
                    value: '$nonaktif',
                    valueColor: nonaktif > 0
                        ? AppColors.goldLightTint
                        : Colors.white70,
                  ),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daftar Harga Posko',
                        style: AppTypography.caption(
                          color: Colors.white.withValues(alpha: 0.82),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$aktif Jenis Terpilah',
                        style: AppTypography.h2(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                        Flexible(
                          child: Text(
                            'Harga Posko',
                            style: AppTypography.caption(
                              color: AppColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _heroStatItem({
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: AppTypography.h2(color: valueColor),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTypography.caption(
            color: Colors.white.withValues(alpha: 0.8),
          ).copyWith(fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildHazardousBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.error,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Peringatan Zat Berbahaya (B3): Aki bekas mengandung timbal & asam sulfat. Jangan dibongkar, pisahkan dari sampah rumah tangga, dan serahkan dalam kondisi utuh.',
              style: AppTypography.caption(color: const Color(0xFF991B1B))
                  .copyWith(fontWeight: FontWeight.w600, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPencarian() {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _keyword = value),
              style: AppTypography.formInput(),
              decoration: InputDecoration(
                hintText: 'Cari jenis atau kode sampah (misal: Kardus, P1)...',
                hintStyle: AppTypography.caption(color: AppColors.textHint),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
                suffixIcon: _keyword.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _keyword = '');
                        },
                      ),
                filled: true,
                fillColor: Colors.white,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 13),
                enabledBorder: border(AppColors.borderLight),
                focusedBorder: border(AppColors.brandEmerald),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.borderLight),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _bukaFilter,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.tune_rounded, color: AppColors.textPrimary, size: 20),
                    if (_urutan != _Urutan.bawaan)
                      Positioned(
                        top: 9,
                        right: 9,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.brandEmerald,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChipKategori() {
    final kategori = _daftarKategori;
    return SizedBox(
      height: 40,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: kategori.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final nama = kategori[index];
          final count = _countKategori(nama);
          final aktif = nama == _kategoriAktif;
          final isB3Chip = nama.toLowerCase().contains('b3') ||
              nama.toLowerCase().contains('berbahaya');
          final activeBg = isB3Chip ? AppColors.error : AppColors.houseGreen;

          return ChoiceChip(
            label: Text(count > 0 ? '$nama ($count)' : nama),
            selected: aktif,
            selectedColor: activeBg,
            backgroundColor: Colors.white,
            labelStyle: AppTypography.caption(
              color: aktif
                  ? Colors.white
                  : (isB3Chip ? AppColors.error : AppColors.textPrimary),
            ).copyWith(fontWeight: aktif ? FontWeight.w700 : FontWeight.w600),
            side: BorderSide(
              color: aktif
                  ? activeBg
                  : (isB3Chip ? const Color(0xFFFCA5A5) : AppColors.line),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(50),
            ),
            onSelected: (_) {
              HapticFeedback.selectionClick();
              setState(() => _kategoriAktif = nama);
            },
          );
        },
      ),
    );
  }

  List<Widget> _buildIsi(bool reduceMotion) {
    if (_isLoading) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: CircularProgressIndicator(color: AppColors.accentGreen),
          ),
        ),
      ];
    }

    if (_errorMessage != null) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildPesan(
            icon: Icons.wifi_off_rounded,
            judul: 'Gagal memuat katalog',
            keterangan: _errorMessage!,
            tombolUlang: true,
          ),
        ),
      ];
    }

    final items = _itemsTampil;
    if (items.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _buildPesan(
            illustration: _items.isEmpty ? 'no-data_ig65' : 'file-search_cbur',
            icon: Icons.search_off_rounded,
            judul: _items.isEmpty
                ? 'Katalog masih kosong'
                : 'Jenis sampah tidak ditemukan',
            keterangan: _items.isEmpty
                ? 'Belum ada data harga sampah di posko.'
                : 'Coba kata kunci atau filter kategori lain.',
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, _isPengurus ? 88 : 24),
        sliver: SliverList.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) => RepaintBoundary(
            key: ValueKey(items[index].id),
            child: AnimatedOpacity(
              opacity: 1.0,
              duration: reduceMotion ? Duration.zero : _kAnimBase,
              curve: _kAnimCurve,
              child: _buildKartu(items[index]),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildKartu(KatalogItem item) {
    final isNonaktif = item.status == 'nonaktif';
    final isBerbahaya = _isBerbahaya(item);
    final kodeColor = _kodeColor(item);

    return Container(
      decoration: BoxDecoration(
        color: isNonaktif
            ? const Color(0xFFF9F9F8)
            : (isBerbahaya ? const Color(0xFFFFFBFB) : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isBerbahaya
              ? const Color(0xFFFCA5A5)
              : (isNonaktif ? const Color(0xFFE5E5E2) : AppColors.line),
          width: 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _isPengurus ? () => _editKategoriModal(item) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildGambar(item, kodeColor, isBerbahaya),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (item.kode.isNotEmpty) ...[
                            Text(
                              item.kode,
                              style: AppTypography.caption(color: kodeColor)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              item.nama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyMedium(
                                color: isNonaktif
                                    ? AppColors.textMuted
                                    : AppColors.textPrimary,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (isBerbahaya)
                            Container(
                              margin: const EdgeInsets.only(left: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    size: 11,
                                    color: AppColors.error,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'B3 Bahaya',
                                    style: AppTypography.caption(
                                      color: AppColors.error,
                                    ).copyWith(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (isNonaktif)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                'Nonaktif',
                                style: AppTypography.caption(
                                  color: AppColors.textMuted,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.deskripsi.isNotEmpty
                            ? item.deskripsi
                            : (item.jenis ?? 'Sampah daur ulang terpilah'),
                        maxLines: isBerbahaya ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption(
                          color: isBerbahaya
                              ? const Color(0xFF991B1B)
                              : AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            formatRupiah(item.harga),
                            style: AppTypography.bodyLarge(
                              color: isNonaktif
                                  ? AppColors.textMuted
                                  : (isBerbahaya
                                      ? AppColors.error
                                      : AppColors.accentGreen),
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '/ ${item.satuan}',
                            style: AppTypography.caption(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_isPengurus) ...[
                  const SizedBox(width: 4),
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
                      if (aksi == 'edit') {
                        _editKategoriModal(item);
                      } else if (aksi == 'toggle') {
                        _toggleStatus(item);
                      } else if (aksi == 'hapus') {
                        _hapusKategori(item);
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'edit',
                        height: 38,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: AppColors.textPrimary,
                            ),
                            const SizedBox(width: 10),
                            Text('Edit', style: AppTypography.bodySmall()),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        height: 38,
                        child: Row(
                          children: [
                            Icon(
                              isNonaktif
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 16,
                              color: isNonaktif
                                  ? AppColors.brandEmerald
                                  : AppColors.warningDark,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              isNonaktif ? 'Aktifkan' : 'Nonaktifkan',
                              style: AppTypography.bodySmall(
                                color: isNonaktif
                                    ? AppColors.brandEmerald
                                    : AppColors.warningDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(height: 1),
                      PopupMenuItem(
                        value: 'hapus',
                        height: 38,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: AppColors.figmaError,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Hapus',
                              style: AppTypography.bodySmall(
                                color: AppColors.figmaError,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGambar(KatalogItem item, Color kodeColor, bool isBerbahaya) {
    const double ukuran = 44;
    final placeholder = CircleAvatar(
      radius: ukuran / 2,
      backgroundColor: isBerbahaya
          ? const Color(0xFFFEE2E2)
          : kodeColor.withValues(alpha: 0.12),
      child: Icon(
        _kategoriIcon(item),
        color: kodeColor,
        size: 22,
      ),
    );

    if (item.gambarUrl == null || item.gambarUrl!.isEmpty) {
      return placeholder;
    }

    return ClipOval(
      child: Image.network(
        item.gambarUrl!,
        width: ukuran,
        height: ukuran,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }

  Widget _buildPesan({
    IconData? icon,
    String? illustration,
    required String judul,
    required String keterangan,
    bool tombolUlang = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (illustration != null)
              EcoIllustration(
                asset: illustration,
                size: 120,
                fallbackIcon: icon ?? Icons.image_outlined,
                fallbackColor: AppColors.textMuted,
              )
            else
              Icon(icon ?? Icons.image_outlined,
                  size: 52, color: AppColors.textMuted),
            const SizedBox(height: 12),
            Text(judul, style: AppTypography.h3(), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              keterangan,
              style: AppTypography.bodySmall(),
              textAlign: TextAlign.center,
            ),
            if (tombolUlang) ...[
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.brandEmerald,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
                onPressed: _loadKatalog,
                child: const Text('Coba Lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
