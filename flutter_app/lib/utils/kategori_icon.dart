import 'package:flutter/material.dart';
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
IconData kategoriIconFor(String? raw) {
  final s = (raw ?? '').trim().toLowerCase();
  if (s.isEmpty) return Icons.compost;

  // 1. Nama icon Material persis dari backend
  const byName = <String, IconData>{
    'local_cafe_outlined': Icons.local_cafe_outlined,
    'circle_outlined': Icons.circle_outlined,
    'local_drink_outlined': Icons.local_drink_outlined,
    'delete_sweep_outlined': Icons.delete_sweep_outlined,
    'shopping_bag_outlined': Icons.shopping_bag_outlined,
    'production_quantity_limits_outlined':
        Icons.production_quantity_limits_outlined,
    'album_outlined': Icons.album_outlined,
    'local_bar_outlined': Icons.local_bar_outlined,
    'liquor_outlined': Icons.liquor_outlined,
    'soup_kitchen': Icons.soup_kitchen,
    'hardware_outlined': Icons.hardware_outlined,
    'inventory_2_outlined': Icons.inventory_2_outlined,
    'menu_book_outlined': Icons.menu_book_outlined,
    'newspaper_outlined': Icons.newspaper_outlined,
    'article_outlined': Icons.article_outlined,
    'grid_on_outlined': Icons.grid_on_outlined,
    'oil_barrel_outlined': Icons.oil_barrel_outlined,
    'battery_alert_outlined': Icons.battery_alert_outlined,
    'warning_amber_rounded': Icons.warning_amber_rounded,
    'compost': Icons.compost,
    'water_drop_outlined': Icons.water_drop_outlined,
    'recycling_rounded': Icons.recycling_rounded,
    'delete_outline_rounded': Icons.delete_outline_rounded,
    'oil_barrel_rounded': Icons.oil_barrel_rounded,
  };
  final exact = byName[s];
  if (exact != null) return exact;

  // 2. Keyword nama kategori (urutan: spesifik → generik)
  if (s.contains('gelas')) return Icons.local_cafe_outlined;
  if (s.contains('tutup')) return Icons.local_drink_outlined;
  if (s.contains('botol')) return Icons.local_drink_outlined;
  if (s.contains('ember')) return Icons.delete_sweep_outlined;
  if (s.contains('asoy') ||
      s.contains('kantong') ||
      s.contains('kresek')) {
    return Icons.shopping_bag_outlined;
  }
  if (s.contains('hdpe')) return Icons.production_quantity_limits_outlined;
  if (s.contains('kaset') || s.contains(' cd') || s.contains('cd ')) {
    return Icons.album_outlined;
  }
  if (s.contains('kaleng') || s.contains('alka')) {
    return Icons.local_bar_outlined;
  }
  if (s.contains('alum') || s.contains('panci') || s.contains('dapur')) {
    return Icons.soup_kitchen;
  }
  if (s.contains('besi')) return Icons.hardware_outlined;
  if (s.contains('kardus') || s.contains('dus')) {
    return Icons.inventory_2_outlined;
  }
  if (s.contains('buku')) return Icons.menu_book_outlined;
  if (s.contains('koran')) return Icons.newspaper_outlined;
  if (s.contains('hvs') ||
      s.contains('kertas') ||
      s.contains('majalah')) {
    return Icons.article_outlined;
  }
  if (s.contains('telur')) return Icons.grid_on_outlined;
  if (s.contains('minyak') || s.contains('jelantah')) {
    return Icons.oil_barrel_outlined;
  }
  if (s.contains('aki')) return Icons.battery_alert_outlined;
  if (s.contains('berbahaya') || s.contains('b3')) {
    return Icons.warning_amber_rounded;
  }
  if (s.contains('plastik')) return Icons.shopping_bag_outlined;
  if (s.contains('logam')) return Icons.hardware_outlined;
  return Icons.compost;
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
