import 'package:flutter/material.dart';
import 'screens/auth/login.dart';
import 'screens/auth/register.dart';
import 'screens/katalog/katalog_screen.dart';
import 'screens/warga/warga_dashboard.dart';
import 'screens/warga/ajukan_setoran_screen.dart';
import 'screens/pengurus/pengurus_dashboard.dart';
import 'screens/pengurus/catat_setoran_screen.dart';
import 'screens/dlh/dlh_dashboard.dart';
import 'screens/info/info_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/splash_screen.dart';
import 'services/motion_service.dart';
import 'theme/app_theme.dart';
import 'app_navigator.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await MotionService().init();
  runApp(const EcoPlamoApp());
}

class EcoPlamoApp extends StatelessWidget {
  final String initialRoute;
  const EcoPlamoApp({super.key, this.initialRoute = '/splash'});

  static final Map<String, WidgetBuilder> _routeBuilders = {
    '/splash': (context) => const SplashScreen(),
    '/login': (context) => const Login(),
    '/register': (context) => const RegisterScreen(),
    '/warga-dashboard': (context) => const WargaDashboard(),
    '/warga/ajukan-setoran': (context) => const AjukanSetoranScreen(),
    '/pengurus-dashboard': (context) => const PengurusDashboard(),
    '/pengurus/catat-setoran': (context) => const CatatSetoranScreen(),
    '/dlh-dashboard': (context) => const DlhDashboard(),
    '/katalog': (context) => const KatalogScreen(),
    '/info': (context) => const InfoScreen(),
    '/profile': (context) => const ProfileScreen(),
  };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Eco Plamo',
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: initialRoute,
      builder: (context, child) {
        return ValueListenableBuilder<bool>(
          valueListenable: MotionService().reduceMotion,
          builder: (context, reduceMotion, _) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                disableAnimations: mq.disableAnimations || reduceMotion,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
      onGenerateRoute: (settings) {
        final builder = _routeBuilders[settings.name];
        if (builder == null) return null;
        return PageRouteBuilder(
          settings: settings,
          transitionDuration: const Duration(milliseconds: 280),
          reverseTransitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (context, _, _) => builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.03),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
      },
    );
  }
}
