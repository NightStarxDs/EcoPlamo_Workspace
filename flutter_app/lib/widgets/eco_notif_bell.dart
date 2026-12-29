import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/icons_d2.dart';
import '../screens/info/info_detail_screen.dart';
import '../services/notifikasi_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'eco_illustration.dart';

/// Ikon lonceng notifikasi header yang terhubung ke [NotifikasiService.unreadCount].
/// Titik merah hanya tampil ketika ada notifikasi yang belum dibaca (`count > 0`).
class EcoNotifBell extends StatelessWidget {
  final VoidCallback? onTap;
  final double iconSize;

  const EcoNotifBell({
    super.key,
    this.onTap,
    this.iconSize = 25,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotifikasiService.unreadCount,
      builder: (context, count, _) {
        final hasUnread = count > 0;
        return IconButton(
          tooltip: hasUnread ? '$count Notifikasi belum dibaca' : 'Notifikasi',
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              SolarIcon(
                SolarIcons.bellBold,
                color: Colors.white,
                size: iconSize,
              ),
              if (hasUnread)
                Positioned(
                  right: -1,
                  top: -1,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            if (onTap != null) {
              onTap!();
            } else {
              showNotifikasiSheet(context);
            }
          },
        );
      },
    );
  }
}

/// Membuka bottom sheet riwayat notifikasi (Personal & Broadcast Umum).
Future<void> showNotifikasiSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _NotifikasiSheet(),
  );
}

class _NotifikasiSheet extends StatefulWidget {
  const _NotifikasiSheet();

  @override
  State<_NotifikasiSheet> createState() => _NotifikasiSheetState();
}

class _NotifikasiSheetState extends State<_NotifikasiSheet> {
  final NotifikasiService _service = NotifikasiService();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String _filter = 'Semua'; // Semua | Belum Dibaca | Personal | Broadcast

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final data = await _service.fetchNotifikasi();
    if (!mounted) return;
    setState(() {
      _items = data;
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _filteredItems {
    return _items.where((item) {
      final isRead = item['is_read'] == true;
      final tipe = item['tipe']?.toString() ?? 'personal';
      return switch (_filter) {
        'Belum Dibaca' => !isRead,
        'Personal' => tipe == 'personal',
        'Broadcast' => tipe == 'broadcast',
        _ => true,
      };
    }).toList();
  }

  String _formatKategoriInfo(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.contains('agenda')) return 'Agenda';
    if (lower.contains('edukasi')) return 'Edukasi';
    if (lower.contains('aturan')) return 'Aturan Kas';
    if (lower.contains('pengumuman')) return 'Pengumuman';
    if (lower.isEmpty) return 'Pengumuman';
    return lower[0].toUpperCase() + lower.substring(1);
  }

  void _openDetail(Map<String, dynamic> item) {
    _markOneRead(item);
    final nav = Navigator.of(context);
    final infoItem = <String, dynamic>{
      'judul': item['judul']?.toString() ?? 'Informasi Posko',
      'isi': item['pesan']?.toString() ?? '',
      'kategori': _formatKategoriInfo(item['kategori']?.toString() ?? ''),
      'tanggal': item['tanggal']?.toString() ?? 'Hari ini',
    };
    nav.pop();
    nav.push(
      MaterialPageRoute(builder: (_) => InfoDetailScreen(item: infoItem)),
    );
  }

  Future<void> _markOneRead(Map<String, dynamic> item) async {
    if (item['is_read'] == true) return;
    final id = (item['id_notifikasi'] as num?)?.toInt();
    if (id == null) return;
    HapticFeedback.selectionClick();
    setState(() => item['is_read'] = true);
    await _service.tandaiDibaca(id);
  }

  Future<void> _markAllRead() async {
    HapticFeedback.selectionClick();
    setState(() {
      for (final item in _items) {
        item['is_read'] = true;
      }
    });
    await _service.tandaiSemuaDibaca();
  }

  SolarIconData _kategoriIcon(String kategori) {
    final k = kategori.toLowerCase();
    if (k.contains('setoran')) return SolarIcons.refreshSquareBold;
    if (k.contains('pencairan') || k.contains('kas')) {
      return SolarIcons.card2Bold;
    }
    if (k.contains('verifikasi')) return SolarIcons.shieldUserBold;
    if (k.contains('aturan')) return SolarIcons.rulerBold;
    return SolarIcons.flagBold;
  }

  @override
  Widget build(BuildContext context) {
    final unreadTotal = _items.where((e) => e['is_read'] != true).length;
    final filtered = _filteredItems;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.canvasWarm,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Header House Green
              Container(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                decoration: const BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  children: [
                    const SolarIcon(
                      SolarIcons.bellBold,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pusat Notifikasi',
                            style: AppTypography.h3(color: Colors.white),
                          ),
                          Text(
                            unreadTotal > 0
                                ? '$unreadTotal pesan belum dibaca'
                                : 'Semua notifikasi sudah terbaca',
                            style: AppTypography.caption(
                              color: Colors.white.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (unreadTotal > 0)
                      TextButton(
                        onPressed: _markAllRead,
                        child: Text(
                          'Tandai semua',
                          style: AppTypography.caption(
                            color: AppColors.accentLight,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.pop(context),
                      icon: const SolarIcon(SolarIcons.closeBold, color: Colors.white),
                    ),
                  ],
                ),
              ),

              // Filter chips
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in const [
                        'Semua',
                        'Belum Dibaca',
                        'Personal',
                        'Broadcast',
                      ]) ...[
                        ChoiceChip(
                          label: Text(f),
                          selected: _filter == f,
                          selectedColor: AppColors.houseGreen,
                          backgroundColor: Colors.white,
                          labelStyle: AppTypography.caption(
                            color: _filter == f
                                ? Colors.white
                                : AppColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          side: BorderSide(
                            color: _filter == f
                                ? AppColors.houseGreen
                                : AppColors.line,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(50),
                          ),
                          onSelected: (_) {
                            HapticFeedback.selectionClick();
                            setState(() => _filter = f);
                          },
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),

              // List
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.accentGreen,
                        ),
                      )
                    : filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  EcoIllustration(
                                    asset: 'notifications_uvwd',
                                    size: 88,
                                    fallbackIcon:
                                        SolarIcons.bellOffBold,
                                    fallbackColor: AppColors.textMuted,
                                    semanticsLabel:
                                        'Belum ada notifikasi',
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Belum Ada Notifikasi',
                                    style: AppTypography.h3(),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Pemberitahuan transaksi dan pengumuman posko akan muncul di sini.',
                                    style: AppTypography.caption(),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            color: AppColors.accentGreen,
                            onRefresh: _load,
                            child: ListView.separated(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, idx) {
                                final item = filtered[idx];
                                final isRead = item['is_read'] == true;
                                final isBroadcast =
                                    item['tipe']?.toString() == 'broadcast';
                                final kategori =
                                    item['kategori']?.toString() ?? 'umum';

                                return RepaintBoundary(
                                  key: ValueKey(item['id_notifikasi'] ?? idx),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => _openDetail(item),
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: isRead
                                            ? Colors.white
                                            : AppColors.mintWash
                                                .withValues(alpha: 0.45),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: isRead
                                              ? AppColors.line
                                              : AppColors.accentGreen
                                                  .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            radius: 19,
                                            backgroundColor: isBroadcast
                                                ? AppColors.goldLightTint
                                                : AppColors.mintWash,
                                            child: SolarIcon(
                                              _kategoriIcon(kategori),
                                              size: 18,
                                              color: isBroadcast
                                                  ? AppColors.textPrimary
                                                  : AppColors.accentGreen,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Text(
                                                      isBroadcast
                                                          ? 'Broadcast Umum'
                                                          : 'Personal',
                                                      style:
                                                          AppTypography.caption(
                                                        color: isBroadcast
                                                            ? AppColors
                                                                .textSecondary
                                                            : AppColors
                                                                .accentGreen,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    const Spacer(),
                                                    Text(
                                                      item['tanggal']
                                                              ?.toString() ??
                                                          '',
                                                      style:
                                                          AppTypography.caption(
                                                        color:
                                                            AppColors.textMuted,
                                                      ),
                                                    ),
                                                    if (!isRead) ...[
                                                      const SizedBox(width: 6),
                                                      Container(
                                                        width: 8,
                                                        height: 8,
                                                        decoration:
                                                            const BoxDecoration(
                                                          color:
                                                              AppColors.error,
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  item['judul']?.toString() ??
                                                      '-',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style:
                                                      AppTypography.bodyMedium(
                                                    color:
                                                        AppColors.textPrimary,
                                                  ).copyWith(
                                                    fontWeight: isRead
                                                        ? FontWeight.w600
                                                        : FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  item['pesan']?.toString() ??
                                                      '',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTypography.caption(
                                                    color:
                                                        AppColors.textSecondary,
                                                  ).copyWith(height: 1.4),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
              ),
            ],
          ),
        );
      },
    );
  }
}
