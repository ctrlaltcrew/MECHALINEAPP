import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/theme_provider.dart';
import '../utils/constants.dart';

class MechanicBottomNav extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const MechanicBottomNav({
    Key? key,
    required this.currentIndex,
    required this.onTap,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return Container(
      decoration: BoxDecoration(
        color:
            themeProvider.isDarkMode ? const Color(0xFF2D2D2D) : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              Expanded(
                child: _buildNavItem(
                  context,
                  icon: Icons.dashboard,
                  label: 'Dashboard',
                  index: 0,
                  themeProvider: themeProvider,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  context,
                  icon: Icons.work,
                  label: 'Active Job',
                  index: 1,
                  themeProvider: themeProvider,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  context,
                  icon: Icons.chat,
                  label: 'Chats',
                  index: 2,
                  themeProvider: themeProvider,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  context,
                  icon: Icons.history,
                  label: 'History',
                  index: 3,
                  themeProvider: themeProvider,
                ),
              ),
              Expanded(
                child: _buildNavItem(
                  context,
                  icon: Icons.person,
                  label: 'Profile',
                  index: 4,
                  themeProvider: themeProvider,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required int index,
    required ThemeProvider themeProvider,
  }) {
    final isSelected = currentIndex == index;

    return InkWell(
      onTap: () => onTap(index),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primaryButton
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: isSelected
                  ? Colors.white
                  : (themeProvider.isDarkMode
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary),
              size: 22,
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : (themeProvider.isDarkMode
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary),
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
