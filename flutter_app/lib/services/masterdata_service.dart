import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_client.dart';

/// Endpoint data master: pengumuman dan CRUD kategori sampah (pengurus).
class MasterdataService {
  static final MasterdataService _instance = MasterdataService._internal();
  factory MasterdataService() => _instance;
  MasterdataService._internal();

  final ApiClient _api = ApiClient();

  // ── Pengumuman ─────────────────────────────────────────────────────────────

  /// GET /api/pengumuman?q=&page=&per_page=
  /// Mengembalikan {'items', 'hasMore', 'total'}.
  Future<Map<String, dynamic>> getPengumumanList({
    String? q,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final query = <String, String>{
        'page': '$page',
        'per_page': '$perPage',
      };
      if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
      final uri = Uri.parse('$baseUrl/pengumuman').replace(
        queryParameters: query,
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'];
        if (list is List) {
          final meta = data['meta'] as Map<String, dynamic>?;
          return {
            'items': list.map((e) => Map<String, dynamic>.from(e)).toList(),
            'hasMore': meta?['has_more'] == true,
            'total': (meta?['total'] as num?)?.toInt() ?? list.length,
          };
        }
      }
      return {'items': <Map<String, dynamic>>[], 'hasMore': false};
    } catch (_) {
      return {'items': <Map<String, dynamic>>[], 'hasMore': false};
    }
  }

  /// POST /api/pengurus/pengumuman
  Future<Map<String, dynamic>> buatPengumuman({
    required String judul,
    required String isi,
    String? kategori,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/pengumuman'),
            headers: headers,
            body: jsonEncode({
              'judul': judul,
              'isi': isi,
              if (kategori != null) 'kategori': kategori,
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
            (ok ? 'Pengumuman diterbitkan.' : 'Gagal menerbitkan pengumuman.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// DELETE /api/pengumuman/{id}
  Future<Map<String, dynamic>> hapusPengumuman(int id) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .delete(
            Uri.parse('$baseUrl/pengurus/pengumuman/$id'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Pengumuman dihapus.' : 'Gagal menghapus pengumuman.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Katalog Sampah (CRUD oleh Pengurus/DLH) ────────────────────────────────

  Future<Map<String, dynamic>> tambahKategoriSampah({
    required String nama,
    required double harga,
    String kode = '',
    String satuan = 'Kg',
    String jenis = '',
    String deskripsi = '',
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/katalog'),
            headers: headers,
            body: jsonEncode({
              'nama': nama,
              'harga': harga,
              if (kode.isNotEmpty) 'kode': kode,
              'satuan': satuan,
              if (jenis.isNotEmpty) 'jenis': jenis,
              if (deskripsi.isNotEmpty) 'deskripsi': deskripsi,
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
            (ok ? 'Kategori ditambahkan.' : 'Gagal menambahkan kategori.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  Future<Map<String, dynamic>> updateKategoriSampah({
    required int id,
    required String nama,
    required double harga,
    String kode = '',
    String satuan = 'Kg',
    String jenis = '',
    String deskripsi = '',
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .put(
            Uri.parse('$baseUrl/pengurus/katalog/$id'),
            headers: headers,
            body: jsonEncode({
              'nama': nama,
              'harga': harga,
              if (kode.isNotEmpty) 'kode': kode,
              'satuan': satuan,
              if (jenis.isNotEmpty) 'jenis': jenis,
              if (deskripsi.isNotEmpty) 'deskripsi': deskripsi,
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
            (ok ? 'Kategori diperbarui.' : 'Gagal memperbarui kategori.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  Future<Map<String, dynamic>> toggleStatusKategoriSampah(int id) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/katalog/$id/toggle-status'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Status diperbarui.' : 'Gagal mengubah status.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  Future<Map<String, dynamic>> hapusKategoriSampah(int id) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .delete(
            Uri.parse('$baseUrl/pengurus/katalog/$id'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Kategori dihapus.' : 'Gagal menghapus kategori.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// GET /api/katalog — daftar kategori sampah aktif untuk pilihan setor
  Future<List<Map<String, dynamic>>> getKatalogItems() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/katalog'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final list = data['data'] ?? data;
        if (list is List) {
          return list
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => (e['status'] ?? 'aktif') == 'aktif')
              .toList();
        }
      }
      return [];
    } catch (_) {
      return [];
    }
  }
}
