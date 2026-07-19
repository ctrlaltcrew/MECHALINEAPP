# Active Request Completion Feature

## Overview
This feature allows clients to properly close completed service requests and request additional services from other mechanics, addressing the issue where active requests remained visible after fare confirmation and work completion.

## Problem Solved
Previously, when both client and mechanic confirmed the fare and the work was completed, the request would remain in the client's active request dashboard, preventing them from requesting new services or seeing a clear dashboard state.

## Implementation

### Changes Made

#### 1. Active Request Filtering
**File**: `lib/screens/client/client_active_request_screen.dart`

- Added `archived` field check in the request filter
- Requests marked as `archived: true` are now excluded from active requests
- Filter logic:
  ```dart
  final archived = data['archived'] ?? false;
  if (archived == true) return false;
  ```

#### 2. Close Request Button
Added a new "Close & Request Another Service" button that appears when:
- Request status is `completed`
- Client is viewing their active request

**UI Location**: Below the "Rate Mechanic" button in the active request view

**Button Styling**:
- Green background (indicates completion)
- Full width
- Icon: check_circle
- Label: "Close & Request Another Service"

#### 3. Close Request Functionality
**Method**: `_closeRequestAndShowOptions()`

**Actions**:
1. Updates Firestore document with:
   ```dart
   {
     'archived': true,
     'archived_at': FieldValue.serverTimestamp()
   }
   ```

2. Shows success dialog with two options:
   - **Return to Dashboard**: Navigate back to main dashboard
   - **Request Another Service**: Navigate to service request screen

**Dialog Features**:
- Non-dismissible (requires user action)
- Success icon (green check)
- Clear messaging about completion
- Two action buttons for user choice

#### 4. Status Message Update
Updated the progress stepper message for completed requests:
- Changed from: `'✅ Service completed'`
- Changed to: `'✅ Service completed - Ready to close'`

This provides clearer guidance to users that action is needed.

## User Flow

### Scenario: Service Completion
1. Client and mechanic confirm fare
2. Mechanic completes work and updates status to "completed"
3. Client sees "Rate Mechanic" button (optional)
4. Client sees "Close & Request Another Service" button
5. Client clicks close button
6. Request is archived in Firestore
7. Dialog appears with options:
   - Go back to dashboard (see no active requests)
   - Request another service immediately

### Scenario: Multiple Service Requests
1. Client completes first service (as above)
2. Chooses "Request Another Service"
3. Navigated to request service screen
4. Can now request service from different mechanic
5. Previous request no longer blocks new requests

## Technical Details

### Database Changes
New fields added to `serviceRequests` collection:
- `archived` (boolean): Indicates if request is closed/archived
- `archived_at` (timestamp): When the request was archived

### Route Usage
Uses `AppRoutes` constants for navigation:
- `AppRoutes.clientDashboard`
- `AppRoutes.clientRequestService`

### Imports Added
```dart
import 'package:mechaline/utils/app_routes.dart';
```

## Benefits

1. **Clear Dashboard State**: After completing a service, clients can clear their active request view
2. **Multiple Requests**: Enables clients to request multiple services sequentially from different mechanics
3. **Better UX**: Clear call-to-action with success dialog guiding next steps
4. **Data Organization**: Archived requests separate from active ones in database
5. **Flexible Options**: Users can choose to return to dashboard or immediately request another service

## Future Enhancements

Potential improvements:
1. Add "View Archived Requests" in service history
2. Allow un-archiving requests within a time window
3. Add statistics on archived vs active requests
4. Implement request completion notifications
5. Add "Request Same Service Again" quick action

## Testing Checklist

- [ ] Complete a service request (fare confirmation + work done)
- [ ] Verify "Close & Request Another Service" button appears
- [ ] Click button and verify dialog shows
- [ ] Test "Return to Dashboard" option
- [ ] Test "Request Another Service" option
- [ ] Verify archived request no longer shows in active requests
- [ ] Verify can create new request after closing previous one
- [ ] Test with multiple sequential requests

## Related Files
- `lib/screens/client/client_active_request_screen.dart` - Main implementation
- `lib/utils/app_routes.dart` - Route constants
- `lib/models/service_request.dart` - ServiceRequest model
- Firestore `serviceRequests` collection - Database schema

## Notes for Developers

- The `archived` field is checked on the client side, not in Firestore queries
- Consider adding a compound index if filtering archived requests in queries later:
  ```
  serviceRequests: (client_id, archived, created_at)
  ```
- Dialog uses `context.mounted` check for safety
- Navigation clears stack when returning to dashboard (`pushNamedAndRemoveUntil`)
