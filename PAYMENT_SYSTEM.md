# Payment Tracking System

## Overview
The payment tracking system tracks both client spending and mechanic earnings, with full preparation for payment gateway integrations (EasyPaisa, JazzCash, Bank Transfer, etc.).

## Features

### 1. **Total Spent & Earnings Tracking**
- Added `totalSpent` field to User model for clients
- Added `totalEarnings` field to User model for mechanics
- Automatically updates when service requests are completed
- Displays in both client and mechanic profile dashboards

### 2. **Payment Service** (`lib/services/payment_service.dart`)
Complete payment management service with:

#### Core Functions:
- `updateClientTotalSpent()` - Updates user's total_spent field
- `updateMechanicTotalEarnings()` - Updates mechanic's total_earnings field
- `recordPayment()` - Records payment transaction and updates both client & mechanic
- `getClientPaymentHistory()` - Real-time stream of client payment history
- `getMechanicPaymentHistory()` - Real-time stream of mechanic earnings history
- `getClientTotalSpent()` - Fetch current total spent for client
- `getMechanicTotalEarnings()` - Fetch current total earnings for mechanic
- `calculateTotalSpentFromRequests()` - Calculate client spending from service requests (fallback)
- `calculateTotalEarningsFromRequests()` - Calculate mechanic earnings from service requests (fallback)
- `syncClientTotalSpent()` - One-time migration/sync function for clients
- `syncMechanicTotalEarnings()` - One-time migration/sync function for mechanics

#### Payment Methods Supported:
- Cash (default)
- EasyPaisa (ready for integration)
- JazzCash (ready for integration)
- Bank Transfer (ready for integration)
- Credit/Debit Card (ready for integration)

### 3. **Payment History Screens**

#### Client: Payment History Screen (`lib/screens/client/client_payment_history_screen.dart`)
- Total spent header with gradient
- List of all payment transactions
- Payment method icons and status indicators
- Transaction details modal
- Empty state for new users

#### Mechanic: Earnings Screen (`lib/screens/mechanic/mechanic_earnings_screen.dart`)
- Total earnings header with green gradient
- List of all received payments
- Payment method and status badges
- Earning details modal
- Empty state for new mechanics

### 4. **Auto-Recording on Completion**
When a mechanic completes a service request, the system automatically:
1. Records payment in `payments` collection
2. Updates client's `total_spent` field
3. Updates mechanic's `total_earnings` field
4. Creates transaction history for both parties

## Database Structure

### User Document
```json
{
  "id": "user_id",
  "name": "John Doe",
  "user_type": "client",
  "total_spent": 5000.0,
  // ... other fields
}
```

### Mechanic Document
```json
{
  "id": "mechanic_id",
  "name": "Ahmad Ali",
  "user_type": "mechanic",
  "total_earnings": 5000.0,
  // ... other fields
}
```

### Payment Document (new collection: `payments`)
```json
{
  "id": "payment_id",
  "client_id": "user_id",
  "service_request_id": "request_id",
  "amount": 1500.0,
  "payment_method": "cash",
  "transaction_id": "TXN123456",
  "mechanic_id": "mechanic_id",
  "status": "completed",
  "created_at": "2026-01-13T...",
  "metadata": {
    "service_title": "Engine Repair",
    "completed_at": "2026-01-13T..."
  }
}
```

## How It Works

### Current Flow (Cash Payments)
1. Client creates service request
2. Mechanic accepts and works on vehicle
3. Mechanic marks as "completed" with final_cost
4. System automatically:
   - Creates payment record (method: "cash")
   - Updates client's total_spent
   - Updates mechanic's total_earnings
   - Sends completion notification

### Future Flow (Payment Gateway Integration)

#### For EasyPaisa/JazzCash:
1. Before marking as completed, mechanic enters final cost
2. Client receives payment request notification
3. Client selects payment method (EasyPaisa/JazzCash)
4. App initiates payment gateway SDK
5. User completes payment in app/mobile wallet
6. Payment gateway returns transaction_id
7. System records payment with transaction details
8. Updates total_spent automatically

#### For Bank Transfer:
1. Mechanic provides bank account details
2. Client transfers amount
3. Client uploads proof/enters transaction reference
4. System records payment with reference
5. Updates total_spent after verification

## Integration Points

### Payment Gateway Integration (To Do)

#### EasyPaisa Integration:
```dart
// In payment_service.dart - initiateEasyPaisaPayment()
// TODO: Add EasyPaisa SDK
// 1. Initialize EasyPaisa merchant account
// 2. Call payment API with amount and order details
// 3. Handle callback/redirect
// 4. Verify payment status
// 5. Record payment with transaction_id
```

#### JazzCash Integration:
Similar flow to EasyPaisa

#### Bank Transfer:
- Provide mechanic/admin bank details
- Accept transaction reference from client
- Optional: Integrate with bank API for verification

## UI Components

### Client Profile - Stats Card
- Shows "Total Spent" with real-time updates
- Displays "Sync Payment History" button if data needs migration
- Auto-calculates from completed service requests

### Mechanic Profile - Stats Card
- Shows "Total Earnings" with real-time updates
- Displays "Sync Earnings History" button if data needs migration
- Auto-calculates from completed jobs

### Client: Payment History Screen
Access via: Profile → Settings → Payment History
- Total spent header
- Chronological list of transactions
- Status indicators (completed, pending, failed, refunded)
- Payment method badges
- Transaction details modal

### Mechanic: Earnings Screen
Access via: Profile → Settings → My Earnings
- Total earnings header with green gradient
- Chronological list of received payments
- Status indicators and payment method badges
- Earning details modal
- Shows positive amounts (+Rs) in green

## Testing

### Manual Testing Steps:
1. ✅ Create service request as client
2. ✅ Accept and complete as mechanic (with final_cost)
3. ✅ Check client profile - total spent should update
4. ✅ Check mechanic profile - total earnings should update
5. ✅ View client payment history - transaction should appear
6. ✅ View mechanic earnings - payment should appear
7. ✅ Test sync buttons if total_spent/total_earnings are 0

### Migration for Existing Data:

**For Clients** with existing completed requests but no total_spent:
1. Sync button appears in profile stats
2. Click "Sync Payment History"
3. System calculates total from all completed requests
4. Updates user's total_spent field

**For Mechanics** with existing completed jobs but no total_earnings:
1. Sync button appears in profile stats
2. Click "Sync Earnings History"
3. System calculates total from all completed jobs
4. Updates mechanic's total_earnings field

## Firestore Security Rules

Add these rules to `firestore.rules`:

```javascript
// Payment collection rules
match /payments/{paymentId} {
  // Clients can read their own payments
  allow read: if request.auth != null && 
    request.auth.uid == resource.data.client_id;
  
  // Mechanics can read payments they received
  allow read: if request.auth != null && 
    request.auth.uid == resource.data.mechanic_id;
  
  // Only system (admin) can write payments
  // In production, restrict to server-side or cloud functions
  allow write: if request.auth != null;
}
```

## Next Steps for Full Implementation

### Phase 1: Payment Gateway Integration
1. Register merchant accounts with EasyPaisa/JazzCash
2. Get API credentials and SDKs
3. Implement payment initiation functions
4. Add payment confirmation flow
5. Handle payment callbacks

### Phase 2: Payment Request Flow
1. Add "Request Payment" button for mechanics
2. Create payment request notifications
3. Show payment options to client
4. Handle payment confirmation UI

### Phase 3: Dispute & Refund System
1. Add dispute button for clients
2. Implement refund workflow
3. Admin panel for dispute resolution

### Phase 4: Reporting
1. Monthly spending reports
2. Payment analytics
3. Export payment history

## Code Files Modified/Created

### New Files:
- `lib/services/payment_service.dart` - Payment management service
- `lib/screens/client/client_payment_history_screen.dart` - Client payment history UI
- `lib/screens/mechanic/mechanic_earnings_screen.dart` - Mechanic earnings UI
- `PAYMENT_SYSTEM.md` - This documentation

### Modified Files:
- `lib/models/user.dart` - Added totalSpent and totalEarnings fields
- `lib/screens/client/client_profile_screen.dart` - Added payment tracking and sync
- `lib/screens/mechanic/mechanic_profile_screen.dart` - Added earnings tracking and sync
- `lib/services/service_request_service.dart` - Auto-record payments on completion

## Summary

The payment tracking system is now **fully functional** for cash payments and **fully prepared** for EasyPaisa, JazzCash, and bank integration for **both clients and mechanics**! 

**What Works Now:**
- ✅ Clients see total spent in profile
- ✅ Mechanics see total earnings in profile
- ✅ Automatic payment recording on job completion
- ✅ Payment history for clients
- ✅ Earnings history for mechanics
- ✅ Sync functionality for existing data
- ✅ Real-time updates for all payment data

When EasyPaisa, JazzCash, or bank APIs are available:
1. Update `initiateEasyPaisaPayment()` in payment_service.dart
2. Add SDK dependencies to pubspec.yaml
3. Create payment UI flow in mechanic completion screen
4. Test end-to-end payment flow

All the data structures, service methods, and UI components are in place and working perfectly for both clients and mechanics! 🚀💰
