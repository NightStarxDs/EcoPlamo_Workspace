import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../app_navigator.dart';
import 'notifikasi_service.dart';

class AuthService {
  // Singleton pattern
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  static const String _keyToken = 'auth_token';
  static const String _keyUser = 'auth_user';
  static const String _keyBaseUrl = 'custom_base_url';

  // Fallback in-memory storage jika plugin native SharedPreferences
  // belum terpasang sempurna saat hot reload atau dalam unit test
  static final Map<String, String> _memoryStorage = {};

  // Mencegah handleUnauthorized dipanggil berulang saat banyak request
  // paralel sama-sama menerima 401.
  static bool _sessionExpiredHandled = false;

  /// Panggil setelah response API diterima. Jika server menolak token
  /// (401), bersihkan sesi lokal dan arahkan ke layar login.
  void _checkAuth(http.Response response) {
    if (response.statusCode == 401) {
      AuthService.handleUnauthorized();
    }
  }

  /// Bersihkan token/user lokal lalu kembali ke /login. Idempotent.
  static void handleUnauthorized() {
    if (_sessionExpiredHandled) return;
    _sessionExpiredHandled = true;
    _remove(_keyToken);
    _remove(_keyUser);
    NotifikasiService.reset();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
    });
  }

  static Future<String?> _getString(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key) ?? _memoryStorage[key];
    } catch (_) {
      return _memoryStorage[key];
    }
  }

  static Future<void> _setString(String key, String value) async {
    _memoryStorage[key] = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {
      // Graceful fallback to memory storage
    }
  }

  static Future<void> _remove(String key) async {
    _memoryStorage.remove(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {
      // Graceful fallback to memory storage
    }
  }

  /// Mendapatkan Default Base URL sesuai platform yang digunakan
  static String getDefaultBaseUrl() {
    if (kIsWeb) {
      return 'http://127.0.0.1:8000/api';
    } else if (!kIsWeb && Platform.isAndroid) {
      // 10.0.2.2 adalah localhost khusus untuk emulator Android
      return 'http://10.0.2.2:8000/api';
    } else {
      // Windows Desktop, iOS Simulator, macOS, Linux
      return 'http://127.0.0.1:8000/api';
    }
  }

  /// Mendapatkan URL Web Dashboard DLH
  static String getDlhWebUrl() {
    // Use the same base URL as the API server for consistency
    // This ensures the DLH web is accessible from the same server
    String apiUrl = '';

    if (kIsWeb) {
      apiUrl = 'http://localhost:8000';
    } else if (!kIsWeb && Platform.isAndroid) {
      // 10.0.2.2 adalah localhost khusus untuk emulator Android
      apiUrl = 'http://10.0.2.2:8000';
    } else {
      // Windows Desktop, iOS Simulator, macOS, Linux
      apiUrl = 'http://127.0.0.1:8000';
    }

    // DLH web is now served from Laravel's public directory
    return '$apiUrl/dlh_web/';
  }

  /// Mendapatkan Base URL saat ini (bisa custom atau default)
  Future<String> getBaseUrl() async {
    final customUrl = await _getString(_keyBaseUrl);
    if (customUrl != null && customUrl.trim().isNotEmpty) {
      return customUrl.trim();
    }
    return getDefaultBaseUrl();
  }

  /// Mengatur custom Base URL (misalnya jika testing di HP fisik via Wi-Fi)
  Future<void> setBaseUrl(String url) async {
    if (url.trim().isEmpty) {
      await _remove(_keyBaseUrl);
    } else {
      String cleaned = url.trim();
      if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
        cleaned = 'http://$cleaned';
      }
      if (!cleaned.endsWith('/api') && !cleaned.endsWith('/api/')) {
        if (cleaned.endsWith('/')) {
          cleaned = '${cleaned}api';
        } else {
          cleaned = '$cleaned/api';
        }
      }
      if (cleaned.endsWith('/')) {
        cleaned = cleaned.substring(0, cleaned.length - 1);
      }
      await _setString(_keyBaseUrl, cleaned);
    }
  }

  /// Reset Base URL ke default sistem
  Future<void> resetBaseUrl() async {
    await _remove(_keyBaseUrl);
  }

  /// Login akun warga ke backend Laravel.
  Future<Map<String, dynamic>> login({
    required String noWhatsapp,
    required String password,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final url = Uri.parse('$baseUrl/login');

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'no_whatsapp': noWhatsapp.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          (data['success'] == true || data['data'] != null)) {
        final token = data['data']['token'] as String;
        final user = data['data']['user'] as Map<String, dynamic>;

        await _setString(_keyToken, token);
        await _setString(_keyUser, jsonEncode(user));
        _sessionExpiredHandled = false;

        return {
          'success': true,
          'message': data['message'] ?? 'Login berhasil!',
          'user': user,
          'token': token,
        };
      }

      String message =
          data['message'] ?? 'Nomor WhatsApp atau kata sandi tidak valid.';
      if (data['errors'] is Map) {
        final errors = data['errors'] as Map<String, dynamic>;
        if (errors.isNotEmpty) {
          final firstError = errors.values.first;
          if (firstError is List && firstError.isNotEmpty) {
            message = firstError.first.toString();
          }
        }
      }

      return {
        'success': false,
        'message': message,
        'statusCode': response.statusCode,
      };
    } on SocketException catch (_) {
      return {
        'success': false,
        'message':
            'Tidak dapat menghubungi server Laravel. Pastikan backend berjalan ("php artisan serve") dan URL IP server benar.',
      };
    } on http.ClientException catch (e) {
      return {
        'success': false,
        'message': 'Koneksi jaringan gagal: ${e.message}',
      };
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Fungsi Register warga ke backend Laravel (Generalisasi Superclass User + Subclass Warga)
  Future<Map<String, dynamic>> register({
    required String namaLengkap,
    required String noWhatsapp,
    required String tipeHunian,
    required String alamat,
    String? namaBangunan,
    String? nomorUnit,
    String? nomorHunian,
    required String password,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final url = Uri.parse('$baseUrl/register');

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'nama_lengkap': namaLengkap.trim(),
              'no_whatsapp': noWhatsapp.trim(),
              'tipe_hunian': tipeHunian,
              'alamat': alamat.trim(),
              if (namaBangunan != null && namaBangunan.trim().isNotEmpty)
                'nama_bangunan': namaBangunan.trim(),
              if (nomorUnit != null && nomorUnit.trim().isNotEmpty)
                'nomor_unit': nomorUnit.trim(),
              if (nomorHunian != null && nomorHunian.trim().isNotEmpty)
                'nomor_hunian': nomorHunian.trim(),
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          (data['success'] == true || data['data'] != null)) {
        // Backend register mengeluarkan token untuk auto-login — warga
        // langsung masuk dan melihat QR registrasi + status menunggu.
        final payload = data['data'];
        String? token;
        Map<String, dynamic>? user;
        if (payload is Map) {
          final t = payload['token'];
          if (t != null) {
            token = t.toString();
            await _setString(_keyToken, token);
          }
          final u = payload['user'];
          if (u is Map) {
            user = Map<String, dynamic>.from(u);
            await _setString(_keyUser, jsonEncode(user));
          }
          _sessionExpiredHandled = false;
        }
        return {
          'success': true,
          'message': data['message'] ?? 'Pendaftaran berhasil!',
          'data': data['data'],
          'nomor_tiket': data['nomor_tiket'],
          'token': token,
          'user': user,
        };
      } else {
        String message =
            data['message'] ?? 'Nomor WhatsApp atau kata sandi tidak valid.';
        if (data['errors'] != null && data['errors'] is Map) {
          final errors = data['errors'] as Map<String, dynamic>;
          if (errors.isNotEmpty) {
            final firstError = errors.values.first;
            if (firstError is List && firstError.isNotEmpty) {
              message = firstError.first.toString();
            }
          }
        }

        return {
          'success': false,
          'message': message,
          'statusCode': response.statusCode,
        };
      }
    } on SocketException catch (_) {
      return {
        'success': false,
        'message':
            'Tidak dapat menghubungi server Laravel. Pastikan backend berjalan ("php artisan serve") dan URL IP server benar.',
      };
    } on http.ClientException catch (e) {
      return {
        'success': false,
        'message': 'Koneksi jaringan gagal: ${e.message}',
      };
    } catch (e) {
      return {'success': false, 'message': 'Terjadi kesalahan: $e'};
    }
  }

  /// Ambil data user yang sedang tersimpan
  Future<Map<String, dynamic>?> getCurrentUser() async {
    final userString = await _getString(_keyUser);
    if (userString != null) {
      try {
        final map = jsonDecode(userString) as Map<String, dynamic>;
        // Pastikan key 'peran' dan 'role' selalu konsisten
        final roleVal = (map['peran'] ?? map['role'])?.toString();
        if (roleVal != null) {
          map['peran'] = roleVal;
          map['role'] = roleVal;
        }
        return map;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Cek peran pengguna yang aktif (pengurus, dlh, warga)
  Future<String> getUserRole() async {
    final user = await getCurrentUser();
    if (user == null) return 'warga';
    final role = (user['peran'] ?? user['role'])?.toString().toLowerCase();
    if (role == 'pengurus' ||
        user['pengurus'] != null ||
        (user['role_data'] != null && user['role_data']['jabatan'] != null)) {
      return 'pengurus';
    }
    if (role == 'dlh' || user['dlh'] != null) {
      return 'dlh';
    }
    return role ?? 'warga';
  }

  /// Cek apakah pengguna saat ini adalah pengurus
  Future<bool> isPengurus() async {
    return (await getUserRole()) == 'pengurus';
  }

  /// Segarkan profil dari GET /api/me
  Future<Map<String, dynamic>?> refreshCurrentUser() async {
    try {
      final token = await getToken();
      if (token == null) return getCurrentUser();

      final baseUrl = await getBaseUrl();
      final url = Uri.parse('$baseUrl/me');
      final response = await http
          .get(
            url,
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is Map) {
          final user = Map<String, dynamic>.from(data['data']);
          await _setString(_keyUser, jsonEncode(user));
          return user;
        }
      }
      return getCurrentUser();
    } catch (_) {
      return getCurrentUser();
    }
  }

  /// Ambil token otentikasi Sanctum
  Future<String?> getToken() async {
    return _getString(_keyToken);
  }

  /// Cek apakah user sudah login
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  /// Logout dan hapus sesi di Laravel dan local storage
  Future<void> logout() async {
    try {
      final token = await getToken();
      if (token != null) {
        final baseUrl = await getBaseUrl();
        final url = Uri.parse('$baseUrl/logout');
        await http
            .post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 4));
      }
    } catch (_) {
      // Abaikan network error saat logout, tetap bersihkan data lokal
    } finally {
      await _remove(_keyToken);
      await _remove(_keyUser);
      NotifikasiService.reset();
    }
  }

  // ── Helper: authenticated GET/POST ────────────────────────────────────────
  Future<Map<String, String>> _authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Ambil data dashboard pengurus (overview, aktivitas, statistik_kategori).
  Future<Map<String, dynamic>?> getPengurusDashboard() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/pengurus/dashboard'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['data'] as Map<String, dynamic>?;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ── Pengurus: Verifikasi Warga ─────────────────────────────────────────────

  /// GET /api/pengurus/verifikasi-warga?status=&search=
  Future<Map<String, dynamic>> getDaftarVerifikasi({
    String status = 'menunggu',
    String search = '',
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final uri = Uri.parse('$baseUrl/pengurus/verifikasi-warga').replace(
        queryParameters: {
          'status': status,
          if (search.isNotEmpty) 'search': search,
        },
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/verifikasi-warga/$idPengguna/tolak'),
            headers: headers,
            body: jsonEncode({'alasan': alasan}),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  // ── Dashboard ──────────────────────────────────────────────────────────────

  /// GET /api/warga/dashboard
  Future<Map<String, dynamic>?> getWargaDashboard() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/warga/dashboard'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/warga/pencairan'),
            headers: headers,
            body: jsonEncode({'nominal': nominal}),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 201;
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

  /// Alias ajukanPencairanWarga → ajukanPencairan
  Future<Map<String, dynamic>> ajukanPencairanWarga({
    required double nominal,
  }) => ajukanPencairan(nominal: nominal);

  /// GET /api/dlh/dashboard?bulan=&tahun=&semua_periode=
  Future<Map<String, dynamic>?> getDlhDashboard({
    int? bulan,
    int? tahun,
    bool semuaPeriode = false,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/dlh/verifikasi'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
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

  Future<String?> _buildTokenExportUrl(
    String path, {
    required int bulan,
    required int tahun,
    bool semuaPeriode = false,
  }) async {
    final token = await getToken();
    if (token == null || token.isEmpty) return null;
    final baseUrl = await getBaseUrl();
    final query = <String, String>{
      'bulan': bulan.toString(),
      'tahun': tahun.toString(),
      if (semuaPeriode) 'semua_periode': '1',
      'token': token,
    };
    return Uri.parse(
      '$baseUrl/$path',
    ).replace(queryParameters: query).toString();
  }

  /// Membuat URL unduhan ekspor DLH ('excel' atau 'berita-acara') dengan token aktif
  Future<String?> getDlhExportUrl(
    String type, {
    required int bulan,
    required int tahun,
    bool semuaPeriode = false,
  }) => _buildTokenExportUrl(
    'dlh/download/$type',
    bulan: bulan,
    tahun: tahun,
    semuaPeriode: semuaPeriode,
  );

  /// GET /api/pengurus/laporan?bulan=&tahun= (US-09)
  Future<Map<String, dynamic>?> getPengurusLaporan({
    required int bulan,
    required int tahun,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final uri = Uri.parse('$baseUrl/pengurus/laporan').replace(
        queryParameters: {'bulan': bulan.toString(), 'tahun': tahun.toString()},
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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

  /// Membuat URL unduhan ekspor Pengurus ('excel' atau 'pdf') dengan token aktif
  Future<String?> getPengurusExportUrl(
    String type, {
    required int bulan,
    required int tahun,
  }) => _buildTokenExportUrl(
    'pengurus/download/$type',
    bulan: bulan,
    tahun: tahun,
  );

  // ── Profil ─────────────────────────────────────────────────────────────────

  /// POST /api/profile/update  — perbarui nama & alamat
  Future<Map<String, dynamic>> updateProfile({
    required String namaLengkap,
    String? alamat,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/profile/update'),
            headers: headers,
            body: jsonEncode({
              'nama_lengkap': namaLengkap,
              if (alamat != null && alamat.isNotEmpty) 'alamat': alamat,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
      Map<String, dynamic>? user;
      if (ok && data['data'] is Map) {
        final payload = data['data'] as Map<String, dynamic>;
        // Backend membungkus user di data.user — simpan objek user-nya,
        // bukan wrapper {'user': ...} agar shape sama dengan login/me.
        final u = payload['user'];
        user = u is Map
            ? Map<String, dynamic>.from(u)
            : Map<String, dynamic>.from(payload);
        await _setString(_keyUser, jsonEncode(user));
      }
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Profil diperbarui.' : 'Gagal memperbarui profil.'),
        'user': user,
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  /// POST /api/profile/change-password
  Future<Map<String, dynamic>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/profile/change-password'),
            headers: headers,
            body: jsonEncode({
              'current_password': currentPassword,
              'new_password': newPassword,
              'new_password_confirmation': newPassword,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Kata sandi berhasil diubah.' : 'Gagal mengubah kata sandi.'),
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Pengumuman ─────────────────────────────────────────────────────────────

  /// GET /api/pengumuman
  Future<List<Map<String, dynamic>>> getPengumumanList() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/pengumuman'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// POST /api/pengumuman
  Future<Map<String, dynamic>> buatPengumuman({
    required String judul,
    required String isi,
    String? kategori,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengumuman'),
            headers: headers,
            body: jsonEncode({
              'judul': judul,
              'isi': isi,
              if (kategori != null) 'kategori': kategori,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 201;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .delete(Uri.parse('$baseUrl/pengumuman/$id'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/katalog'),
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 201;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .put(
            Uri.parse('$baseUrl/katalog/$id'),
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/katalog/$id/toggle-status'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .delete(Uri.parse('$baseUrl/katalog/$id'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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

  // ── Setoran Sampah ──────────────────────────────────────────────────────────

  /// GET /api/warga/search?q= — cari warga untuk form catat setoran
  Future<List<Map<String, dynamic>>> wargaSearch(String q) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final uri = Uri.parse(
        '$baseUrl/warga/search',
      ).replace(queryParameters: {'q': q});
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// Alias searchWarga → wargaSearch (beberapa screen memakai nama berbeda)
  Future<List<Map<String, dynamic>>> searchWarga(String q) => wargaSearch(q);

  /// POST /api/setoran — catat setoran sampah warga
  Future<Map<String, dynamic>> catatSetoran({
    required int idWarga,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/setoran'),
            headers: headers,
            body: jsonEncode({'id_warga': idWarga, 'items': items}),
          )
          .timeout(const Duration(seconds: 15));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 201;
      return {
        'success': ok,
        'message':
            data['message'] ??
            (ok ? 'Setoran berhasil dicatat.' : 'Gagal mencatat setoran.'),
        if (data['data'] != null) 'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Koneksi gagal: $e'};
    }
  }

  // ── Setoran Sampah (US-04: Pengajuan Warga & Validasi Pengurus) ─────────────

  /// GET /api/katalog — daftar kategori sampah aktif untuk pilihan setor
  Future<List<Map<String, dynamic>>> getKatalogItems() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/katalog'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// POST /api/warga/setoran — warga mengajukan penyetoran sampah
  Future<Map<String, dynamic>> ajukanSetoranWarga({
    required List<Map<String, dynamic>> items,
    String? catatan,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok =
          data['success'] == true ||
          response.statusCode == 200 ||
          response.statusCode == 201;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/warga/setoran'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// GET /api/pengurus/setoran — daftar pengajuan setoran warga untuk divalidasi
  Future<List<Map<String, dynamic>>> getPengurusSetoranList({
    String status = 'menunggu',
    String? q,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final query = <String, String>{'status': status};
      if (q != null && q.trim().isNotEmpty) query['q'] = q.trim();
      final uri = Uri.parse(
        '$baseUrl/pengurus/setoran',
      ).replace(queryParameters: query);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// POST /api/pengurus/setoran/{id}/validasi — setujui atau tolak setoran warga
  Future<Map<String, dynamic>> validasiSetoran({
    required int idSetoran,
    required String aksi, // 'setujui' | 'tolak'
    String? catatan,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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

  /// GET /api/pencairan
  Future<List<Map<String, dynamic>>> getPencairanList() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/pencairan'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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

  /// POST /api/pencairan/{id}/validasi
  Future<Map<String, dynamic>> validasiPencairan({
    required int idPencairan,
    required String aksi, // 'setujui' | 'tolak'
    String? catatan,
  }) async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pencairan/$idPencairan/validasi'),
            headers: headers,
            body: jsonEncode({
              'aksi': aksi,
              if (catatan != null && catatan.isNotEmpty) 'catatan': catatan,
            }),
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(
            Uri.parse('$baseUrl/pengurus/pengaturan-pencairan'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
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
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .post(
            Uri.parse('$baseUrl/pengurus/pengaturan-pencairan'),
            headers: headers,
            body: jsonEncode({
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
      _checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true || response.statusCode == 200;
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

  // ── Riwayat Mutasi Saldo ────────────────────────────────────────────────────

  /// GET /api/warga/mutasi
  Future<Map<String, dynamic>> getMutasiSaldoWarga() async {
    try {
      final baseUrl = await getBaseUrl();
      final headers = await _authHeaders();
      final response = await http
          .get(Uri.parse('$baseUrl/warga/mutasi'), headers: headers)
          .timeout(const Duration(seconds: 10));
      _checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'saldo_sekarang':
              (data['saldo_sekarang'] ?? data['data']?['saldo'] ?? 0),
          'data': data['data'] is List ? data['data'] : (data['mutasi'] ?? []),
        };
      }
      return {'saldo_sekarang': 0, 'data': []};
    } catch (_) {
      return {'saldo_sekarang': 0, 'data': []};
    }
  }
}
