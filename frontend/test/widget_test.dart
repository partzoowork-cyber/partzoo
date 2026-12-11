import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/screens/admin/admin_dashboard_screen.dart';
import 'package:frontend/screens/auth/admin_login_screen.dart';
import 'package:frontend/screens/auth/forgot_password_screen.dart';
import 'package:frontend/screens/auth/login_screen.dart';
import 'package:frontend/screens/auth/otp_verification_screen.dart';
import 'package:frontend/screens/auth/signup_screen.dart';
import 'package:frontend/screens/dealer/dealer_dashboard_screen.dart';
import 'package:frontend/screens/splash_screen.dart';
import 'package:frontend/screens/user/user_dashboard_screen.dart';
import 'package:frontend/screens/workshop/workshop_dashboard_screen.dart';
import 'package:frontend/widgets/company_policies_screen.dart';

void main() {
  final viewports = <String, Size>{
    'iPhone SE (320x568)': const Size(320, 568),
    'iPhone / Android (390x844)': const Size(390, 844),
    'iPad / Tablet (768x1024)': const Size(768, 1024),
    'Large Tablet / Desktop (1200x800)': const Size(1200, 800),
  };

  Future<void> pumpAtSize(WidgetTester tester, Widget screen, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('Auth screens render cleanly across all mobile & tablet sizes without overflow', (WidgetTester tester) async {
    for (final entry in viewports.entries) {
      await pumpAtSize(tester, const LoginScreen(), entry.value);
      expect(find.text('Welcome to Partzzo'), findsOneWidget, reason: entry.key);
      expect(find.text('Admin Portal Sign-In'), findsOneWidget, reason: entry.key);

      await pumpAtSize(tester, const AdminLoginScreen(), entry.value);
      expect(find.text('Restricted Administrator Access'), findsOneWidget, reason: entry.key);

      await pumpAtSize(tester, const SignupScreen(), entry.value);
      expect(find.text('Admin'), findsNothing, reason: entry.key);
      expect(find.byIcon(Icons.policy_outlined), findsOneWidget, reason: entry.key);

      await pumpAtSize(tester, const ForgotPasswordScreen(), entry.value);
      expect(find.text('Forgot Your Password?'), findsOneWidget, reason: entry.key);
      expect(find.text('Send Verification Code'), findsOneWidget, reason: entry.key);

      await pumpAtSize(tester, const OtpVerificationScreen(email: 'user@partzzo.com'), entry.value);
      expect(find.text('Verify Your Email'), findsOneWidget, reason: entry.key);
    }
  });

  testWidgets('All 4 role dashboards adapt between NavigationBar (phone) and NavigationRail (tablet/desktop) with zero overflow', (WidgetTester tester) async {
    final roleScreens = <String, Widget>{
      'User': const UserDashboardScreen(),
      'Dealer': const DealerDashboardScreen(),
      'Workshop': const WorkshopDashboardScreen(),
      'Admin': const AdminDashboardScreen(),
    };

    for (final role in roleScreens.entries) {
      for (final vp in viewports.entries) {
        await pumpAtSize(tester, role.value, vp.value);
        expect(find.byIcon(Icons.logout), findsOneWidget, reason: '${role.key} @ ${vp.key}');
        if (vp.value.width >= 720) {
          expect(find.byType(NavigationRail), findsOneWidget, reason: '${role.key} should use NavigationRail @ ${vp.key}');
          expect(find.byType(NavigationBar), findsNothing);
        } else {
          expect(find.byType(NavigationBar), findsOneWidget, reason: '${role.key} should use NavigationBar @ ${vp.key}');
          expect(find.byType(NavigationRail), findsNothing);
        }
      }
    }
  });

  testWidgets('CompanyPoliciesScreen renders cleanly on compact phone and tablet', (WidgetTester tester) async {
    await pumpAtSize(tester, const CompanyPoliciesScreen(), const Size(320, 568));
    expect(find.text('Company Policies & Details'), findsOneWidget);
    await pumpAtSize(tester, const CompanyPoliciesScreen(), const Size(768, 1024));
    expect(find.text('Company Policies & Details'), findsOneWidget);
  });

  testWidgets('User AppBar has Wishlist button and opens My Wishlist screen cleanly', (WidgetTester tester) async {
    await pumpAtSize(tester, const UserDashboardScreen(), const Size(390, 844));
    expect(find.byIcon(Icons.favorite_outline), findsOneWidget);
    await tester.tap(find.byIcon(Icons.favorite_outline));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('My Wishlist'), findsOneWidget);
  });

  testWidgets('SplashScreen animates cleanly across phone and tablet viewports without overflow', (WidgetTester tester) async {
    for (final entry in viewports.entries) {
      await pumpAtSize(tester, const SplashScreen(autoNavigate: false), entry.value);
      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('PARTZZO'), findsOneWidget, reason: entry.key);
      expect(tester.takeException(), isNull, reason: entry.key);
    }
  });
}
