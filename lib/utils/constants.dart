import 'package:flutter/material.dart';

/// ----------------------------
/// App Colors - MechaLine Brand Palette
/// ----------------------------
class AppColors {
  // Primary brand colors - MechaLine official palette
  static const Color primary =
      Color(0xFFE30613); // 🔴 Red - Primary (Logo, highlights)
  static const Color secondary =
      Color(0xFF2C2C2C); // ⚫ Dark Gray - Secondary (Backgrounds, text)
  static const Color accent =
      Color(0xFF008CFF); // 🔵 Electric Blue - Accents (Links, buttons)
  static const Color accentOrange =
      Color(0xFFFF6A00); // 🟠 Orange - Alternative Accent

  // Status colors
  static const Color success = Color(0xFF22C55E);
  static const Color error = Color(0xFFE30613); // Using brand primary red
  static const Color warning = Color(0xFFFF6A00); // Using brand orange
  static const Color info = Color(0xFF008CFF); // Using brand electric blue

  // Background colors
  static const Color lightBackground = Color(0xFFFFFFFF); // ⚪ White - Clean UI
  static const Color darkBackground = Color(0xFF2C2C2C); // ⚫ Dark Gray

  // App bar colors
  static const Color lightAppBar = Color(0xFFFFFFFF);
  static const Color darkAppBar = Color(0xFF2C2C2C);

  // Text colors
  static const Color lightText =
      Color(0xFF2C2C2C); // Dark Gray on light background
  static const Color darkText = Color(0xFFFFFFFF); // White on dark background
  static const Color lightTextSecondary = Color(0xFF6B7280);
  static const Color darkTextSecondary = Color(0xFFD1D5DB);

  // Border colors
  static const Color lightBorder = Color(0xFFE5E7EB);
  static const Color darkBorder = Color(0xFF374151);

  // Card colors
  static const Color lightCard = Color(0xFFFFFFFF);
  static const Color darkCard = Color(0xFF2C2C2C);
}

/// ----------------------------
/// App Text Styles
/// ----------------------------
class AppTextStyles {
  static const TextStyle heading1 =
      TextStyle(fontSize: 28, fontWeight: FontWeight.bold);

  static const TextStyle heading2 =
      TextStyle(fontSize: 24, fontWeight: FontWeight.bold);

  static const TextStyle heading3 =
      TextStyle(fontSize: 20, fontWeight: FontWeight.w600);

  static const TextStyle subtitle =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w500);

  static const TextStyle body =
      TextStyle(fontSize: 14, fontWeight: FontWeight.normal);

  static const TextStyle caption =
      TextStyle(fontSize: 12, fontWeight: FontWeight.normal);

  static const TextStyle button =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
}

/// ----------------------------
/// App Constants (Firebase-based)
/// ----------------------------
class AppConstants {
  static const String appName = 'MechaLine';
  static const String appVersion = '1.0.0';
  static const String appTagline = 'Connect with mechanics on-demand';
  static const String isDarkModeKey = 'is_dark_mode';

  // User types (Firebase / Firestore)
  static const String userTypeClient = 'client';
  static const String userTypeMechanic = 'mechanic';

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
