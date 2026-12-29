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
      routes: {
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
      },
    );
  }
}
