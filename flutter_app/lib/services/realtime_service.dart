import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api_client.dart';
import 'auth_service.dart';
import 'notifikasi_service.dart';

/// Koneksi real-time ke Laravel Reverb (protokol Pusher) untuk
/// notifikasi instan ke lonceng. Implementasi minimal tanpa plugin
/// native: handshake `pusher:connection_established`, subscribe
/// `private-notifikasi.{role}` dengan auth dari `/api/broadcasting/auth`.
///
/// Bila server tidak terjangkau, service diam saja —
/// [NotifikasiService.refreshUnreadCount] tetap menjadi fallback polling.
class RealtimeService {
  RealtimeService._();
  static final RealtimeService instance = RealtimeService._();

  // Harus sinkron dengan REVERB_APP_KEY / REVERB_PORT di backend .env.
  static const _appKey = 'ecoplamo-key';
  static const _reverbPort = 8080;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  bool _connecting = false;
  bool _disposed = false;

  /// Idempotent — aman dipanggil dari setiap dashboard.
  Future<void> ensureConnected() async {
    if (_disposed || _channel != null || _connecting) return;
    final api = ApiClient();
    final token = await api.getToken();
    if (token == null || token.isEmpty) return;
    final role = await AuthService().getUserRole();
    _connecting = true;
    try {
      await _connect(token, role);
    } finally {
      _connecting = false;
    }
  }

  Future<void> _connect(String token, String role) async {
    final baseUrl = await ApiClient().getBaseUrl();
    final host = Uri.parse(baseUrl).host;
    if (host.isEmpty) return;
    final wsScheme = baseUrl.startsWith('https') ? 'wss' : 'ws';
    final uri = Uri.parse(
      '$wsScheme://$host:$_reverbPort/app/$_appKey'
      '?protocol=7&client=ecoplamo-flutter&version=1.0.0&flash=false',
    );

    _channel = WebSocketChannel.connect(uri);
    _sub = _channel!.stream.listen(
      (raw) => _onMessage(raw, token, role),
      onDone: _scheduleReconnect,
      onError: (_) => _scheduleReconnect(),
      cancelOnError: false,
    );
  }

  void _onMessage(dynamic raw, String token, String role) {
    if (raw is! String) return;
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final event = msg['event']?.toString();
    if (event == 'pusher:connection_established') {
      final data = jsonDecode(msg['data'] as String);
      _subscribe(token, role, data['socket_id'] as String);
    } else if (event == 'pusher:ping') {
      _send({'event': 'pusher:pong', 'data': {}});
    } else if (event == 'notifikasi.baru') {
      NotifikasiService().refreshUnreadCount();
    }
  }

  Future<void> _subscribe(String token, String role, String socketId) async {
    final channelName = 'private-notifikasi.$role';
    String? auth;
    try {
      final baseUrl = await ApiClient().getBaseUrl();
      final res = await http
          .post(
            Uri.parse('$baseUrl/broadcasting/auth'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'socket_id': socketId,
              'channel_name': channelName,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        auth = (jsonDecode(res.body)['auth'] as String?) ?? '';
      }
    } catch (_) {}
    if (auth == null || auth.isEmpty) return; // auth gagal → channel publik saja
    _send({
      'event': 'pusher:subscribe',
      'data': {'channel': channelName, 'auth': auth},
    });
  }

  void _send(Map<String, dynamic> payload) {
    try {
      _channel?.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  void _scheduleReconnect() {
    _channel = null;
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), ensureConnected);
  }

  /// Putuskan koneksi (dipanggil saat logout / token dicabut).
  void disconnect() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
  }

  /// Login lagi setelah logout — izinkan koneksi baru.
  void reset() => _disposed = false;
}
