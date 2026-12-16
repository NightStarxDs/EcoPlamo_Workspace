import 'package:flutter/widgets.dart';

/// Navigator key global agar service (non-widget) bisa navigasi,
/// mis. mengarahkan ke /login saat token ditolak server (401).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();
