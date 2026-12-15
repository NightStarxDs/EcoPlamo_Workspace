import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_client.dart';

/// Layanan Notifikasi Multi-Channel (US-11).
/// Mengelola state global `unreadCount` agar ikon lonceng di seluruh header
/// otomatis menampilkan atau menyembunyikan titik merah secara real-time.
class NotifikasiService {
  static final ValueNotifier<int> unreadCount = ValueNotifier<int>(0);
  final ApiClient _api = ApiClient();

  Future<Map<String, String>?> _headers() async {
    final token = await _api.getToken();
    if (token == null || token.isEmpty) return null;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  /// Segarkan jumlah notifikasi yang belum dibaca dari server.
  Future<int> refreshUnreadCount() async {
    try {
      final headers = await _headers();
      if (headers == null) {
        unreadCount.value = 0;
        return 0;
      }
      final baseUrl = await _api.getBaseUrl();
      final res = await http
          .get(Uri.parse('$baseUrl/notifikasi/unread-count'), headers: headers)
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 401) ApiClient.handleUnauthorized();
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final count = (data['unread_count'] as num?)?.toInt() ?? 0;
        unreadCount.value = count;
        return count;
      }
    } catch (_) {}
    return unreadCount.value;
  }

  /// Ambil daftar notifikasi (personal + broadcast) dan perbarui `unreadCount`.
  Future<List<Map<String, dynamic>>> fetchNotifikasi() async {
    try {
      final headers = await _headers();
      if (headers == null) return [];
      final baseUrl = await _api.getBaseUrl();
      final res = await http
          .get(Uri.parse('$baseUrl/notifikasi'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 401) ApiClient.handleUnauthorized();
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final count = (data['unread_count'] as num?)?.toInt() ?? 0;
        unreadCount.value = count;
        final list = data['data'];
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  /// Tandai satu notifikasi sebagai sudah dibaca.
  Future<void> tandaiDibaca(int idNotifikasi) async {
    try {
      final headers = await _headers();
      if (headers == null) return;
      final baseUrl = await _api.getBaseUrl();
      final res = await http
          .post(
            Uri.parse('$baseUrl/notifikasi/$idNotifikasi/baca'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 401) ApiClient.handleUnauthorized();
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        unreadCount.value = (data['unread_count'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
  }

  /// Tandai seluruh notifikasi milik user sebagai sudah dibaca.
  Future<void> tandaiSemuaDibaca() async {
    try {
      final headers = await _headers();
      if (headers == null) return;
      final baseUrl = await _api.getBaseUrl();
      final res = await http
          .post(
            Uri.parse('$baseUrl/notifikasi/baca-semua'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 401) ApiClient.handleUnauthorized();
      if (res.statusCode == 200) {
        unreadCount.value = 0;
      }
    } catch (_) {}
  }

  static void reset() {
    unreadCount.value = 0;
  }
}
