import 'package:flutter/material.dart';
import 'dart:ui';
import '../theme/app_theme.dart';
import 'home/home_screen.dart';
import 'scan/scan_screen.dart';
import 'history/history_screen.dart';
import 'profile/profile_screen.dart';

class MainShell extends StatefulWidget {
  final int initialIndex;
  const MainShell({super.key, this.initialIndex = 0});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late int _currentIndex = widget.initialIndex.clamp(0, 3);

  final List<Widget> _screens = const [
    HomeScreen(),
    ScanScreen(),
    HistoryScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _screens.length,
      initialIndex: _currentIndex,
      child: Scaffold(
        body: Builder(
          builder: (context) {
            // Listen to tab changes to update local state (if user swipes, though swipe is disabled)
            final tabController = DefaultTabController.of(context);
            tabController.addListener(() {
              if (tabController.index != _currentIndex) {
                setState(() => _currentIndex = tabController.index);
              }
            });

            return TabBarView(
              physics: const NeverScrollableScrollPhysics(), // Handled by bottom nav logic
              children: _screens,
            );
          },
        ),
        extendBody: true,
        bottomNavigationBar: Builder(
          builder: (navContext) => SafeArea(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.82),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      boxShadow: AppShadows.navBar,
                      border: Border.all(
                        color: Colors.white.withOpacity(0.4),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildNavItem(navContext, 0, Icons.home_outlined,
                            Icons.home_rounded, 'Home'),
                        _buildNavItem(navContext, 1,
                            Icons.qr_code_scanner_rounded,
                            Icons.qr_code_scanner_rounded, 'Scan'),
                        _buildNavItem(navContext, 2, Icons.history_rounded,
                            Icons.history_rounded, 'History'),
                        _buildNavItem(navContext, 3,
                            Icons.person_outline_rounded, Icons.person_rounded,
                            'Profile'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
      BuildContext context, int index, IconData icon, IconData activeIcon, String label) {
    final isActive = _currentIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() => _currentIndex = index);
        DefaultTabController.maybeOf(context)?.animateTo(index);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive
              ? AppColors.primary.withOpacity(0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                isActive ? activeIcon : icon,
                key: ValueKey(isActive),
                size: 24,
                color: isActive ? AppColors.primary : AppColors.textHint,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                color: isActive ? AppColors.primary : AppColors.textHint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
