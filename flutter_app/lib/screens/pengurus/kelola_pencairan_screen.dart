import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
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

class _KelolaPencairanScreenState extends State<KelolaPencairanScreen>
    with SingleTickerProviderStateMixin {
  final AuthService _api = AuthService();
  late final TabController _tabCtrl;

  List<Map<String, dynamic>> _menunggu = [];
  List<Map<String, dynamic>> _disetujui = [];
  List<Map<String, dynamic>> _ditolak = [];
  bool _isLoading = true;
  final Set<int> _processingIds = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final all = await _api.getPencairanList();
    if (!mounted) return;
    setState(() {
      _menunggu = all.where((p) => p['status'] == 'menunggu').toList();
      _disetujui = all.where((p) => p['status'] == 'disetujui').toList();
      _ditolak = all.where((p) => p['status'] == 'ditolak').toList();
      _isLoading = false;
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
              child: Icon(
                aksi == 'setujui'
                    ? Icons.check_circle_outline_rounded
                    : Icons.cancel_outlined,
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

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(result['message']?.toString() ?? 'Selesai.'),
        backgroundColor:
            result['success'] == true ? AppColors.accentGreen : AppColors.error,
      ),
    );

    if (result['success'] == true) {
      await _loadData();
    }
  }

  String _fmtRp(double v) {
    final s = v.toStringAsFixed(0);
    final parts = s.split('');
    final buf = StringBuffer();
    for (int i = 0; i < parts.length; i++) {
      if (i > 0 && (parts.length - i) % 3 == 0) buf.write('.');
      buf.write(parts[i]);
    }
    return 'Rp ${buf.toString()}';
  }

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
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Aturan & Batas Pencairan',
            onPressed: () async {
              final msg = await showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => PengaturanPencairanSheet(authService: _api),
              );
              if (msg != null && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(msg),
                    backgroundColor: AppColors.accentGreen,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                _loadData();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang',
            onPressed: _loadData,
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
            Tab(text: 'Menunggu (${_menunggu.length})'),
            Tab(text: 'Disetujui (${_disetujui.length})'),
            Tab(text: 'Ditolak (${_ditolak.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.accentGreen))
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildList(_menunggu, showActions: true),
                _buildList(_disetujui, showActions: false),
                _buildList(_ditolak, showActions: false),
              ],
            ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> list, {required bool showActions}) {
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: AppColors.mintWash,
                shape: BoxShape.circle,
              ),
              child: Icon(
                showActions
                    ? Icons.hourglass_empty_rounded
                    : Icons.history_rounded,
                size: 40,
                color: AppColors.accentGreen,
              ),
            ),
            const SizedBox(height: 20),
            Text('Tidak Ada Data', style: AppTypography.h3()),
            const SizedBox(height: 8),
            Text(
              showActions ? 'Semua pengajuan telah diproses.' : 'Belum ada riwayat.',
              style: AppTypography.caption(color: AppColors.textSecondary).copyWith(height: 1.5),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.accentGreen,
      onRefresh: _loadData,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => _pencairanCard(list[i], showActions: showActions),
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
    IconData statusIcon;
    switch (status) {
      case 'disetujui':
        statusColor = AppColors.accentGreen;
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'ditolak':
        statusColor = AppColors.error;
        statusIcon = Icons.cancel_rounded;
        break;
      default:
        statusColor = AppColors.warningDark;
        statusIcon = Icons.hourglass_top_rounded;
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
                    const Icon(Icons.person_rounded, color: AppColors.accentGreen, size: 28),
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
                  Icon(statusIcon, color: statusColor, size: 22),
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
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: isProcessing
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: AppColors.error),
                          )
                        : const Icon(Icons.close_rounded, size: 20),
                    label: const Text('Tolak'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error, width: 2),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28)),
                    ),
                    onPressed:
                        isProcessing ? null : () => _validasi(p, 'tolak'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: FilledButton.icon(
                    icon: isProcessing
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_rounded, size: 20),
                    label: const Text('Setujui'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accentGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(28)),
                    ),
                    onPressed:
                        isProcessing ? null : () => _validasi(p, 'setujui'),
                  ),
                ),
              ],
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
