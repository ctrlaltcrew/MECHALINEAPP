import 'package:flutter/material.dart';

/// ----------------------------
/// App Colors - MechaLine / Machaline Figma palette
/// ----------------------------
class AppColors {
  // Brand / Figma palette
  static const Color primary = Color(0xFFE30613); // Logo, links, accents (Red)
  static const Color primaryButton = Color(0xFF1C1C1C); // Primary Figma CTA dark buttons
  static const Color secondary = Color(0xFF2C2C2C);
  static const Color accent = Color(0xFF008CFF);
  static const Color accentOrange = Color(0xFFFF6A00);

  // Status colors
  static const Color success = Color(0xFF22C55E);
  static const Color error = Color(0xFFE30613);
  static const Color warning = Color(0xFFFF6A00);
  static const Color info = Color(0xFF008CFF);

  // Figma Surfaces
  static const Color lightBackground = Color(0xFFF5F5F5); // Figma exact screen background
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color darkBackground = Color(0xFF1A1A1A);
  static const Color lightAppBar = Color(0xFFF5F5F5);
  static const Color darkAppBar = Color(0xFF1A1A1A);

  // Text
  static const Color textPrimary = Color(0xFF1E1E1E); // Figma exact text primary
  static const Color lightText = Color(0xFF1E1E1E);
  static const Color darkText = Color(0xFFFFFFFF);
  static const Color lightTextSecondary = Color(0xFF6B7280);
  static const Color darkTextSecondary = Color(0xFFD1D5DB);

  // Borders & cards
  static const Color lightBorder = Color(0xFFE8E8E8);
  static const Color darkBorder = Color(0xFF374151);
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color darkCard = Color(0xFF2C2C2C);
}

/// ----------------------------
/// Spacing, radius, sizes (Figma tokens)
/// ----------------------------
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

class AppRadius {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double frame = 30; // Figma frame corner radius
  static const double buttonPill = 65; // Figma CTA button pill radius
  static const double pill = 999;
}

class AppSizes {
  static const double buttonHeight = 55; // Figma button height
  static const double inputHeight = 56;
  static const double logoSize = 43;
  static const double logoSizeLarge = 80;
}

class AppShadows {
  static List<BoxShadow> card(bool isDark) => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
          blurRadius: 16,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> soft(bool isDark) => [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
          blurRadius: 10,
          offset: const Offset(0, 2),
        ),
      ];
}

/// ----------------------------
/// App Text Styles
/// ----------------------------
class AppTextStyles {
  static const TextStyle heading1 = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.5,
  );

  static const TextStyle heading2 = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );

  static const TextStyle heading3 = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );

  static const TextStyle authTitle = TextStyle(
    fontSize: 35,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );

  static const TextStyle fieldLabel = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.2,
  );

  static const TextStyle button = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );

  static const TextStyle link = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: AppColors.primary,
  );
}

/// ----------------------------
/// App Constants (Firebase-based)
/// ----------------------------
class AppConstants {
  static const String appName = 'MechaLine';
  static const String appVersion = '1.0.0';
  static const String appTagline =
      'Find Your Trusted Mechanics Through MechaLine Platform';
  static const String isDarkModeKey = 'is_dark_mode';

  // User types (Firebase / Firestore)
  static const String userTypeClient = 'client';
  static const String userTypeMechanic = 'mechanic';
  static const String userTypeAdmin = 'admin';

  // Service status (Firestore)
  static const String statusPending = 'pending';
  static const String statusAccepted = 'accepted';
  static const String statusInProgress = 'in_progress';
  static const String statusCompleted = 'completed';
  static const String statusCancelled = 'cancelled';

  // SharedPreferences keys
  static const String tokenKey = 'auth_token';
  static const String userIdKey = 'user_id';
  static const String userTypeKey = 'user_type';

  // Default Location - Haripur, Pakistan
  // This is used as the initial map position before GPS location is obtained
  static const double defaultLatitude = 33.9946;
  static const double defaultLongitude = 72.9346;
  static const String defaultLocationName = 'Haripur, Pakistan';
  static const double defaultMapZoom = 14.0;

  // Cargo Pricing (Pakistani Standard Rates)
  static const double cargoBaseFare = 200.0; // PKR - Starting charge
  static const double cargoPerKmRate = 15.0; // PKR per kilometer
  static const double cargoMinimumCharge = 300.0; // PKR - Minimum total
  static const double cargoMaxDistance = 100.0; // km - Maximum service distance
}

/// ----------------------------
/// Cargo Pricing Calculator
/// ----------------------------
class CargoPricing {
  /// Calculate cargo price based on distance (Pakistani standard rates)
  static double calculateCargoPrice(double distanceKm) {
    if (distanceKm <= 0) return AppConstants.cargoMinimumCharge;
    if (distanceKm > AppConstants.cargoMaxDistance) {
      distanceKm = AppConstants.cargoMaxDistance;
    }

    final calculated =
        AppConstants.cargoBaseFare + (distanceKm * AppConstants.cargoPerKmRate);
    return calculated < AppConstants.cargoMinimumCharge
        ? AppConstants.cargoMinimumCharge
        : calculated;
  }

  /// Format cargo price with currency
  static String formatPrice(double price) {
    return 'PKR ${price.toStringAsFixed(0)}';
  }

  /// Get price breakdown string
  static String getPriceBreakdown(double distanceKm) {
    final price = calculateCargoPrice(distanceKm);
    return 'Base: PKR ${AppConstants.cargoBaseFare.toStringAsFixed(0)} + '
        '${distanceKm.toStringAsFixed(1)} km × PKR ${AppConstants.cargoPerKmRate.toStringAsFixed(0)}/km = '
        '${formatPrice(price)}';
  }
}
