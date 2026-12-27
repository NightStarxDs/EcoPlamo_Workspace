import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../app_navigator.dart';
import 'notifikasi_service.dart';
import 'realtime_service.dart';

/// Infrastruktur API bersama: penyimpanan token/user, base URL,
/// header otorisasi, dan penanganan 401 global.
/// Service domain (Auth/Warga/Pengurus/DLH/MasterData) memakai class ini.
class ApiClient {
  // Singleton pattern
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  static const String keyToken = 'auth_token';
  static const String keyUser = 'auth_user';
  static const String keyBaseUrl = 'custom_base_url';

  // Fallback in-memory storage jika plugin native SharedPreferences
  // belum terpasang sempurna saat hot reload atau dalam unit test
  static final Map<String, String> _memoryStorage = {};

  // Mencegah handleUnauthorized dipanggil berulang saat banyak request
  // paralel sama-sama menerima 401.
  static bool _sessionExpiredHandled = false;

  /// Panggil setelah login/register berhasil agar flag 401 bisa aktif lagi.
  static void resetSessionExpired() {
    _sessionExpiredHandled = false;
  }

  /// Panggil setelah response API diterima. Jika server menolak token
  /// (401), bersihkan sesi lokal dan arahkan ke layar login.
  void checkAuth(http.Response response) {
    if (response.statusCode == 401) {
      ApiClient.handleUnauthorized();
    }
  }

  /// Bersihkan token/user lokal lalu kembali ke /login. Idempotent.
  static void handleUnauthorized() {
    if (_sessionExpiredHandled) return;
    _sessionExpiredHandled = true;
    remove(keyToken);
    remove(keyUser);
    NotifikasiService.reset();
    RealtimeService.instance.disconnect();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
        '/login',
        (route) => false,
      );
    });
  }

  static Future<String?> getString(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key) ?? _memoryStorage[key];
    } catch (_) {
      return _memoryStorage[key];
    }
  }

  static Future<void> setString(String key, String value) async {
    _memoryStorage[key] = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {
      // Graceful fallback to memory storage
    }
  }

  static Future<void> remove(String key) async {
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
    final customUrl = await getString(keyBaseUrl);
    if (customUrl != null && customUrl.trim().isNotEmpty) {
      final url = customUrl.trim();
      // Di mobile (Android/iOS), custom URL http:// diabaikan untuk keamanan
      // dan diganti dengan default HTTPS production
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS) && url.startsWith('http://')) {
        return getDefaultBaseUrl();
      }
      return url;
    }
    return getDefaultBaseUrl();
  }

  /// Mengatur custom Base URL (misalnya jika testing di HP fisik via Wi-Fi)
  Future<void> setBaseUrl(String url) async {
    if (url.trim().isEmpty) {
      await remove(keyBaseUrl);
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
      await setString(keyBaseUrl, cleaned);
    }
  }

  /// Reset Base URL ke default sistem
  Future<void> resetBaseUrl() async {
    await remove(keyBaseUrl);
  }

  /// Ambil token otentikasi Sanctum
  Future<String?> getToken() async {
    return getString(keyToken);
  }

  /// Cek apakah user sudah login
  Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  /// Header Authorization + JSON untuk request terautentikasi.
  Future<Map<String, String>> authHeaders() async {
    final token = await getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'User-Agent': 'EcoPlamoApp/1.0 (Flutter)',
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  /// Minta backend membuat signed URL unduhan sementara (10 menit).
  /// Token Sanctum tidak lagi dibawa di query string.
  Future<String?> getExportUrl(
    String endpoint,
    String type, {
    required int bulan,
    required int tahun,
    bool semuaPeriode = false,
  }) async {
    try {
      final token = await getToken();
      if (token == null || token.isEmpty) return null;
      final baseUrl = await getBaseUrl();
      final query = <String, String>{
        'type': type,
        'bulan': bulan.toString(),
        'tahun': tahun.toString(),
        if (semuaPeriode) 'semua_periode': '1',
      };
      final uri = Uri.parse('$baseUrl/$endpoint/export-url').replace(
        queryParameters: query,
      );
      final response = await http
          .get(uri, headers: await authHeaders())
          .timeout(const Duration(seconds: 10));
      checkAuth(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['data']?['url'] as String?;
      }
    } catch (_) {}
    return null;
  }
}
