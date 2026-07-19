# MechaLine Color Palette Update

## 🎨 New Brand Color Palette

The MechaLine app has been updated with a new, cohesive brand color palette that provides a modern, professional look throughout the application.

### Official Brand Colors

| Color | Hex Code | Usage | Variable Name |
|-------|----------|-------|---------------|
| 🔴 **Red** | `#E30613` | Primary (Logo, highlights, CTAs) | `AppColors.primary` |
| ⚫ **Dark Gray** | `#2C2C2C` | Secondary (Backgrounds, text) | `AppColors.secondary` |
| 🔵 **Electric Blue** | `#008CFF` | Accents (Links, buttons, info) | `AppColors.accent` |
| 🟠 **Orange** | `#FF6A00` | Alternative Accent (Warnings, pending states) | `AppColors.accentOrange` |
| ⚪ **White** | `#FFFFFF` | Contrast, clean UI | `AppColors.lightBackground` |

### Status Colors

The palette also includes semantic status colors that align with the brand:

- **Success**: `#22C55E` (Green) - `AppColors.success`
- **Error**: `#E30613` (Brand Red) - `AppColors.error`
- **Warning**: `#FF6A00` (Brand Orange) - `AppColors.warning`
- **Info**: `#008CFF` (Brand Electric Blue) - `AppColors.info`

## 📁 Files Updated

### Core Configuration
- **`lib/utils/constants.dart`**: Updated `AppColors` class with new brand palette

### Screens Updated

#### Client Screens
- **`lib/screens/client/client_active_request_screen.dart`**
  - Replaced pending/orange status indicators with `AppColors.accentOrange`
  - Replaced accepted/blue states with `AppColors.accent`
  - Replaced success/green states with `AppColors.success`
  - Replaced error/red states with `AppColors.error`

- **`lib/screens/client/client_chat_screen.dart`**
  - Updated chat bubble colors
  - Updated recording indicator colors
  - Updated action button colors

- **`lib/screens/client/client_payment_history_screen.dart`**
  - Updated payment status colors
  - Updated refunded status to use `AppColors.accentOrange`

- **`lib/screens/client/client_chats_list_screen.dart`**
  - Updated error state colors

#### Common Screens
- **`lib/screens/common/fare_agreement_screen.dart`**
  - Updated fare status indicators (green → `AppColors.success`, orange → `AppColors.accentOrange`)
  - Updated info boxes to use `AppColors.accent` (Electric Blue)
  - Updated button colors to match brand palette
  - Updated text colors for better readability

#### Mechanic Screens
- **`lib/screens/mechanic/mechanic_active_job_screen.dart`**
  - Updated fare proposal colors
  - Updated status indicators
  - Updated action buttons (accept, reject, counter-offer)
  - Updated calculation helpers to use brand colors

#### Auth Screens
- **`lib/screens/auth/login_screen.dart`**
  - Updated link colors to `AppColors.accent`

- **`lib/screens/auth/register_screen.dart`**
  - Updated link colors to `AppColors.accent`

#### Widgets
- **`lib/widgets/mechanic_bottom_nav.dart`**
  - Updated navigation bar colors
  - Updated selected item indicator to use `AppColors.accent`
  - Updated background colors to use brand palette

## 🎯 Color Usage Guidelines

### When to Use Each Color

#### Primary Red (`#E30613`)
- Main call-to-action buttons
- Logo and branding elements
- Primary highlights
- Error states

#### Dark Gray (`#2C2C2C`)
- Dark mode backgrounds
- Primary text on light backgrounds
- Card backgrounds in dark mode
- Secondary UI elements

#### Electric Blue (`#008CFF`)
- Links and hyperlinks
- Info boxes and notifications
- Accepted/confirmed states
- Secondary action buttons
- Selected navigation items

#### Orange (`#FF6A00`)
- Pending states
- Warning indicators
- Counter-offer actions
- Alternative CTAs

#### White (`#FFFFFF`)
- Light mode backgrounds
- Text on dark backgrounds
- Card backgrounds in light mode
- Clean, minimal surfaces

### Before and After Examples

#### Fare Status Indicators
**Before:**
```dart
color: Colors.green[50]  // Success state
color: Colors.orange[50] // Pending state
color: Colors.blue[50]   // Info state
```

**After:**
```dart
color: AppColors.success.withOpacity(0.1)      // Success state
color: AppColors.accentOrange.withOpacity(0.1) // Pending state
color: AppColors.accent.withOpacity(0.1)       // Info state
```

#### Action Buttons
**Before:**
```dart
backgroundColor: Colors.blue
backgroundColor: Colors.green
backgroundColor: Colors.orange
backgroundColor: Colors.red
```

**After:**
```dart
backgroundColor: AppColors.accent        // Info/secondary actions
backgroundColor: AppColors.success       // Positive actions
backgroundColor: AppColors.accentOrange  // Warning/pending actions
backgroundColor: AppColors.error         // Destructive actions
```

## 🔄 Migration Notes

- All hardcoded `Colors.blue`, `Colors.green`, `Colors.orange`, and `Colors.red` have been systematically replaced with branded color constants
- Dark mode and light mode themes now use consistent brand colors
- Grey colors remain for neutral UI elements (borders, disabled states, etc.)
- The changes are backward compatible - the app structure remains unchanged

## ✅ Benefits

1. **Brand Consistency**: Unified color palette across all screens
2. **Professional Look**: Cohesive, modern design language
3. **Better UX**: Clear visual hierarchy with semantic color usage
4. **Maintainability**: Centralized color definitions make future updates easier
5. **Accessibility**: Colors chosen for good contrast and readability

## 🧪 Testing Recommendations

1. Test light and dark mode transitions
2. Verify color contrast meets accessibility standards
3. Check status indicators are clearly distinguishable
4. Test on different screen sizes and devices
5. Validate button states (normal, pressed, disabled)

## 📝 Future Enhancements

Consider adding these to the color palette:
- Gradient definitions for premium features
- Color variants for hover states (web version)
- Additional semantic colors (e.g., `AppColors.highlight`, `AppColors.muted`)
- Theme presets for special events/seasons

---

**Updated:** January 25, 2026  
**Version:** 1.0.0  
**Author:** MechaLine Development Team
