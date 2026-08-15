import 'package:flutter/material.dart';
import 'package:mechaline/utils/constants.dart';

class AppLogo extends StatelessWidget {
  final double size;
  final bool showName;
  final MainAxisAlignment alignment;
  final bool clipCircle;

  const AppLogo({
    super.key,
    this.size = AppSizes.logoSize,
    this.showName = false,
    this.alignment = MainAxisAlignment.center,
    this.clipCircle = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget imageWidget = Image.asset(
      'assets/images/logo.jpg',
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return Icon(
          Icons.build_rounded,
          color: AppColors.primary,
          size: size * 0.7,
        );
      },
    );

    if (clipCircle) {
      imageWidget = ClipOval(child: imageWidget);
    }

    final logo = SizedBox(
      width: size,
      height: size,
      child: imageWidget,
    );

    if (!showName) return logo;

    return Row(
      mainAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        logo,
        const SizedBox(width: AppSpacing.sm),
        Text(
          AppConstants.appName,
          style: AppTextStyles.heading3.copyWith(
            color: isDark ? AppColors.darkText : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}


