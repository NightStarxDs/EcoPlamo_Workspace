import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_client.dart';

/// Endpoint domain Pengurus: dashboard, verifikasi warga, setoran,
/// pencairan, laporan, dan pengaturan pencairan.
class PengurusService {
  static final PengurusService _instance = PengurusService._internal();
  factory PengurusService() => _instance;
  PengurusService._internal();

  final ApiClient _api = ApiClient();

  /// Ambil data dashboard pengurus (overview, aktivitas, statistik_kategori).
  Future<Map<String, dynamic>?> getPengurusDashboard() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/pengurus/dashboard'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['data'] as Map<String, dynamic>?;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── Verifikasi Warga ───────────────────────────────────────────────────────

  /// GET /api/pengurus/verifikasi-warga?status=&search=
  Future<Map<String, dynamic>> getDaftarVerifikasi({
    String status = 'menunggu',
    String search = '',
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final uri = Uri.parse('$baseUrl/pengurus/verifikasi-warga').replace(
        queryParameters: {
          'status': status,
          if (search.isNotEmpty) 'search': search,
        },
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'counts': data['counts'] ?? {},
          'data': (data['data'] as List<dynamic>)
              .map((e) => e as Map<String, dynamic>)
              .toList(),
        };
      }
      return {
        'success': false,
        'message': data['message'] ?? 'Gagal memuat data.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// POST /api/pengurus/verifikasi-warga/{id}/setujui
  Future<Map<String, dynamic>> setujuiWarga(
    int idPengguna, {
    double uangPendaftaran = 10000,
    String catatan = '',
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/verifikasi-warga/$idPengguna/setujui'),
            headers: headers,
            body: jsonEncode({
              'uang_pendaftaran': uangPendaftaran,
              if (catatan.isNotEmpty) 'catatan': catatan,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {
        'success': data['success'] == true,
        'message':
            data['message'] ??
            (data['success'] == true ? 'Berhasil.' : 'Gagal.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// POST /api/pengurus/verifikasi-warga/{id}/tolak
  Future<Map<String, dynamic>> tolakWarga(
    int idPengguna, {
    required String alasan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/verifikasi-warga/$idPengguna/tolak'),
            headers: headers,
            body: jsonEncode({'alasan': alasan}),
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return {
        'success': data['success'] == true,
        'message':
            data['message'] ??
            (data['success'] == true ? 'Berhasil.' : 'Gagal.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Setoran Sampah ─────────────────────────────────────────────────────────

  /// GET /api/pengurus/setoran — daftar pengajuan setoran warga untuk divalidasi
  Future<List<Map<String, dynamic>>> getPengurusSetoranList({
    String status = 'menunggu',
    String? q,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final query = <String, String>{'status': status};
      if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
      final uri = Uri.parse(
        '$baseUrl/pengurus/setoran',
      ).replace(queryParameters: query);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'] ?? data;
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  /// GET /api/pengurus/warga-list — daftar warga untuk catat setoran langsung.
  Future<List<Map<String, dynamic>>> getWargaList() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/pengurus/warga-list'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'];
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint('GetWargaList exception: $e');
      return [];
    }
  }

  /// POST /api/pengurus/setoran — catat setoran langsung (sudah "Disetujui",
  /// saldo warga langsung bertambah). Dipakai saat warga datang ke posko.
  Future<Map<String, dynamic>> catatSetoran({
    required int idWarga,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/setoran'),
            headers: headers,
            body: jsonEncode({
              'id_warga': idWarga,
              'items': items,
            }),
          )
          .timeout(const Duration(seconds: 12));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message': data['message'] ??
            (ok ? 'Setoran berhasil dicatat.' : 'Gagal mencatat setoran.'),
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// POST /api/pengurus/setoran/{id}/validasi — setujui atau tolak setoran warga
  Future<Map<String, dynamic>> validasiSetoran({
    required int idSetoran,
    required String aksi, // 'setujui' | 'tolak'
    String? catatan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/setoran/$idSetoran/validasi'),
            headers: headers,
            body: jsonEncode({
              'aksi': aksi,
              if (catatan != null && catatan.trim().isNotEmpty)
                'catatan': catatan.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Setoran berhasil diproses.' : 'Gagal memproses setoran.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Pencairan Saldo ─────────────────────────────────────────────────────────

  /// GET /api/pengurus/pencairan?status=&page=&per_page=
  /// Mengembalikan {'items': [...], 'hasMore': bool, 'counts': {...}}.
  Future<Map<String, dynamic>> getPencairanList({
    String? status,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final uri = Uri.parse('$baseUrl/pengurus/pencairan').replace(
        queryParameters: {
          if (status != null && status.isNotEmpty) 'status': status,
          'page': page.toString(),
          'per_page': perPage.toString(),
        },
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final meta = data['meta'] as Map<String, dynamic>?;
        return {
          'items': (data['data'] as List? ?? const [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
          'hasMore': meta?['has_more'] == true,
          'counts': data['counts'] ?? {},
        };
      }
      return {'items': <Map<String, dynamic>>[], 'hasMore': false, 'counts': {}};
    } catch (_) {
      return {'items': <Map<String, dynamic>>[], 'hasMore': false, 'counts': {}};
    }
  }

  /// POST /api/pencairan/{id}/validasi
  Future<Map<String, dynamic>> validasiPencairan({
    required int idPencairan,
    required String aksi, // 'setujui' | 'tolak'
    String? catatan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/pencairan/$idPencairan/validasi'),
            headers: headers,
            body: jsonEncode({
              'aksi': aksi,
              if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Pencairan diproses.' : 'Gagal memproses pencairan.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Pengaturan Pencairan ────────────────────────────────────────────────────

  /// GET /api/pengurus/pengaturan-pencairan
  Future<Map<String, dynamic>> getPengaturanPencairan() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(
            Uri.parse('$baseUrl/pengurus/pengaturan-pencairan'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return Map<String, dynamic>.from(data['data'] ?? data);
      }
      return {'target_minimal': 50000};
    } catch (_) {
      return {'target_minimal': 50000};
    }
  }

  /// POST /api/pengurus/pengaturan-pencairan
  Future<Map<String, dynamic>> simpanPengaturanPencairan({
    int? idPengaturan,
    required double targetMinimal,
    required String tanggalMulai,
    required String tanggalSelesai,
    double? maksimalPerWarga,
    int? kuotaWarga,
    double? maksimalTotalJadwal,
    String? catatanAturan,
    bool buatPengumumanOtomatis = false,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/pengaturan-pencairan'),
            headers: headers,
            body: jsonEncode({
              if (idPengaturan != null) 'id_pengaturan': idPengaturan,
              'target_minimal': targetMinimal,
              'tanggal_mulai': tanggalMulai,
              'tanggal_selesai': tanggalSelesai,
              if (maksimalPerWarga != null)
                'maksimal_per_warga': maksimalPerWarga,
              if (kuotaWarga != null) 'kuota_warga': kuotaWarga,
              if (maksimalTotalJadwal != null)
                'maksimal_total_jadwal': maksimalTotalJadwal,
              if (catatanAturan != null && catatanAturan.isNotEmpty)
                'catatan_aturan': catatanAturan,
              'buat_pengumuman_otomatis': buatPengumumanOtomatis,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok
                ? 'Pengaturan pencairan tersimpan.'
                : 'Gagal menyimpan pengaturan.'),
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Laporan ke DLH ──────────────────────────────────────────────────────────

  /// GET /api/pengurus/laporan?bulan=&tahun= (US-09)
  Future<Map<String, dynamic>?> getPengurusLaporan({
    required int bulan,
    required int tahun,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final uri = Uri.parse('$baseUrl/pengurus/laporan').replace(
        queryParameters: {'bulan': bulan.toString(), 'tahun': tahun.toString()},
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['data'] ?? data) as Map<String, dynamic>?;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// POST /api/pengurus/laporan/kirim (US-09) — kirim atau edit revisi laporan ke DLH
  Future<Map<String, dynamic>> kirimLaporanPengurus({
    required int bulan,
    required int tahun,
    double? totalVolumeKg,
    double? totalInsentifRp,
    String? catatan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/laporan/kirim'),
            headers: headers,
            body: jsonEncode({
              'bulan': bulan,
              'tahun': tahun,
              if (totalVolumeKg != null) 'total_volume_kg': totalVolumeKg,
              if (totalInsentifRp != null) 'total_insentif_rp': totalInsentifRp,
              if (catatan != null && catatan.trim().isNotEmpty)
                'catatan': catatan.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok
                ? 'Laporan berhasil dikirim ke DLH.'
                : 'Gagal mengirim laporan.'),
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// Membuat URL unduhan ekspor Pengurus ('excel' atau 'pdf')
  Future<String?> getPengurusExportUrl(
    String type, {
    required int bulan,
    required int tahun,
  }) => _api.getExportUrl('pengurus', type, bulan: bulan, tahun: tahun);
}
