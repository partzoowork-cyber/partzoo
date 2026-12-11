import 'package:flutter/material.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dealer/dealer_dashboard_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/user/user_dashboard_screen.dart';
import 'screens/workshop/workshop_dashboard_screen.dart';
import 'services/api_service.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ApiService.onSessionExpired = () {
    rootNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen(sessionExpiredMessage: 'Your session expired. Please sign in again.')),
      (_) => false,
    );
  };
  runApp(const PartzzoApp());
}

Widget dashboardForRole(String role) {
  switch (role.toLowerCase()) {
    case 'admin':
      return const AdminDashboardScreen();
    case 'dealer':
      return const DealerDashboardScreen();
    case 'workshop':
      return const WorkshopDashboardScreen();
    default:
      return const UserDashboardScreen();
  }
}

class PartzzoApp extends StatelessWidget {
  const PartzzoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: rootNavigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Partzzo Spare-Parts Marketplace',
      themeMode: ThemeMode.system,
      theme: ThemeData(
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF141416),
          onPrimary: Colors.white,
          secondary: Color(0xFFFF914C),
          onSecondary: Colors.white,
          surface: Colors.white,
          onSurface: Color(0xFF141416),
        ),
        scaffoldBackgroundColor: const Color(0xFFF7F7F9),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFFF914C),
          onPrimary: Colors.white,
          secondary: Color(0xFFFF914C),
          onSecondary: Colors.white,
          surface: Color(0xFF16161A),
          onSurface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFF0E0E11),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}
