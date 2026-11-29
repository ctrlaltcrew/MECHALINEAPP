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
import 'package:mechaline/widgets/app_logo.dart';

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

    _progressController.forward();

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        navigateToNextScreen();
      }
    });
  }

  void navigateToNextScreen() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    try {
      if (authProvider.isAuthenticated) {
        await Future.delayed(const Duration(milliseconds: 300));

        if (!mounted) return;

        try {
          final userType = await authProvider.getUserType().catchError((e) {
            debugPrint('getSplashUserType error: $e');
            return null;
          });

          if (!mounted) return;

          if (userType == AppConstants.userTypeClient) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
            );
            NotificationService().openInitialPush();
          } else if (userType == AppConstants.userTypeMechanic) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                  builder: (_) => const MechanicDashboardScreen()),
            );
            NotificationService().openInitialPush();
          } else if (userType == AppConstants.userTypeAdmin) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const AdminApprovalsScreen()),
            );
          } else {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const OnboardingScreen()),
            );
          }
        } catch (e) {
          debugPrint('SplashScreen getUserType exception: $e');
          if (mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const OnboardingScreen()),
            );
          }
        }
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        );
      }
    } catch (e) {
      debugPrint('SplashScreen navigateToNextScreen error: $e');
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const OnboardingScreen()),
        );
      }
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
      body: SafeArea(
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
