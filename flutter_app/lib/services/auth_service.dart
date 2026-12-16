import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'api_client.dart';
import 'notifikasi_service.dart';
import 'realtime_service.dart';

/// Autentikasi & sesi: login, register, profil, ganti password.
/// Penyimpanan token/user dan infrastruktur HTTP ada di [ApiClient];
/// endpoint per domain ada di WargaService/PengurusService/DlhService/
/// MasterdataService.
class AuthService {
  // Singleton pattern
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final ApiClient _api = ApiClient();

  /// Login akun warga ke backend Laravel.
  Future<Map<String, dynamic>> login({
    required String noWhatsapp,
    required String password,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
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

        await ApiClient.setString(ApiClient.keyToken, token);
        await ApiClient.setString(ApiClient.keyUser, jsonEncode(user));
        ApiClient.resetSessionExpired();
        RealtimeService.instance.reset();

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
      final baseUrl = await _api.getBaseUrl();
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
            await ApiClient.setString(ApiClient.keyToken, token);
          }
          final u = payload['user'];
          if (u is Map) {
            user = Map<String, dynamic>.from(u);
            await ApiClient.setString(ApiClient.keyUser, jsonEncode(user));
          }
          ApiClient.resetSessionExpired();
          RealtimeService.instance.reset();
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
    final userString = await ApiClient.getString(ApiClient.keyUser);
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
      final token = await _api.getToken();
      if (token == null) return getCurrentUser();

      final baseUrl = await _api.getBaseUrl();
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
      _api.checkAuth(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] is Map) {
          final user = Map<String, dynamic>.from(data['data']);
          await ApiClient.setString(ApiClient.keyUser, jsonEncode(user));
          return user;
        }
      }
      return getCurrentUser();
    } catch (_) {
      return getCurrentUser();
    }
  }

  /// Cek apakah user sudah login
  Future<bool> isLoggedIn() => _api.isLoggedIn();

  /// Logout dan hapus sesi di Laravel dan local storage
  Future<void> logout() async {
    try {
      final token = await _api.getToken();
      if (token != null) {
        final baseUrl = await _api.getBaseUrl();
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
      await ApiClient.remove(ApiClient.keyToken);
      await ApiClient.remove(ApiClient.keyUser);
      NotifikasiService.reset();
      RealtimeService.instance.disconnect();
    }
  }

  // ── Profil ─────────────────────────────────────────────────────────────────

  /// POST /api/profile/update  — perbarui nama & alamat
  Future<Map<String, dynamic>> updateProfile({
    required String namaLengkap,
    String? alamat,
  }) async {
    try {
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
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
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
      Map<String, dynamic>? user;
      if (ok && data['data'] is Map) {
        final payload = data['data'] as Map<String, dynamic>;
        // Backend membungkus user di data.user — simpan objek user-nya,
        // bukan wrapper {'user': ...} agar shape sama dengan login/me.
        final u = payload['user'];
        user = u is Map
            ? Map<String, dynamic>.from(u)
            : Map<String, dynamic>.from(payload);
        await ApiClient.setString(ApiClient.keyUser, jsonEncode(user));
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
      final baseUrl = await _api.getBaseUrl();
      final headers = await _api.authHeaders();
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
      _api.checkAuth(response);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final ok = data['success'] == true;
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
}
