# Cargo Service Feature

## Overview
Added a comprehensive cargo/transport service feature that allows mechanics to offer cargo services and clients to request them. Pricing is automatically calculated based on distance using Pakistani standard rates.

## Implementation Details

### 1. **User Model Updates** (`lib/models/user.dart`)
Added `offersCargo` field to mechanic profiles:
- **Field**: `bool? offersCargo` - Indicates if mechanic offers cargo/transport service
- Integrated into `fromMap()`, `toMap()`, and `copyWith()` methods
- Saved to Firestore as `offers_cargo`

### 2. **ServiceRequest Model Updates** (`lib/models/service_request.dart`)
Added cargo-related fields:
- **`needsCargo`**: `bool` - Whether client needs cargo service (default: false)
- **`cargoDistance`**: `double?` - Distance for cargo pricing calculation
- Integrated into all model methods (fromMap, toMap, copyWith)
- Saved to Firestore as `needs_cargo` and `cargo_distance`

### 3. **Cargo Pricing System** (`lib/utils/constants.dart`)

#### Constants (Pakistani Standard Rates):
```dart
cargoBaseFare = 200.0 PKR      // Starting charge
cargoPerKmRate = 15.0 PKR      // Per kilometer rate
cargoMinimumCharge = 300.0 PKR // Minimum total
cargoMaxDistance = 100.0 km    // Maximum service distance
```

#### CargoPricing Class:
- `calculateCargoPrice(double distanceKm)` - Calculates total price
- `formatPrice(double price)` - Returns formatted "PKR XXX"
- `getPriceBreakdown(double distanceKm)` - Returns detailed breakdown string

**Formula**: `Base Fare + (Distance × Per Km Rate)`, minimum 300 PKR

**Example Calculations**:
- 2 km: PKR 300 (minimum charge)
- 5 km: PKR 275 → PKR 300 (minimum applies)
- 10 km: PKR 350 (200 + 10×15)
- 20 km: PKR 500 (200 + 20×15)
- 50 km: PKR 950 (200 + 50×15)

### 4. **Mechanic Profile Screen** (`lib/screens/mechanic/mechanic_profile_screen.dart`)

#### Added Cargo Toggle:
- New `_offersCargo` state variable
- Switch in Settings section (after Notifications)
- Icon: `Icons.local_shipping`
- Loads from Firestore profile (`offers_cargo`)
- Saves updates instantly to Firestore

**UI Location**: Profile → Settings Tab → Cargo Service toggle

**User Feedback**:
- ON: "Cargo service enabled - Clients can now request cargo transport"
- OFF: "Cargo service disabled"

### 5. **Client Request Service Screen** (`lib/screens/client/client_request_service_screen.dart`)

#### Added Cargo Selection UI:
- New `_needsCargo` state variable
- Prominent cargo service toggle card
- Visual feedback when enabled (orange border)
- Informational message about cargo mechanics
- Icon: `Icons.local_shipping`

**Features**:
- Switch to enable/disable cargo request
- Shows pricing info when enabled
- Passes `needsCargo` and `cargoDistance` to service creation

**UI Location**: Request Service → After schedule selection, before images

### 6. **Service Creation** (`lib/services/service_request_service.dart`)

Updated `createServiceRequest()` method:
- Added `needsCargo` parameter (default: false)
- Added `cargoDistance` parameter (optional)
- Saves to Firestore with cargo data

### 7. **Client Dashboard** (`lib/screens/client/client_dashboard_screen.dart`)

#### Mechanic Details Bottom Sheet:
- Shows "Cargo Service" badge (orange chip) if mechanic offers cargo
- Icon: truck icon with "Cargo Service" label
- Displayed alongside other service chips (skills)

**Visual Indicator**:
```dart
Chip(
  avatar: Icon(Icons.local_shipping),
  label: Text('Cargo Service'),
  backgroundColor: Colors.orange,
)
```

### 8. **Client Active Request Screen** (`lib/screens/client/client_active_request_screen.dart`)

#### Cargo Info Display:
Shows cargo details for requests with `needsCargo = true`:
- Orange container with truck icon
- "Cargo Service Required" label
- Estimated price using `CargoPricing.calculateCargoPrice()`
- Format: "Estimated: PKR XXX"

**UI Location**: Active Request → Below request description, above fare section

## User Flows

### Mechanic Flow:
1. Open **Profile** screen
2. Navigate to **Settings** tab
3. Toggle **Cargo Service** switch
4. Confirmation message appears
5. Status saved to Firestore instantly
6. Mechanic now visible to cargo-requesting clients

### Client Flow (Requesting Cargo):
1. Navigate to **Request Service** screen
2. Fill service title and description
3. Toggle **Need Cargo Service?** switch ON
4. See informational message about cargo mechanics
5. Submit request
6. Only mechanics with `offersCargo = true` will see the request
7. View cargo info in **Active Request** screen

### Client Flow (Discovering Cargo Mechanics):
1. View **Dashboard** map with mechanic markers
2. Tap mechanic marker or list item
3. View mechanic details bottom sheet
4. See **orange "Cargo Service" badge** if offered
5. Can directly contact or request service

## Database Schema

### users Collection:
```firestore
{
  "offers_cargo": boolean,  // Mechanic's cargo service status
  // ... other fields
}
```

### serviceRequests Collection:
```firestore
{
  "needs_cargo": boolean,      // Client needs cargo service
  "cargo_distance": number,    // Distance for pricing (km)
  // ... other fields
}
```

## Pricing Examples

| Distance | Calculation | Total |
|----------|------------|-------|
| 1 km | 200 + (1 × 15) = 215 → 300 (min) | PKR 300 |
| 5 km | 200 + (5 × 15) = 275 → 300 (min) | PKR 300 |
| 10 km | 200 + (10 × 15) = 350 | PKR 350 |
| 20 km | 200 + (20 × 15) = 500 | PKR 500 |
| 50 km | 200 + (50 × 15) = 950 | PKR 950 |
| 100 km | 200 + (100 × 15) = 1700 | PKR 1,700 |
| >100 km | Capped at 100 km calculation | PKR 1,700 |

## Visual Design

### Colors:
- **Cargo badge/indicators**: Orange (`Colors.orange`)
- **Info messages**: Orange with 10% opacity background
- **Icons**: `Icons.local_shipping` (truck icon)

### Styling:
- Consistent use of rounded corners (8-12px)
- Clear visual hierarchy with borders
- Informational messages with icon + text layout

## Testing Checklist

### Mechanic Side:
- [ ] Toggle cargo service ON in profile
- [ ] Verify saved to Firestore (`offers_cargo: true`)
- [ ] Toggle cargo service OFF
- [ ] Verify saved to Firestore (`offers_cargo: false`)
- [ ] Cargo badge shows in client's mechanic discovery

### Client Side:
- [ ] See cargo toggle in request service screen
- [ ] Enable cargo service toggle
- [ ] Submit request with cargo enabled
- [ ] Verify saved to Firestore with `needs_cargo: true`
- [ ] View cargo info in active request screen
- [ ] See cargo pricing estimate
- [ ] View mechanic offering cargo (orange badge)
- [ ] Submit request without cargo
- [ ] Verify `needs_cargo: false` in Firestore

### Pricing:
- [ ] Verify minimum charge (PKR 300) for short distances
- [ ] Calculate price for 10 km: PKR 350
- [ ] Calculate price for 50 km: PKR 950
- [ ] Verify max distance cap (100 km)

## Future Enhancements

1. **Dynamic Distance Calculation**:
   - Let client select pickup and drop-off locations
   - Calculate actual distance for accurate pricing
   - Show route on map

2. **Cargo Details**:
   - Weight/size specifications
   - Vehicle type requirements (pickup, truck, etc.)
   - Multiple stops support

3. **Advanced Pricing**:
   - Time-based pricing (peak hours)
   - Weight-based surcharges
   - Waiting time charges
   - Fuel surcharges

4. **Mechanic Filtering**:
   - Filter dashboard to show only cargo-enabled mechanics
   - Sort by cargo price
   - Show cargo vehicle types

5. **Real-time Updates**:
   - Live tracking for cargo transport
   - ETA updates
   - Route optimization

6. **Payment Integration**:
   - Automatic cargo price calculation in fare proposal
   - Separate cargo charges in invoice
   - Payment breakdown

7. **Reviews & Ratings**:
   - Separate cargo service ratings
   - Cargo-specific reviews
   - Reliability metrics

## Notes

- Cargo distance currently defaults to 5 km when enabled
- Can be enhanced to use actual Google Maps distance calculation
- Mechanics must manually enable cargo service in their profile
- Clients can see cargo availability before requesting
- Pricing follows Pakistani transport industry standards
- All prices in PKR (Pakistani Rupees)

## Related Files
- `lib/models/user.dart` - User model with cargo field
- `lib/models/service_request.dart` - Service request with cargo fields
- `lib/utils/constants.dart` - Cargo pricing constants and calculator
- `lib/screens/mechanic/mechanic_profile_screen.dart` - Mechanic cargo toggle
- `lib/screens/client/client_request_service_screen.dart` - Client cargo selection
- `lib/screens/client/client_dashboard_screen.dart` - Cargo badge display
- `lib/screens/client/client_active_request_screen.dart` - Cargo info display
- `lib/services/service_request_service.dart` - Service creation with cargo
