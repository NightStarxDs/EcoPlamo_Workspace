import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_client.dart';

/// Endpoint domain DLH: dashboard agregat, verifikasi laporan, export.
class DlhService {
  static final DlhService _instance = DlhService._internal();
  factory DlhService() => _instance;
  DlhService._internal();

  final ApiClient _api = ApiClient();

  /// GET /api/dlh/dashboard?bulan=&tahun=&semua_periode=
  Future<Map<String, dynamic>?> getDlhDashboard({
    int? bulan,
    int? tahun,
    bool semuaPeriode = false,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final query = <String, String>{};
      if (semuaPeriode) {
        query['semua_periode'] = '1';
      } else {
        if (bulan != null) query['bulan'] = bulan.toString();
        if (tahun != null) query['tahun'] = tahun.toString();
      }
      final uri = Uri.parse(
        '$baseUrl/dlh/dashboard',
      ).replace(queryParameters: query.isEmpty ? null : query);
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

  /// GET /api/dlh/verifikasi
  Future<List<Map<String, dynamic>>> getDlhVerifikasiList() async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/dlh/verifikasi'), headers: headers)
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

  /// POST /api/dlh/verifikasi
  Future<Map<String, dynamic>> simpanDlhVerifikasi({
    required int bulan,
    required int tahun,
    required String status,
    String? catatan,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/dlh/verifikasi'),
            headers: headers,
            body: jsonEncode({
              'bulan': bulan,
              'tahun': tahun,
              'status': status,
              if (catatan != null && catatan.trim().isNotEmpty)
                'catatan': catatan.trim(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok
                ? 'Laporan berhasil diverifikasi.'
                : 'Gagal memverifikasi laporan.'),
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// Membuat URL unduhan ekspor DLH ('excel' atau 'berita-acara')
  Future<String?> getDlhExportUrl(
    String type, {
    required int bulan,
    required int tahun,
    bool semuaPeriode = false,
  }) => _api.getExportUrl(
    'dlh',
    type,
    bulan: bulan,
    tahun: tahun,
    semuaPeriode: semuaPeriode,
  );
}
