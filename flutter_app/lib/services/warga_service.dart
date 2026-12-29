import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_client.dart';

/// Endpoint domain Warga: dashboard, setoran, pencairan, mutasi saldo.
class WargaService {
  static final WargaService _instance = WargaService._internal();
  factory WargaService() => _instance;
  WargaService._internal();

  final ApiClient _api = ApiClient();

  /// GET /api/warga/dashboard
  Future<Map<String, dynamic>?> getWargaDashboard() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/warga/dashboard'), headers: headers)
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

  /// POST /api/warga/pencairan — Ajukan pencairan tunai saldo warga
  Future<Map<String, dynamic>> ajukanPencairan({
    required double nominal,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/warga/pencairan'),
            headers: headers,
            body: jsonEncode({'nominal': nominal}),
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
                ? 'Pengajuan pencairan berhasil dikirim.'
                : 'Gagal mengajukan pencairan.'),
        if (data['data'] != null) 'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// POST /api/warga/setoran — warga mengajukan penyetoran sampah
  Future<Map<String, dynamic>> ajukanSetoranWarga({
    required List<Map<String, dynamic>> items,
    String? catatan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/warga/setoran'),
            headers: headers,
            body: jsonEncode({
              'items': items,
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
            (ok ? 'Pengajuan setoran terkirim!' : 'Gagal mengajukan setoran.'),
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// GET /api/warga/setoran — riwayat pengajuan setoran milik warga
  Future<List<Map<String, dynamic>>> getWargaSetoranList() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/warga/setoran'), headers: headers)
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

  /// GET /api/warga/mutasi
  Future<Map<String, dynamic>> getMutasiSaldoWarga({
    String? tipe,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final queryParams = <String, String>{};
      if (tipe != null) queryParams['tipe'] = tipe;
      if (page > 1) queryParams['page'] = page.toString();
      if (perPage != 20) queryParams['per_page'] = perPage.toString();
      
      final uri = Uri.parse('$baseUrl/warga/mutasi').replace(queryParameters: queryParams);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _api.checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'saldo_sekarang':
              (data['saldo_sekarang'] ?? data['data']?['saldo'] ?? 0),
          'data': data['data'] is List ? data['data'] : (data['mutasi'] ?? []),
          'hasMore': data['hasMore'] == true,
          'counts': data['counts'] ?? {'semua': 0, 'kredit': 0, 'debit': 0},
        };
      }
      return {'saldo_sekarang': 0, 'data': [], 'hasMore': false, 'counts': {'semua': 0, 'kredit': 0, 'debit': 0}};
    } catch (_) {
      return {'saldo_sekarang': 0, 'data': [], 'hasMore': false};
    }
  }
}
