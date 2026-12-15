/// Format payload QR warga Eco Plamo.
///
/// Dipakai konsisten oleh:
/// - Tiket registrasi (RegisterSuccessScreen)
/// - QR Code Saya (EcoScanModal)
/// - Layar menunggu verifikasi (WargaDashboard)
///
/// Format: `ECP|W|<id_pengguna>|<nomor_tiket>` — pipe-delimited agar mudah
/// di-parse oleh sisi pengurus tanpa regex rumit.
String buildWargaQrPayload({
  required String idPengguna,
  String? nomorTiket,
}) {
  final tiket = (nomorTiket == null || nomorTiket.isEmpty) ? '-' : nomorTiket;
  return 'ECP|W|$idPengguna|$tiket';
}
