import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme/app_theme.dart';
import 'screens/maintenance/maintenance_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  static const Widget _maintenancePage = MaintenanceScreen(
    title: 'Under Maintenance',
    subtitle:
        'We are currently working on a new version of KnowYourBite. All features are temporarily unavailable—please check back soon.',
  );

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KnowYourBite',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      initialRoute: '/maintenance',
      onGenerateInitialRoutes: (_) => [
        _buildRoute(
          _maintenancePage,
          const RouteSettings(name: '/maintenance'),
        ),
      ],
      onGenerateRoute: (settings) {
        return _buildRoute(_maintenancePage, settings);
      },
      onUnknownRoute: (settings) {
        return _buildRoute(_maintenancePage, settings);
      },
    );
  }

  MaterialPageRoute<void> _buildRoute(Widget page, RouteSettings settings) {
    return MaterialPageRoute<void>(
      builder: (_) => page,
      settings: settings,
    );
  }
}
