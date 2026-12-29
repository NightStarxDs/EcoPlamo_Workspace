import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:icons_d2/icons_d2.dart';
import '../../services/masterdata_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/eco_snackbar.dart';

/// Halaman penuh untuk menerbitkan pengumuman posko (pengganti modal
/// "Tambah Info" — form berkategori, template, dan isi panjang lebih
/// nyaman dikerjakan di halaman tersendiri).
class BuatPengumumanScreen extends StatefulWidget {
  const BuatPengumumanScreen({super.key});

  @override
  State<BuatPengumumanScreen> createState() => _BuatPengumumanScreenState();
}

class _BuatPengumumanScreenState extends State<BuatPengumumanScreen> {
  final MasterdataService _masterdataService = MasterdataService();
  final TextEditingController _judulCtrl = TextEditingController();
  final TextEditingController _isiCtrl = TextEditingController();

  static const List<String> _kategoriList = [
    'Agenda',
    'Pengumuman',
    'Edukasi',
    'Aturan Kas',
  ];

  String _selectedKategori = 'Agenda';
  bool _isSending = false;

  @override
  void dispose() {
    _judulCtrl.dispose();
    _isiCtrl.dispose();
    super.dispose();
  }

  void _applyTemplate(String cat, String title, String content) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedKategori = cat;
      _judulCtrl.text = title;
      _isiCtrl.text = content;
    });
  }

  Future<void> _terbitkan() async {
    final judul = _judulCtrl.text.trim();
    final isi = _isiCtrl.text.trim();
    if (judul.isEmpty || isi.isEmpty) {
      showEcoSnack(
        context,
        'Judul dan isi pengumuman wajib diisi.',
        kind: EcoSnackKind.error,
      );
      return;
    }

    setState(() => _isSending = true);
    final res = await _masterdataService.buatPengumuman(
      judul: judul,
      isi: isi,
      kategori: _selectedKategori,
    );
    if (!mounted) return;
    setState(() => _isSending = false);

    showEcoSnack(
      context,
      res['message']?.toString() ?? 'Terkirim.',
      kind: res['success'] == true ? EcoSnackKind.success : EcoSnackKind.error,
    );
    if (res['success'] == true) {
      Navigator.pop(context, true);
    }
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
        systemOverlayStyle: SystemUiOverlayStyle.light,
        title: Text(
          'Terbitkan Pengumuman',
          style: AppTypography.h2(color: Colors.white),
        ),
      ),
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        children: [
          _buildKategoriSection(),
          const SizedBox(height: 20),
          _buildTemplateSection(),
          const SizedBox(height: 20),
          _buildFormCard(),
          const SizedBox(height: 24),
          _buildPublishButton(),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: AppTypography.caption(color: AppColors.textPrimary)
          .copyWith(fontWeight: FontWeight.w700),
    );
  }

  Widget _buildKategoriSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Pilih Kategori:'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _kategoriList.map((cat) {
            final isSel = _selectedKategori == cat;
            return InkWell(
              borderRadius: BorderRadius.circular(50),
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedKategori = cat);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                  color: isSel ? AppColors.accentGreen : Colors.white,
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color:
                        isSel ? AppColors.accentGreen : AppColors.borderLight,
                  ),
                ),
                child: Text(
                  cat,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                    color: isSel ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildTemplateSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Template Pintar Sekali Sentuh:'),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _quickTemplatePill(
              icon: SolarIcons.calendarBold,
              label: 'Jadwal Penimbangan',
              onTap: () => _applyTemplate(
                'Agenda',
                'Jadwal Penimbangan Sampah Rutin Hari Minggu',
                'Diberitahukan kepada seluruh warga bank sampah Eco Plamo:\nPenimbangan sampah rutin akan dilaksanakan pada hari Minggu jam 08.00 - 11.00 WIB bertempat di Posko RT.\n\nHarap pilah sampah kering (botol plastik, kardus, kaleng, jelantah) dari rumah dalam keadaan bersih agar proses penimbangan cepat dan tertib.',
              ),
            ),
            _quickTemplatePill(
              icon: SolarIcons.walletMoneyBold,
              label: 'Jadwal Kas',
              onTap: () => _applyTemplate(
                'Aturan Kas',
                'Jadwal & Aturan Pencairan Saldo Kas Posko',
                'Pemberitahuan pencairan kas tabungan sampah posko dibuka untuk periode bulan ini.\n\nKetentuan Pencairan:\n• Warga yang saldonya mencapai batas minimal dapat mengajukan klaim di aplikasi.\n• Terdapat kuota antrean dan batas maksimal pencairan per warga untuk menjaga likuiditas kas.\n• Pengambilan uang tunai dilayani di posko RT pada jam operasional.',
              ),
            ),
            _quickTemplatePill(
              icon: SolarIcons.lightbulbBold,
              label: 'Tips Pemilahan',
              onTap: () => _applyTemplate(
                'Edukasi',
                'Tips Pilah Sampah Plastik & Minyak Bernilai Jual Tinggi',
                'Bapak/Ibu warga Eco Plamo, botol plastik bening PET dan minyak jelantah memiliki harga beli tertinggi di posko kita!\n\nTips Cepat:\n1. Cuci dan keringkan botol sebelum disetor.\n2. Kumpulkan minyak jelantah dalam jeriken tertutup rapat.\n3. Lipat kardus rata agar mudah ditimbang.',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _quickTemplatePill({
    required SolarIconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: AppColors.borderLight),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SolarIcon(icon, size: 15, color: AppColors.accentGreen),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _judulCtrl,
            style:
                AppTypography.bodyMedium().copyWith(fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              labelText: 'Judul Informasi / Pengumuman',
              hintText: 'Contoh: Jadwal Penimbangan Rutin',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _isiCtrl,
            minLines: 8,
            maxLines: null,
            style: AppTypography.bodyMedium(),
            decoration: InputDecoration(
              labelText: 'Isi Informasi Pengumuman',
              hintText: 'Tuliskan rincian pengumuman untuk seluruh warga…',
              floatingLabelBehavior: FloatingLabelBehavior.always,
              alignLabelWithHint: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPublishButton() {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accentGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        ),
        onPressed: _isSending ? null : _terbitkan,
        child: _isSending
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text(
                'Terbitkan Pengumuman',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
      ),
    );
  }
}
