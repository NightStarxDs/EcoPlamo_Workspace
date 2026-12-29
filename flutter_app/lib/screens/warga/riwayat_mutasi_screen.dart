import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/warga_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_load_more.dart';
import '../../widgets/eco_skeleton.dart';

/// ──────────────────────────────────────────────────────────────────────────
///  Layar Riwayat Mutasi Saldo (Buku Kas / Ledger Transaksi Warga)
///  Sesuai ERD: Menampilkan riwayat kredit (setoran) & debit (pencairan)
///  Dilengkapi dengan filtering: Semua, Setor Sampah, dan Tarik Tunai
/// ──────────────────────────────────────────────────────────────────────────
class RiwayatMutasiScreen extends StatefulWidget {
  const RiwayatMutasiScreen({super.key});

  @override
  State<RiwayatMutasiScreen> createState() => _RiwayatMutasiScreenState();
}

class _RiwayatMutasiScreenState extends State<RiwayatMutasiScreen>
    with SingleTickerProviderStateMixin {
  final WargaService _api = WargaService();
  final ScrollController _scrollController = ScrollController();
  late AnimationController _staggerController;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  static const int _perPage = 20;
  double _saldoSekarang = 0.0;
  double _totalMasuk = 0.0;
  double _totalKeluar = 0.0;
  Map<String, dynamic> _counts = {'semua': 0, 'kredit': 0, 'debit': 0};
  List<Map<String, dynamic>> _mutasiList = [];
  String _activeFilter = 'semua'; // 'semua' | 'kredit' | 'debit'

  /// Parameter `tipe` backend — 'semua' berarti tanpa filter.
  String? get _tipeParam =>
      _activeFilter == 'semua' ? null : _activeFilter;

  bool get _reduceMotion =>
      MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _staggerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _loadMutasi();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _staggerController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      if (_hasMore && !_isLoadingMore) {
        _loadMutasi(append: true);
      }
    }
  }

  Future<void> _loadMutasi({bool append = false}) async {
    if (append) {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    } else {
      setState(() {
        _isLoading = true;
        _page = 1;
      });
    }
    final res = await _api.getMutasiSaldoWarga(
      tipe: _tipeParam,
      page: append ? _page + 1 : 1,
      perPage: _perPage,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isLoadingMore = false;
      _saldoSekarang = (res['saldo_sekarang'] as num?)?.toDouble() ?? 0.0;
      _totalMasuk = (res['totalMasuk'] as num?)?.toDouble() ?? 0.0;
      _totalKeluar = (res['totalKeluar'] as num?)?.toDouble() ?? 0.0;
      final counts = res['counts'];
      if (counts is Map) {
        _counts = {
          'semua': (counts['semua'] as num?)?.toInt() ?? 0,
          'kredit': (counts['kredit'] as num?)?.toInt() ?? 0,
          'debit': (counts['debit'] as num?)?.toInt() ?? 0,
        };
      }
      final items = List<Map<String, dynamic>>.from(res['data'] ?? []);
      _mutasiList = append ? [..._mutasiList, ...items] : items;
      if (append) {
        _page++;
      } else {
        _page = 1;
        // Trigger stagger animation on full refresh
        if (!_reduceMotion) {
          _staggerController.reset();
          _staggerController.forward();
        }
      }
      _hasMore = res['hasMore'] == true;
    });
  }

  /// Filter tipe di client sebagai cadangan — backend baru sudah memfilter
  /// via param `tipe`, backend lama tetap berfungsi pada item ter-load.
  List<Map<String, dynamic>> get _filteredMutasiList {
    if (_activeFilter == 'semua') return _mutasiList;
    return _mutasiList.where((item) => item['tipe'] == _activeFilter).toList();
  }

  int get _countSetor => (_counts['kredit'] as num?)?.toInt() ?? 0;
  int get _countTarik => (_counts['debit'] as num?)?.toInt() ?? 0;
  int get _countSemua => (_counts['semua'] as num?)?.toInt() ?? _mutasiList.length;

  String _fmtRp(double v) => formatRupiah(v.abs());

  @override
  Widget build(BuildContext context) {
    final filteredList = _filteredMutasiList;

    return Scaffold(
  backgroundColor: AppColors.canvasWarm,
  appBar: AppBar(
    backgroundColor: Colors.transparent, 
    surfaceTintColor: Colors.white, 
    foregroundColor: Colors.black,
    scrolledUnderElevation: 0,
    title: Text('Riwayat Mutasi', style: AppTypography.h2(color: Colors.black)),
    systemOverlayStyle: SystemUiOverlayStyle.dark, // 4. Ubah ikon baterai/jam status bar jadi gelap
    actions: [
      IconButton(
        icon: const Icon(Icons.refresh_rounded),
        tooltip: 'Segarkan',
        onPressed: _loadMutasi,
      ),
    ],
  ),
      body: _isLoading
          ? ListView(
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: const [
                _SkeletonMutasiCard(),
                _SkeletonMutasiCard(),
                _SkeletonMutasiCard(),
                _SkeletonMutasiCard(),
              ],
            )
          : RefreshIndicator(
              color: AppColors.accentGreen,
              onRefresh: _loadMutasi,
              child: ListView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: const EdgeInsets.all(16),
                children: [
                  // Card Saldo Terkini & Ringkasan Perputaran
                  EcoReveal(child: _buildSaldoCard()),

                  const SizedBox(height: 20),

                  // Section Header & Filter Chips
                  EcoReveal(delayMs: 80, child: _buildFilterSection(filteredCount: filteredList.length)),

                  const SizedBox(height: 12),

                  // Konten List atau Empty State
                  if (_mutasiList.isEmpty)
                    _buildEmptyStateGlobal()
                  else if (filteredList.isEmpty)
                    _buildEmptyStateFiltered()
                  else ...[
                    for (int i = 0; i < filteredList.length; i++)
                      _buildMutasiCard(filteredList[i], i),
                    if (_hasMore || _isLoadingMore)
                      EcoInfiniteScrollLoader(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildSaldoCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.houseGreen.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Saldo Kamu Saat Ini',
                style: AppTypography.caption(color: Colors.white70),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.savings_outlined, size: 14, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      'Tabungan',
                      style: AppTypography.caption(color: Colors.white).copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _fmtRp(_saldoSekarang),
            style: AppTypography.displayBold(color: Colors.white),
          ),
          const SizedBox(height: 20),

          // Ringkasan Pergerakan
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 16,
                          color: AppColors.accentGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Masuk',
                              style: AppTypography.caption(color: Colors.white70).copyWith(fontSize: 11),
                            ),
                            Text(
                              '+${_fmtRp(_totalMasuk)}',
                              style: AppTypography.caption(color: Colors.white).copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 32, color: Colors.white24),
                const SizedBox(width: 14),
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.arrow_upward_rounded,
                          size: 16,
                          color: AppColors.error,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Keluar',
                              style: AppTypography.caption(color: Colors.white70).copyWith(fontSize: 11),
                            ),
                            Text(
                              '-${_fmtRp(_totalKeluar)}',
                              style: AppTypography.caption(color: Colors.white).copyWith(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection({required int filteredCount}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Riwayat Mutasi', style: AppTypography.h3()),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceCeramic,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                '$filteredCount transaksi',
                style: AppTypography.caption(color: AppColors.textSecondary).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Filter Tabs / Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildFilterChip(
                id: 'semua',
                label: 'Semua',
                count: _countSemua,
                icon: Icons.receipt_long_rounded,
              ),
              const SizedBox(width: 8),
              _buildFilterChip(
                id: 'kredit',
                label: 'Setor Sampah',
                count: _countSetor,
                icon: Icons.arrow_downward_rounded,
                selectedColor: AppColors.accentGreen,
              ),
              const SizedBox(width: 10),
              _buildFilterChip(
                id: 'debit',
                label: 'Tarik Tunai',
                count: _countTarik,
                icon: Icons.arrow_upward_rounded,
                selectedColor: AppColors.error,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required String id,
    required String label,
    required int count,
    required IconData icon,
    Color? selectedColor,
  }) {
    final isSelected = _activeFilter == id;
    final themeColor = selectedColor ?? AppColors.accentGreen;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label, $count transaksi',
      child: Material(
        color: isSelected ? themeColor.withValues(alpha: 0.15) : AppColors.surface,
        borderRadius: BorderRadius.circular(25),
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            if (_activeFilter == id) return;
            setState(() => _activeFilter = id);
            _loadMutasi();
          },
          borderRadius: BorderRadius.circular(25),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              border: Border.all(
                color: isSelected ? themeColor : AppColors.borderLight,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? themeColor : AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: AppTypography.bodySmall().copyWith(
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? themeColor : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isSelected ? themeColor : AppColors.surfaceCeramic,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                      height: 1,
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

  Widget _buildEmptyStateGlobal() {
    return Container(
      padding: const EdgeInsets.all(40),
      alignment: Alignment.center,
      child: Column(
        children: [
          const EcoIllustration(
            asset: 'wallet_diag',
            size: 110,
            fallbackIcon: Icons.receipt_long_rounded,
          ),
          const SizedBox(height: 20),
          Text('Belum Ada Mutasi', style: AppTypography.h3()),
          const SizedBox(height: 8),
          Text(
            'Mutasi akan muncul setiap kamu menyetor sampah atau mencairkan saldo.',
            textAlign: TextAlign.center,
            style: AppTypography.caption(color: AppColors.textSecondary).copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateFiltered() {
    final isKredit = _activeFilter == 'kredit';
    final color = isKredit ? AppColors.accentGreen : AppColors.error;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isKredit ? Icons.delete_outline_rounded : Icons.account_balance_wallet_outlined,
              size: 36,
              color: color,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isKredit ? 'Belum Ada Setoran Sampah' : 'Belum Ada Tarik Tunai',
            style: AppTypography.h3(),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            isKredit
                ? 'Setoran sampah yang ditimbang pengurus posko akan tercatat di sini sebagai saldo masuk.'
                : 'Pencairan saldo tunai yang telah divalidasi akan tercatat di sini sebagai saldo keluar.',
            textAlign: TextAlign.center,
            style: AppTypography.caption(color: AppColors.textSecondary).copyWith(height: 1.5),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() => _activeFilter = 'semua');
              _loadMutasi();
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Tampilkan Semua Transaksi'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accentGreen,
              textStyle: AppTypography.bodySmall().copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMutasiCard(Map<String, dynamic> item, int index) {
    final isKredit = item['tipe'] == 'kredit';
    final nominal = (item['nominal'] as num?)?.toDouble() ?? 0.0;
    final saldoSetelah = (item['saldo_setelah'] as num?)?.toDouble() ?? 0.0;

    // Stagger animation
    final itemAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _staggerController,
        curve: Interval(
          (index * 0.08).clamp(0.0, 0.5),
          ((index * 0.08) + 0.4).clamp(0.4, 1.0),
          curve: Curves.easeOut,
        ),
      ),
    );
    final ket = item['keterangan']?.toString() ?? 'Transaksi Saldo';
    final tgl = item['tanggal']?.toString() ?? '-';
    final accentColor = isKredit ? AppColors.accentGreen : AppColors.error;

    final child = Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon Bulat
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isKredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              color: accentColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),

          // Deskripsi
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        isKredit ? 'MASUK' : 'KELUAR',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tgl,
                        style: AppTypography.caption(color: AppColors.textSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  ket,
                  style: AppTypography.bodyMedium().copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Saldo: ${_fmtRp(saldoSetelah)}',
                  style: AppTypography.caption(color: AppColors.textSecondary)
                      .copyWith(fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Nominal +/-
          Text(
            '${isKredit ? '+' : '-'}${_fmtRp(nominal)}',
            style: AppTypography.bodyMedium().copyWith(
              color: accentColor,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );

    if (_reduceMotion) {
      return child;
    }

    return AnimatedBuilder(
      animation: itemAnimation,
      builder: (context, _) {
        return FadeTransition(
          opacity: itemAnimation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.15),
              end: Offset.zero,
            ).animate(itemAnimation),
            child: child,
          ),
        );
      },
    );
  }
}

/// Skeleton kartu mutasi — meniru [_RiwayatMutasiScreenState._buildMutasiCard]:
/// icon box 48 + badge/tanggal + keterangan + nominal di kanan.
class _SkeletonMutasiCard extends StatelessWidget {
  const _SkeletonMutasiCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EcoSkeleton(
            width: 48,
            height: 48,
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
          SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    EcoSkeleton(
                      width: 64,
                      height: 22,
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                    ),
                    SizedBox(width: 8),
                    EcoSkeleton(height: 12, width: 90),
                  ],
                ),
                SizedBox(height: 10),
                EcoSkeleton(height: 14, width: double.infinity),
                SizedBox(height: 6),
                EcoSkeleton(height: 12, width: 140),
              ],
            ),
          ),
          SizedBox(width: 12),
          EcoSkeleton(height: 16, width: 90),
        ],
      ),
    );
  }
}
