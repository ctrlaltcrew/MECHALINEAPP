# Fare Negotiation & Notification Enhancements

## Overview
Enhanced the fare negotiation system with real-time chat updates, push notifications, and improved visibility for all important events in the client-mechanic workflow.

## New Features

### 1. **Real-Time Chat System Messages**
Fare negotiations now automatically send system messages to the chat:
- 💰 When mechanic proposes initial fare
- 💰 When client sends counter-offer
- ✓ When either party confirms the fare
- ✅ When both parties agree on the fare

System messages appear in a distinct amber-colored box in the chat with an info icon, making them clearly visible and separate from regular chat messages.

### 2. **Enhanced Push Notifications**

#### Fare-Related Notifications:
- **Fare Proposed**: Client receives notification when mechanic proposes a fare
- **Counter-Offer**: Mechanic receives notification when client proposes a different amount
- **Fare Confirmed**: Mechanic notified when client accepts the proposed fare

#### Job Status Notifications (Client):
- **🚗 Mechanic On The Way**: When mechanic starts heading to location
- **📍 Mechanic Arrived**: When mechanic reaches the client's location
- **🔧 Work Started**: When mechanic begins working on the vehicle
- **✅ Work Completed**: When mechanic finishes the job (prompts for review)

#### Chat Notifications:
- **💬 New Message**: When either party sends a message (shows preview)

### 3. **Improved Fare Agreement Screen**
- Better success messages with emojis for clarity
- Longer snackbar duration (3 seconds) for better visibility
- Clear distinction between proposal and confirmation actions
- Real-time updates sent to both chat and notifications

### 4. **Service Status Tracking**
Enhanced `updateServiceRequestStatus()` method to automatically:
- Send system messages to chat for status changes
- Trigger push notifications to client
- Support statuses: `on_the_way`, `arrived`, `in_progress`, `completed`

## Technical Implementation

### Files Modified:

1. **`lib/services/chat_service.dart`**
   - Added `sendSystemMessage()` method for automated system notifications in chat
   - System messages use sender_id: 'system' and type: 'system'
   - Messages are marked as read by default

2. **`lib/services/notification_service.dart`**
   - Added `notifyFareCounterOffer()` for counter-offer notifications
   - Added `notifyMechanicEnRoute()` when mechanic starts journey
   - Added `notifyMechanicArrived()` when mechanic reaches location
   - Added `notifyWorkInProgress()` when work begins
   - Added `notifyWorkCompleted()` when job is done
   - Added `notifyNewChatMessage()` for chat notifications

3. **`lib/services/service_request_service.dart`**
   - Enhanced `updateServiceRequestStatus()` to send notifications and chat messages
   - Automatically creates/finds chat and sends appropriate system message
   - Handles status changes: `in_progress`, `on_the_way`, `arrived`, `completed`

4. **`lib/screens/common/fare_agreement_screen.dart`**
   - Integrated chat system messages for all fare actions
   - Improved notification flow for proposals and counter-offers
   - Better user feedback with detailed success messages
   - Shows different messages for mechanic vs client actions

5. **`lib/screens/client/client_chat_screen.dart`**
   - Added system message rendering with distinct amber styling
   - System messages centered in chat with info icon
   - Regular messages unchanged

6. **`lib/screens/mechanic/mechanic_chat_screen.dart`**
   - Added same system message styling as client chat
   - Consistent UX across both user types

## Benefits

### For Clients:
- ✅ Always know the current fare status in chat
- ✅ Get notified immediately when mechanic responds to counter-offer
- ✅ Receive updates when mechanic is on the way, arrived, or started work
- ✅ Never miss important job status updates
- ✅ Clear visual indication of fare negotiation progress

### For Mechanics:
- ✅ Instant notification when client proposes a different fare
- ✅ See fare history in chat conversation
- ✅ Know when client has confirmed the agreed fare
- ✅ Better communication with automatic status updates

### For Both:
- ✅ Real-time synchronization between chat and notifications
- ✅ Complete audit trail of fare negotiations in chat
- ✅ Less confusion about current agreement status
- ✅ Improved transparency in the negotiation process

## Usage

### Fare Negotiation Flow:
1. Mechanic proposes fare → Client gets push notification + chat system message
2. Client can accept or counter-offer → Mechanic gets notified + chat message
3. When both agree → Both see confirmation in chat + mechanic gets notification
4. All negotiation history visible in chat

### Status Updates Flow:
1. Mechanic updates status (e.g., "On The Way")
2. System automatically sends:
   - System message to chat (both can see)
   - Push notification to client
3. Client sees update immediately in chat and gets notification

## Future Enhancements (Optional)
- Voice notifications for critical status changes
- Estimated time of arrival (ETA) in "On The Way" notification
- Fare negotiation counter/limits (max 3 counter-offers)
- Rich notification actions (Accept/Decline from notification)
- In-app notification center for missed notifications

## Testing Checklist
- [ ] Test fare proposal from mechanic side
- [ ] Test counter-offer from client side
- [ ] Verify both push notification and chat message appear
- [ ] Test fare confirmation from both sides
- [ ] Verify status updates (on_the_way, arrived, in_progress, completed)
- [ ] Check system message styling in both light and dark modes
- [ ] Test with existing chats (should reuse existing chat)
- [ ] Verify notifications appear on locked screen
- [ ] Test message preview truncation for long messages
