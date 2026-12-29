import 'package:flutter/material.dart';
import 'package:icons_d2/icons_d2.dart';
import '../theme/app_colors.dart';

/// Resolver ikon kategori sampah terpusat.
///
/// Menerima dua bentuk input:
/// 1. Nama icon Material dari backend (`WargaController::getCategoryIcon`)
///    mis. 'local_drink_outlined', 'compost'.
/// 2. Nama/keyword kategori langsung, mis. 'Gelas Cup Bening', 'Ember',
///    'Minyak Jelantah' — dipakai layar yang mengirim nama, bukan icon.
///
/// Daftar nama icon harus sinkron dengan backend — jika menambah icon baru
/// di `getCategoryIcon`, daftarkan juga di [_iconByName] di sini.
SolarIconData kategoriIconFor(String? raw) {
  final s = (raw ?? '').trim().toLowerCase();
  if (s.isEmpty) return SolarIcons.leafBold;

  // 1. Nama icon Material persis dari backend
  const byName = <String, SolarIconData>{
    'local_cafe_outlined': SolarIcons.cupBold,
    'circle_outlined': SolarIcons.circleDotBold,
    'local_drink_outlined': SolarIcons.bottleBold,
    'delete_sweep_outlined': SolarIcons.broomBold,
    'shopping_bag_outlined': SolarIcons.bagBold,
    'production_quantity_limits_outlined': SolarIcons.boxBold,
    'album_outlined': SolarIcons.albumBold,
    'local_bar_outlined': SolarIcons.bottleBold,
    'liquor_outlined': SolarIcons.bottleBold,
    'soup_kitchen': SolarIcons.chefHatBold,
    'hardware_outlined': SolarIcons.toolboxBold,
    'inventory_2_outlined': SolarIcons.boxBold,
    'menu_book_outlined': SolarIcons.bookBold,
    'newspaper_outlined': SolarIcons.documentTextBold,
    'article_outlined': SolarIcons.documentBold,
    'grid_on_outlined': SolarIcons.grid2x2Bold,
    'oil_barrel_outlined': SolarIcons.dropperBold,
    'battery_alert_outlined': SolarIcons.batteryLowBold,
    'warning_amber_rounded': SolarIcons.dangerTriangleBold,
    'compost': SolarIcons.leafBold,
    'water_drop_outlined': SolarIcons.waterdropBold,
    'recycling_rounded': SolarIcons.leafBold,
    'delete_outline_rounded': SolarIcons.trashBinTrashBold,
    'oil_barrel_rounded': SolarIcons.dropperBold,
  };
  final exact = byName[s];
  if (exact != null) return exact;

  // 2. Keyword nama kategori (urutan: spesifik → generik)
  if (s.contains('gelas')) return SolarIcons.cupBold;
  if (s.contains('tutup')) return SolarIcons.bottleBold;
  if (s.contains('botol')) return SolarIcons.bottleBold;
  if (s.contains('ember')) return SolarIcons.broomBold;
  if (s.contains('asoy') ||
      s.contains('kantong') ||
      s.contains('kresek')) {
    return SolarIcons.bagBold;
  }
  if (s.contains('hdpe')) return SolarIcons.boxBold;
  if (s.contains('kaset') || s.contains(' cd') || s.contains('cd ')) {
    return SolarIcons.albumBold;
  }
  if (s.contains('kaleng') || s.contains('alka')) {
    return SolarIcons.bottleBold;
  }
  if (s.contains('alum') || s.contains('panci') || s.contains('dapur')) {
    return SolarIcons.chefHatBold;
  }
  if (s.contains('besi')) return SolarIcons.toolboxBold;
  if (s.contains('kardus') || s.contains('dus')) {
    return SolarIcons.boxBold;
  }
  if (s.contains('buku')) return SolarIcons.bookBold;
  if (s.contains('koran')) return SolarIcons.documentTextBold;
  if (s.contains('hvs') ||
      s.contains('kertas') ||
      s.contains('majalah')) {
    return SolarIcons.documentBold;
  }
  if (s.contains('telur')) return SolarIcons.grid2x2Bold;
  if (s.contains('minyak') || s.contains('jelantah')) {
    return SolarIcons.dropperBold;
  }
  if (s.contains('aki')) return SolarIcons.batteryLowBold;
  if (s.contains('berbahaya') || s.contains('b3')) {
    return SolarIcons.dangerTriangleBold;
  }
  if (s.contains('plastik')) return SolarIcons.bagBold;
  if (s.contains('logam')) return SolarIcons.toolboxBold;
  return SolarIcons.leafBold;
}

/// Warna identitas material — disamakan dengan katalog (`_kodeColor`):
/// B3/Berbahaya → merah, Plastik → cyan, Logam → amber, Kertas → emerald,
/// Minyak → ochre. `jenis`/`kode` opsional; jika tidak ada, jenis
/// diinferensikan dari keyword nama kategori.
Color kategoriColorFor({String? name, String? jenis, String? kode}) {
  final n = (name ?? '').toLowerCase();
  final j = (jenis ?? '').toLowerCase();

  final isBerbahaya = j.contains('b3') ||
      j.contains('berbahaya') ||
      n.contains('aki') ||
      n.contains('baterai');
  if (isBerbahaya) return AppColors.error;

  final prefix = (kode == null || kode.isEmpty)
      ? ''
      : kode[0].toUpperCase();

  final isPlastik = j.contains('plastik') ||
      prefix == 'P' ||
      _containsAny(n, const [
        'plastik', 'gelas', 'botol', 'cup', 'ember', 'tutup',
        'asoy', 'kantong', 'kresek', 'hdpe', 'kaset',
      ]);
  if (isPlastik) return const Color(0xFF0284C7); // Ocean Cyan

  final isLogam = j.contains('logam') ||
      prefix == 'C' ||
      _containsAny(n, const [
        'kaleng', 'alka', 'alum', 'besi', 'panci', 'dapur',
      ]);
  if (isLogam) return const Color(0xFFD97706); // Warm Amber

  final isKertas = j.contains('kertas') ||
      prefix == 'K' ||
      _containsAny(n, const [
        'kardus', 'kertas', 'hvs', 'koran', 'buku', 'majalah', 'telur', 'dus',
      ]);
  if (isKertas) return AppColors.accentGreen;

  final isMinyak = j.contains('minyak') ||
      prefix == 'M' ||
      _containsAny(n, const ['minyak', 'jelantah']);
  if (isMinyak) return const Color(0xFFCA8A04); // Golden Ochre

  return AppColors.textSecondary;
}

bool _containsAny(String s, List<String> keywords) {
  for (final k in keywords) {
    if (s.contains(k)) return true;
  }
  return false;
}
