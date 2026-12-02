import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/onboarding_screen.dart';
import 'package:mechaline/screens/admin/admin_approvals_screen.dart';
import 'package:mechaline/screens/client/client_dashboard_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_dashboard_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/app_logo.dart';

/// The first screen for a role, or null when the user has none yet.
Widget? homeScreen(String? userType) => switch (userType) {
      AppConstants.userTypeClient => const ClientDashboardScreen(),
      AppConstants.userTypeMechanic => const MechanicDashboardScreen(),
      AppConstants.userTypeAdmin => const AdminApprovalsScreen(),
      _ => null,
    };

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();
    NotificationService().splashDone = false;

    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _progressAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _progressController,
        curve: Curves.easeInOut,
      ),
    );

    _startLoading();
    _progressController.forward();

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        navigateToNextScreen();
      }
    });
  }

  bool _offline = false;
  late Future<String?> _userType;

  /// Starts during the animation, so nobody waits for both.
  void _startLoading() {
    _userType = Provider.of<AuthProvider>(context, listen: false).getUserType();
    _userType.ignore(); // navigateToNextScreen handles the error
  }

  Future<void> navigateToNextScreen() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    Widget next = const OnboardingScreen();
    if (auth.isAuthenticated) {
      try {
        next = homeScreen(await _userType) ?? next;
      } catch (e) {
        // Still signed in, only the profile didn't load: never show sign-in.
        debugPrint('Splash: profile not loaded: $e');
        if (mounted) setState(() => _offline = true);
        return;
      }
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => next));
    NotificationService().splashDone = true;
    if (next is! OnboardingScreen && next is! AdminApprovalsScreen) {
      NotificationService().openInitialPush();
    }
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : AppColors.lightBackground,
      body: _offline
          ? LoadError(TimeoutException('profile'), onRetry: () {
              setState(() => _offline = false);
              _startLoading();
              navigateToNextScreen();
            })
          : SafeArea(
        child: Column(
          children: [
            const Spacer(),
            // Mechaline Logo
            const Center(
              child: AppLogo(
                size: 220,
              ),
            ),
            const Spacer(),

            // Figma Loading Progress Bar (Rectangle 8 -> Rectangle 9 in intro2)
            Padding(
              padding: const EdgeInsets.only(bottom: 60),
              child: AnimatedBuilder(
                animation: _progressAnimation,
                builder: (context, child) {
                  return Container(
                    width: 246,
                    height: 12,
                    decoration: BoxDecoration(
                      color: isDarkMode ? Colors.grey[800] : const Color(0xFFD9D9D9),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: 246 * _progressAnimation.value,
                        height: 12,
                        decoration: BoxDecoration(
                          color: isDarkMode
                              ? AppColors.primary
                              : AppColors.primaryButton,
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
