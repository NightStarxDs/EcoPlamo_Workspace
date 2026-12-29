import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import 'package:flutter/services.dart';
import '../../services/pengurus_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../utils/format_rupiah.dart';
import '../../widgets/eco_action_pair.dart';
import '../../widgets/eco_illustration.dart';
import '../../widgets/eco_load_more.dart';
import '../../widgets/eco_snackbar.dart';
import 'pengaturan_pencairan_sheet.dart';

/// ──────────────────────────────────────────────────────────────────────────
///  Layar Kelola Pencairan Saldo – Pengurus RT/RW
///  Menampilkan daftar pengajuan pencairan warga dan aksi setujui/tolak
/// ──────────────────────────────────────────────────────────────────────────
class KelolaPencairanScreen extends StatefulWidget {
  const KelolaPencairanScreen({super.key});

  @override
  State<KelolaPencairanScreen> createState() => _KelolaPencairanScreenState();
}

/// State paginasi per tab status — tiap tab punya halaman & daftar sendiri.
class _TabPage {
  final List<Map<String, dynamic>> items = [];
  int page = 0;
  bool hasMore = false;
  bool loading = false;
  bool loadingMore = false;
  bool loaded = false;
}

class _KelolaPencairanScreenState extends State<KelolaPencairanScreen>
    with SingleTickerProviderStateMixin {
  final PengurusService _api = PengurusService();
  late final TabController _tabCtrl;

  static const _statuses = ['menunggu', 'disetujui', 'ditolak'];
  static const _perPage = 20;

  static String _tabLabel(String status) => switch (status) {
        'menunggu' => 'Menunggu',
        'disetujui' => 'Disetujui',
        _ => 'Ditolak',
      };

  final Map<String, _TabPage> _tabs = {
    for (final s in _statuses) s: _TabPage(),
  };
  // null = belum diketahui (backend lama) → label pakai jumlah item ter-load.
  final Map<String, int?> _counts = {
    'menunggu': null,
    'disetujui': null,
    'ditolak': null,
  };
  final Set<int> _processingIds = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging) _loadTab(_statuses[_tabCtrl.index]);
    });
    _loadTab('menunggu');
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTab(String status, {bool append = false}) async {
    final tab = _tabs[status]!;
    if (append) {
      if (tab.loadingMore || !tab.hasMore) return;
      tab.loadingMore = true;
    } else {
      tab.loading = true;
      tab.page = 0;
    }
    setState(() {});

    final res = await _api.getPencairanList(
      status: status,
      page: tab.page + 1,
      perPage: _perPage,
    );
    if (!mounted) return;
    setState(() {
      tab.loading = false;
      tab.loadingMore = false;
      final items = (res['items'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (append) {
        tab.items.addAll(items);
      } else {
        tab.items
          ..clear()
          ..addAll(items);
      }
      tab.page += 1;
      tab.hasMore = res['hasMore'] == true;
      tab.loaded = true;
      final counts = res['counts'] as Map?;
      if (counts != null && counts.isNotEmpty) {
        for (final s in _statuses) {
          _counts[s] = (counts[s] as num?)?.toInt();
        }
      } else {
        _counts[status] = tab.items.length;
      }
    });
  }

  Future<void> _validasi(Map<String, dynamic> pencairan, String aksi) async {
    final id = pencairan['id_pencairan'] as int;
    final nama = pencairan['nama_warga']?.toString() ?? 'Warga';
    final nominal = (pencairan['nominal_pencairan'] as num?)?.toDouble() ?? 0;
    final label = aksi == 'setujui' ? 'Setujui' : 'Tolak';
    final color = aksi == 'setujui' ? AppColors.accentGreen : AppColors.error;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SolarIcon(
                aksi == 'setujui'
                    ? SolarIcons.checkCircleBold
                    : SolarIcons.closeCircleBold,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Text('$label Pencairan', style: AppTypography.h3()),
          ],
        ),
        content: RichText(
          text: TextSpan(
            style: AppTypography.bodyMedium(),
            children: [
              TextSpan(
                  text: aksi == 'setujui'
                      ? 'Setujui pencairan sebesar '
                      : 'Tolak pengajuan pencairan sebesar '),
              TextSpan(
                  text: _fmtRp(nominal),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.accentGreen)),
              const TextSpan(text: ' oleh '),
              TextSpan(
                  text: nama,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: '?'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal',
                style: AppTypography.button(color: AppColors.textSecondary)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(label),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _processingIds.add(id));
    HapticFeedback.mediumImpact();

    final result =
        await _api.validasiPencairan(idPencairan: id, aksi: aksi);

    if (!mounted) return;
    setState(() => _processingIds.remove(id));

    showEcoSnack(
      context,
      result['message']?.toString() ?? 'Selesai.',
      kind: result['success'] == true
          ? EcoSnackKind.success
          : EcoSnackKind.error,
    );

    if (result['success'] == true) {
      await _loadTab(_statuses[_tabCtrl.index]);
    }
  }

  String _fmtRp(double v) => formatRupiah(v);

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
        title: Text('Kelola Pencairan', style: AppTypography.h2(color: Colors.white)),
        systemOverlayStyle: SystemUiOverlayStyle.light,
        actions: [
          IconButton(
            icon: const SolarIcon(SolarIcons.tuningSquareBold),
            tooltip: 'Aturan & Batas Pencairan',
            onPressed: () async {
              final msg = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => PengaturanPencairanSheet(authService: _api),
              );
              if (msg != null && mounted) {
                showEcoSnack(context, msg, kind: EcoSnackKind.success);
                _loadTab(_statuses[_tabCtrl.index]);
              }
            },
          ),
          IconButton(
            icon: const SolarIcon(SolarIcons.refreshBold),
            tooltip: 'Muat ulang',
            onPressed: () => _loadTab(_statuses[_tabCtrl.index]),
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.6),
          labelStyle: AppTypography.caption().copyWith(fontWeight: FontWeight.w700),
          tabs: [
            for (final s in _statuses)
              Tab(
                text:
                    '${_tabLabel(s)} (${_counts[s] ?? _tabs[s]!.items.length})',
              ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          for (final s in _statuses)
            _buildList(_tabs[s]!, status: s, showActions: s == 'menunggu'),
        ],
      ),
    );
  }

  Widget _buildList(_TabPage tab, {required String status, required bool showActions}) {
    if (tab.loading && tab.items.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accentGreen),
      );
    }
    if (tab.items.isEmpty) {
      return EcoEmptyState(
        illustration: showActions ? 'pending-approval_6cdu' : 'no-data_ig65',
        title: 'Tidak Ada Data',
        message: showActions
            ? 'Semua pengajuan telah diproses.'
            : 'Belum ada riwayat.',
        illustrationSize: 110,
      );
    }

    return RefreshIndicator(
      color: AppColors.accentGreen,
      onRefresh: () => _loadTab(status),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: tab.items.length + (tab.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          if (i >= tab.items.length) {
            return EcoLoadMoreButton(
              isLoading: tab.loadingMore,
              onPressed: () => _loadTab(status, append: true),
            );
          }
          return _pencairanCard(tab.items[i], showActions: showActions);
        },
      ),
    );
  }

  Widget _pencairanCard(Map<String, dynamic> p, {required bool showActions}) {
    final id = p['id_pencairan'] as int;
    final nama = p['nama_warga']?.toString() ?? 'Warga';
    final alamat = p['alamat']?.toString() ?? '-';
    final tipeHunian = p['tipe_hunian']?.toString() ?? '-';
    final nomorPintu = p['nomor_pintu']?.toString() ?? '-';
    final wa = p['no_whatsapp']?.toString() ?? '-';
    final nominal = (p['nominal_pencairan'] as num?)?.toDouble() ?? 0;
    final status = p['status']?.toString() ?? '-';
    final tgl = p['tanggal_pengajuan']?.toString() ?? '-';
    final isProcessing = _processingIds.contains(id);

    Color statusColor;
    SolarIconData statusIcon;
    switch (status) {
      case 'disetujui':
        statusColor = AppColors.accentGreen;
        statusIcon = SolarIcons.checkCircleBold;
        break;
      case 'ditolak':
        statusColor = AppColors.error;
        statusIcon = SolarIcons.closeCircleBold;
        break;
      default:
        statusColor = AppColors.warningDark;
        statusIcon = SolarIcons.hourglassBold;
    }

    return Container(
      padding: const EdgeInsets.all(20),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52, height: 52,
                decoration: BoxDecoration(
                  color: AppColors.mintWash,
                  borderRadius: BorderRadius.circular(16),
                ),
                child:
                    const SolarIcon(SolarIcons.userBold, color: AppColors.accentGreen, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nama,
                        style: AppTypography.bodyMedium()
                            .copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.mintWash,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tipeHunian,
                            style: AppTypography.caption(
                              color: AppColors.accentGreen,
                            ).copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 10,
                            ),
                          ),
                        ),
                        if (nomorPintu != '-') ...[
                          const SizedBox(width: 6),
                          Text(
                            'No. $nomorPintu',
                            style: AppTypography.caption(
                              color: AppColors.textSecondary,
                            ).copyWith(fontWeight: FontWeight.w500),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(alamat, style: AppTypography.caption(color: AppColors.textSecondary)),
                    Text(wa,
                        style: AppTypography.caption(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SolarIcon(statusIcon, color: statusColor, size: 22),
                  const SizedBox(height: 4),
                  Text(status.toUpperCase(),
                      style: AppTypography.caption(color: statusColor)
                          .copyWith(fontWeight: FontWeight.w700, fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.canvasWarm,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nominal Pencairan', style: AppTypography.caption(color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(_fmtRp(nominal),
                        style: AppTypography.h3(color: AppColors.accentGreen)),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Tanggal Pengajuan', style: AppTypography.caption(color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(tgl,
                        style: AppTypography.caption(color: AppColors.textPrimary)
                            .copyWith(fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
            ),
          ),
          if (showActions) ...[
            const SizedBox(height: 16),
            EcoActionPair(
              isProcessing: isProcessing,
              onReject: () => _validasi(p, 'tolak'),
              onApprove: () => _validasi(p, 'setujui'),
            ),
          ],
          if (!showActions && p['validasi_oleh'] != null) ...[
            const SizedBox(height: 12),
            Text(
              'Divalidasi oleh: ${p['validasi_oleh']} · ${p['tanggal_validasi'] ?? '-'}',
              style: AppTypography.caption(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
