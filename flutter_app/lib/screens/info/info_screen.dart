import 'dart:async';
import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../services/masterdata_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_bottom_nav.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_load_more.dart';
import '../../widgets/eco_notif_bell.dart';
import '../../widgets/eco_responsive_body.dart';
import '../../widgets/eco_scan_modal.dart';
import '../../widgets/eco_snackbar.dart';
import '../pengurus/catat_setoran_screen.dart';
import 'buat_pengumuman_screen.dart';
import 'info_detail_screen.dart';

/// Halaman Informasi & Pengumuman (Figma Halaman 9)
class InfoScreen extends StatefulWidget {
  const InfoScreen({super.key});

  @override
  State<InfoScreen> createState() => _InfoScreenState();
}

class _InfoScreenState extends State<InfoScreen> {
  final AuthService _authService = AuthService();
  final MasterdataService _masterdataService = MasterdataService();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  int _page = 1;
  int _total = 0;
  static const int _perPage = 20;
  Timer? _debounce;
  bool _isPengurus = false;
  bool _isDlh = false;
  String _activeCategory = 'Semua';
  String _searchQuery = '';

  final List<String> _categories = ['Semua', 'Agenda', 'Pengumuman', 'Edukasi', 'Aturan Kas'];

  @override
  void initState() {
    super.initState();
    _checkRoleAndFetch();
  }

  Future<void> _checkRoleAndFetch() async {
    final role = await _authService.getUserRole();
    if (mounted) {
      setState(() {
        _isPengurus = role == 'pengurus';
        _isDlh = role == 'dlh';
      });
    }
    await _fetchPengumuman();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _fetchPengumuman({bool append = false}) async {
    if (append) {
      if (_isLoadingMore || !_hasMore) return;
      setState(() => _isLoadingMore = true);
    } else {
      setState(() {
        _isLoading = true;
        _page = 1;
      });
    }
    final res = await _masterdataService.getPengumumanList(
      q: _searchQuery,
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
      _isLoading = false;
      _isLoadingMore = false;
    });
  }

  void _onSearchChanged(String val) {
    setState(() => _searchQuery = val);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _fetchPengumuman);
  }

  /// Filter kategori & pencarian di client sebagai cadangan — backend baru
  /// sudah mencari via param `q` di seluruh data, backend lama memfilter
  /// item yang ter-load.
  List<Map<String, dynamic>> get _filteredItems {
    final query = _searchQuery.toLowerCase();
    return _items.where((item) {
      final kategori = item['kategori'] as String? ?? 'Pengumuman';
      final judul = (item['judul'] as String? ?? '').toLowerCase();
      final isi = (item['isi'] as String? ?? '').toLowerCase();
      final matchesCategory =
          _activeCategory == 'Semua' || kategori == _activeCategory;
      final matchesSearch =
          query.isEmpty || judul.contains(query) || isi.contains(query);
      return matchesCategory && matchesSearch;
    }).toList();
  }

  void _onNavTap(int index) {
    HapticFeedback.selectionClick();
    if (index == 3) return; // Currently on Info

    if (index == 0) {
      Navigator.pushNamed(
        context,
        _isPengurus ? '/pengurus-dashboard' : '/warga-dashboard',
      );
    } else if (index == 1) {
      Navigator.pushNamed(context, '/katalog');
    } else if (index == 2) {
      if (_isPengurus) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CatatSetoranScreen()),
        );
      } else {
        EcoScanModal.show(context);
      }
    } else if (index == 4) {
      Navigator.pushNamed(context, '/profile');
    }
  }

  /// Aksi tombol tengah bottom nav — menyesuaikan role.
  void _onCenterTap() {
    HapticFeedback.mediumImpact();
    if (_isPengurus) {
      EcoScanModal.showScannerOnly(context);
    } else if (_isDlh) {
      EcoScanModal.show(context);
    } else {
      Navigator.pushNamed(context, '/warga/ajukan-setoran');
    }
  }

  String get _centerLabel =>
      _isPengurus ? 'Scan' : (_isDlh ? 'QR' : 'Ajukan');

  SolarIconData get _centerIcon => _isPengurus
      ? SolarIcons.qrCodeBold
      : (_isDlh ? SolarIcons.qrCodeBold : SolarIcons.leafBold);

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
              SolarIcon(SolarIcons.leafBold, color: Colors.white, size: 28),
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
              'Informasi Posko',
              style: AppTypography.caption(
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
      actions: [
        const EcoNotifBell(iconSize: 26),
      ],
    );
  }

  Future<void> _hapusPengumuman(dynamic id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengumuman?'),
        content: const Text(
          'Apakah Anda yakin ingin menghapus pengumuman ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final idInt = (id is int) ? id : int.tryParse(id.toString()) ?? 0;
    final res = await _masterdataService.hapusPengumuman(idInt);
    if (!mounted) return;
    showEcoSnack(
      context,
      res['message']?.toString() ?? '',
      kind: res['success'] == true ? EcoSnackKind.success : EcoSnackKind.error,
    );
    if (res['success'] == true) _fetchPengumuman();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvasWarm,
      appBar: _buildAppBar(),
      floatingActionButton: _isPengurus
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.accentGreen,
              foregroundColor: Colors.white,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(50),
              ),
              icon: SolarIcon(SolarIcons.addBold),
              label: const Text('Tambah Info'),
              onPressed: () async {
                final published = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const BuatPengumumanScreen(),
                  ),
                );
                if (published == true) _fetchPengumuman();
              },
            )
          : null,
      body: EcoResponsiveBody(
        currentIndex: 3,
        onTap: _onNavTap,
        onScanTap: _onCenterTap,
        centerLabel: _centerLabel,
        centerIcon: _centerIcon,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => _fetchPengumuman(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // Search Field
              SliverToBoxAdapter(
                child: EcoReveal(
                  child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        style: AppTypography.formInput(),
                        decoration: InputDecoration(
                          hintText: 'Cari agenda, pengumuman, atau tips...',
                          hintStyle: AppTypography.formHint(),
                          prefixIcon: SolarIcon(
                            SolarIcons.magnifierBold,
                            color: AppColors.textHint,
                            size: 22,
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: SolarIcon(
                                    SolarIcons.closeBold,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onSearchChanged('');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: AppColors.line),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(
                              color: AppColors.accentGreen,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 13,
                          ),
                        ),
                  ),
                  ),
                ),
              ),

              // Category Filter Chips
              SliverToBoxAdapter(
                child: EcoReveal(
                  delayMs: 60,
                  child: SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _categories.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final cat = _categories[index];
                      final isSelected = _activeCategory == cat;

                      return ChoiceChip(
                        label: Text(cat),
                        selected: isSelected,
                        onSelected: (val) {
                          HapticFeedback.lightImpact();
                          setState(() => _activeCategory = cat);
                        },
                        selectedColor: AppColors.houseGreen,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(50),
                          side: BorderSide(
                            color: isSelected
                                ? AppColors.houseGreen
                                : AppColors.line,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      );
                    },
                  ),
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 16)),

              // Featured Banner (Halaman 9 Highlight)
              if (_activeCategory == 'Semua' &&
                  _searchQuery.isEmpty &&
                  _items.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildFeaturedBanner(_items.first),
                  ),
                ),

              if (_activeCategory == 'Semua' &&
                  _searchQuery.isEmpty &&
                  _items.isNotEmpty)
                const SliverToBoxAdapter(child: SizedBox(height: 20)),

              // List Title
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Daftar Kabar Posko',
                        style: AppTypography.sectionTitle(),
                      ),
                      Text(
                        _activeCategory == 'Semua'
                            ? '$_total Informasi'
                            : '${_filteredItems.length} Informasi',
                        style: AppTypography.caption(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 8)),

              // Announcements List
              if (_isLoading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                )
              else if (_filteredItems.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(
                      children: [
                        const EcoIllustration(
                          asset: 'search-engines_k649',
                          size: 110,
                          fallbackIcon: SolarIcons.magnifierBold,
                        ),
                        const SizedBox(height: 12),
                        Text('Tidak Ada Informasi', style: AppTypography.h3()),
                        const SizedBox(height: 4),
                        Text(
                          'Belum ada agenda atau pengumuman yang sesuai dengan pencarian Anda.',
                          style: AppTypography.bodySmall(
                            color: AppColors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      if (index >= _filteredItems.length) {
                        return EcoLoadMoreButton(
                          isLoading: _isLoadingMore,
                          onPressed: () => _fetchPengumuman(append: true),
                        );
                      }
                      final item = _filteredItems[index];
                      return RepaintBoundary(
                        key: ValueKey(item['id'] ?? index),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildInfoCard(item),
                        ),
                      );
                    },
                        childCount: _filteredItems.length +
                            (_hasMore ? 1 : 0)),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: EcoBottomNavBar(
        currentIndex: 3,
        onTap: _onNavTap,
        onScanTap: _onCenterTap,
        centerLabel: _centerLabel,
        centerIcon: _centerIcon,
      ),
    );
  }

  Widget _buildFeaturedBanner(Map<String, dynamic> item) {
    final judul = item['judul'] as String? ?? 'Agenda Posko';
    final isi = item['isi'] as String? ?? '';
    final tanggal = item['tanggal'] as String? ?? '';

    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => InfoDetailScreen(item: item)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.goldLightTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Paling Baru',
                        style: AppTypography.caption(
                          color: AppColors.textPrimary,
                        ).copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    SolarIcon(
                      SolarIcons.calendarBold,
                      size: 13,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      tanggal,
                      style: AppTypography.caption(
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  judul,
                  style: AppTypography.h3(
                    color: Colors.white,
                  ).copyWith(fontSize: 17),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  isi,
                  style: AppTypography.caption(
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'Baca Selengkapnya',
                      style: AppTypography.button(
                        color: const Color(0xFF5EE3A0),
                      ).copyWith(fontSize: 13),
                    ),
                    const SizedBox(width: 4),
                    SolarIcon(
                      SolarIcons.arrowRightBold,
                      size: 16,
                      color: const Color(0xFF5EE3A0),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(Map<String, dynamic> item) {
    final judul = item['judul'] as String? ?? 'Informasi';
    final isi = item['isi'] as String? ?? '';
    final kategori = item['kategori'] as String? ?? 'Pengumuman';
    final tanggal = item['tanggal'] as String? ?? '';

    Color badgeBg;
    Color badgeColor;
    SolarIconData icon;

    switch (kategori) {
      case 'Agenda':
        badgeBg = const Color(0xFFEFF6FF);
        badgeColor = const Color(0xFF1D4ED8);
        icon = SolarIcons.calendarBold;
        break;
      case 'Edukasi':
        badgeBg = const Color(0xFFECFDF5);
        badgeColor = const Color(0xFF047857);
        icon = SolarIcons.book2Bold;
        break;
      case 'Aturan Kas':
      case 'Aturan':
        badgeBg = const Color(0xFFFEF3C7);
        badgeColor = const Color(0xFFB45309);
        icon = SolarIcons.notesBold;
        break;
      default:
        badgeBg = AppColors.primaryLight;
        badgeColor = AppColors.primary;
        icon = SolarIcons.bellBold;
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => InfoDetailScreen(item: item)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: badgeBg,
                  child: SolarIcon(icon, color: badgeColor, size: 20),
                ),
                const SizedBox(width: 14),
                // Texts
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            kategori,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            tanggal,
                            style: AppTypography.caption(
                              color: AppColors.textMuted,
                            ),
                          ),
                          if (_isPengurus) ...[
                            const SizedBox(width: 6),
                            IconButton(
                              icon: SolarIcon(
                                SolarIcons.trashBinTrashBold,
                                color: AppColors.error,
                                size: 20,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Hapus Pengumuman',
                              onPressed: () => _hapusPengumuman(item['id']),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        judul,
                        style: AppTypography.bodyLarge().copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isi,
                        style: AppTypography.bodySmall(
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
