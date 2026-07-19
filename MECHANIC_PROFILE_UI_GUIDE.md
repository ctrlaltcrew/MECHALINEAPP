# Mechanic Profile UI - Quick Visual Reference

## Before & After Summary

### ❌ REMOVED (Gradient-Heavy Design)
```dart
// Triple gradient background
Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [AppColors.primary, AppColors.accent, AppColors.secondary],
    ),
  ),
)

// Gradient overlay
Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [Colors.black.withOpacity(0.1), Colors.transparent],
    ),
  ),
)

// Gradient camera button
Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [AppColors.accent, AppColors.primary],
    ),
  ),
)

// Glassmorphism status badge
Container(
  decoration: BoxDecoration(
    color: Colors.white.withOpacity(0.25),
    border: Border.all(color: Colors.white.withOpacity(0.3)),
  ),
)

// Gradient cards with heavy shadows
Container(
  decoration: BoxDecoration(
    gradient: LinearGradient(...),
    boxShadow: [BoxShadow(color: color.withOpacity(0.4), blurRadius: 20)],
  ),
)
```

### ✅ ADDED (Clean Professional Design)
```dart
// Solid color background
Container(
  color: AppColors.primary,
)

// Clean avatar with white border
Container(
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    border: Border.all(color: Colors.white, width: 4),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withOpacity(0.15),
        blurRadius: 15,
      ),
    ],
  ),
)

// Solid color camera button
Container(
  decoration: BoxDecoration(
    color: AppColors.accent,
    shape: BoxShape.circle,
    border: Border.all(color: Colors.white, width: 3),
  ),
)

// Solid color status badge
Container(
  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
  decoration: BoxDecoration(
    color: _isAvailable ? AppColors.success : Colors.grey[600],
    borderRadius: BorderRadius.circular(20),
  ),
)

// Clean cards with subtle borders
Card(
  elevation: 0,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: BorderSide(
      color: isDarkMode ? Colors.grey[800]! : Colors.grey[200]!,
      width: 1,
    ),
  ),
)

// Solid color icon containers
Container(
  padding: EdgeInsets.all(10),
  decoration: BoxDecoration(
    color: AppColors.primary.withOpacity(0.1),
    borderRadius: BorderRadius.circular(10),
  ),
)

// Clean buttons
ElevatedButton(
  style: ElevatedButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    ),
  ),
)

// Standard FilterChips
FilterChip(
  selected: isSelected,
  backgroundColor: isDarkMode ? Colors.grey[800] : Colors.grey[100],
  selectedColor: AppColors.primary.withOpacity(0.15),
  checkmarkColor: AppColors.primary,
)
```

## Color Application Guide

### Header
- Background: `AppColors.primary` (solid red #E30613)
- Avatar border: `Colors.white` (4px width)
- Camera button: `AppColors.accent` (solid blue #008CFF)
- Name text: `Colors.white`
- Status badge: `AppColors.success` or `Colors.grey[600]`

### Cards

#### All Cards (Consistent Style)
```dart
Card(
  elevation: 0,  // Flat design
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: BorderSide(
      color: isDarkMode ? Colors.grey[800]! : Colors.grey[200]!,
      width: 1,
    ),
  ),
)
```

#### Icon Containers
- Stats: Color at 10% opacity (e.g., `AppColors.success.withOpacity(0.1)`)
- Info: `AppColors.primary.withOpacity(0.1)`
- Skills: `AppColors.accent.withOpacity(0.1)`
- Location: `AppColors.success.withOpacity(0.1)`

### Buttons
- Save: `AppColors.primary` background, white text
- Logout: `AppColors.error` background, white text
- All buttons: `elevation: 0`, `borderRadius: 12`

### Skills Chips
- Unselected: `Colors.grey[800]` (dark) or `Colors.grey[100]` (light)
- Selected: `AppColors.primary.withOpacity(0.15)` with `AppColors.primary` border
- Checkmark: `AppColors.primary`

### Tab Bar
- Indicator: `Colors.white` (3px weight)
- Selected label: `Colors.white`
- Unselected label: `Colors.white70`

## Spacing & Sizing

### Border Radius
- Cards: `16px`
- Buttons: `12px`
- Input fields: `12px`
- Small elements (chips, badges): `12-20px`
- Icon containers: `10px`

### Padding
- Card content: `20px`
- Button content: `horizontal: 16, vertical: 6` (badges)
- Icon containers: `10px`
- ListView: `16px`

### Sizes
- Avatar: `radius: 56` (112px diameter)
- Camera button: `padding: 10px`, icon `size: 18`
- Section icons: `size: 20`
- Stat icons: `size: 28`
- Icon containers: `60x60` (stats)

### Typography
- Name (header): `fontSize: 26, fontWeight: w700`
- Section titles: `fontSize: 17, fontWeight: w700`
- Stat values: `fontSize: 20, fontWeight: w700`
- Stat labels: `fontSize: 12, fontWeight: w500`
- Status badge: `fontSize: 13, fontWeight: w600`
- Chip labels: `fontSize: 13, fontWeight: w500/w600`

## Dark Mode Differences

### Backgrounds
- Light: `Color(0xFFF8F9FA)` (off-white)
- Dark: `AppColors.darkBackground`

### Card Borders
- Light: `Colors.grey[200]`
- Dark: `Colors.grey[800]`

### Text
- Light primary: `AppColors.secondary` (#2C2C2C)
- Dark primary: `Colors.white`
- Light secondary: `Colors.grey[600]`
- Dark secondary: `Colors.grey[400]`

### Form Fields
- Light fill: `Colors.grey[100]`
- Dark fill: `Colors.grey[800]`

## Implementation Notes

1. **No Complex Shadows**: Use minimal shadows (blurRadius: 8-15) only where necessary
2. **Flat Design**: Set `elevation: 0` on all cards and buttons
3. **Consistent Borders**: Use 1px borders for cards, 3-4px for prominent elements
4. **Opacity for Subtlety**: Use 10-15% opacity for backgrounds, never for main content
5. **Material Widgets**: Prefer standard Flutter widgets (Card, FilterChip, ElevatedButton)
6. **Color Transparency**: Only use `.withOpacity()` for backgrounds and subtle effects

## Testing Colors
```dart
// Primary Red
AppColors.primary = const Color(0xFFE30613)

// Dark Gray
AppColors.secondary = const Color(0xFF2C2C2C)

// Electric Blue
AppColors.accent = const Color(0xFF008CFF)

// Orange
AppColors.accentOrange = const Color(0xFFFF6A00)

// Success Green (system color)
AppColors.success

// Error Red (system color)
AppColors.error
```

## Result
Professional, clean, minimal design with:
- ✅ Zero gradients
- ✅ Solid brand colors
- ✅ Clean shadows
- ✅ Consistent spacing
- ✅ Professional typography
- ✅ Excellent readability
- ✅ Fast performance
- ✅ Production-ready
