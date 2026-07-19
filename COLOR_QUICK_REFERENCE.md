```dart
// 🎨 MechaLine Brand Color Palette - Quick Reference
// Copy and paste these when coding

// ===== PRIMARY BRAND COLORS =====

AppColors.primary           // #E30613 - 🔴 Red (Logo, CTAs, highlights)
AppColors.secondary         // #2C2C2C - ⚫ Dark Gray (Backgrounds, text)
AppColors.accent            // #008CFF - 🔵 Electric Blue (Links, buttons)
AppColors.accentOrange      // #FF6A00 - 🟠 Orange (Alternative accent)

// ===== STATUS COLORS =====

AppColors.success           // #22C55E - ✅ Green (Success states)
AppColors.error             // #E30613 - ❌ Red (Error states, same as primary)
AppColors.warning           // #FF6A00 - ⚠️ Orange (Warnings, same as accentOrange)
AppColors.info              // #008CFF - ℹ️ Blue (Info, same as accent)

// ===== BACKGROUNDS =====

AppColors.lightBackground   // #FFFFFF - ⚪ White (Light mode)
AppColors.darkBackground    // #2C2C2C - ⚫ Dark Gray (Dark mode)

AppColors.lightCard         // #FFFFFF - Card in light mode
AppColors.darkCard          // #2C2C2C - Card in dark mode

AppColors.lightAppBar       // #FFFFFF - AppBar in light mode
AppColors.darkAppBar        // #2C2C2C - AppBar in dark mode

// ===== TEXT COLORS =====

AppColors.lightText         // #2C2C2C - Primary text (light mode)
AppColors.darkText          // #FFFFFF - Primary text (dark mode)

AppColors.lightTextSecondary    // #6B7280 - Secondary text (light mode)
AppColors.darkTextSecondary     // #D1D5DB - Secondary text (dark mode)

// ===== BORDERS =====

AppColors.lightBorder       // #E5E7EB - Borders (light mode)
AppColors.darkBorder        // #374151 - Borders (dark mode)

// ===== COMMON USAGE EXAMPLES =====

// ✅ Buttons
ElevatedButton(
  style: ElevatedButton.styleFrom(
    backgroundColor: AppColors.primary,      // Primary action
    // OR
    backgroundColor: AppColors.accent,       // Secondary action
    // OR
    backgroundColor: AppColors.success,      // Positive action
    // OR
    backgroundColor: AppColors.error,        // Destructive action
  ),
)

// ✅ Status Indicators
Container(
  color: AppColors.success.withOpacity(0.1),   // Success background
  // OR
  color: AppColors.accentOrange.withOpacity(0.1),  // Pending background
  // OR
  color: AppColors.accent.withOpacity(0.1),    // Info background
)

// ✅ Icons
Icon(Icons.check, color: AppColors.success)       // Success
Icon(Icons.close, color: AppColors.error)         // Error
Icon(Icons.warning, color: AppColors.accentOrange) // Warning
Icon(Icons.info, color: AppColors.accent)         // Info

// ✅ Text Links
Text(
  'Learn More',
  style: TextStyle(color: AppColors.accent),    // Always use accent for links
)

// ✅ Navigation Items
// Selected state
color: AppColors.accent

// Unselected state (light mode)
color: AppColors.lightTextSecondary

// Unselected state (dark mode)
color: AppColors.darkTextSecondary
```
