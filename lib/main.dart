import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'theme/app_theme.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/onboarding_screen.dart';
import 'screens/main_shell.dart';
import 'screens/product/product_result_screen.dart';
import 'screens/search/search_screen.dart';
import 'screens/scan/ocr_scanner_screen.dart';
import 'screens/maintenance/maintenance_screen.dart';
import 'models/product_model.dart';
import 'data/db_loader.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load the JSON ingredient DB (723 entries) into memory before runApp
  await IngredientDB().init();

  // Initialize Supabase
  await Supabase.initialize(
    url: 'https://xtkbpteenzbznkbnnotc.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh0a2JwdGVlbnpiem5rYm5ub3RjIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzIwMjczNTYsImV4cCI6MjA4NzYwMzM1Nn0.CP5q6cEWdMqSWlvmCwtkVawfudv04waYHMFw450WIJI',
  );

  // Set system UI style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const KYBApp());
}


class KYBApp extends StatelessWidget {
  const KYBApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KnowYourBite',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: '/splash',
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case '/splash':
            return _buildRoute(const SplashScreen(), settings);
          case '/login':
            return _buildRoute(const LoginScreen(), settings);
          case '/signup':
            return _buildRoute(const SignupScreen(), settings);
          case '/forgot-password':
            return _buildRoute(const ForgotPasswordScreen(), settings);
          case '/onboarding':
            return _buildRoute(const OnboardingScreen(), settings);
          case '/main':
            return _buildRoute(const MainShell(), settings);
          case '/product':
            final product = settings.arguments as ProductModel;
            return _buildRoute(
              ProductResultScreen(product: product),
              settings,
            );
          case '/search':
            return _buildRoute(const SearchScreen(), settings);
          case '/ocr':
            return _buildRoute(const OcrScannerScreen(), settings);
          case '/maintenance':
            final args = settings.arguments as Map<String, String>?;
            return _buildRoute(
              MaintenanceScreen(
                title: args?['title'] ?? 'Coming Soon',
                subtitle: args?['subtitle'] ??
                    'We are polishing something tasty. An upcoming version of KnowYourBite is on the way.',
              ),
              settings,
            );
          default:
            return _buildRoute(const MaintenanceScreen(), settings);
        }
      },
    );
  }

  MaterialPageRoute _buildRoute(Widget page, RouteSettings settings) {
    return MaterialPageRoute(
      builder: (_) => page,
      settings: settings,
    );
  }
}
