# Auto Chat Cleanup Feature

## Overview
MechaLine now automatically deletes old chats after 1 day to keep the chat list clean and relevant.

## How It Works

### 1. **Automatic Deletion**
- Chats older than 24 hours are automatically deleted
- Cleanup runs when users open their chat list (mechanic or client)
- Both chat messages and chat documents are removed

### 2. **Smart Protection**
The system protects important chats from deletion:
- **Active Service Requests**: Chats linked to pending, accepted, or in-progress service requests are preserved
- **Recent Activity**: Only chats with no activity for 1+ day are deleted
- **Error Handling**: Cleanup failures don't affect app functionality

### 3. **Implementation Details**

#### Files Modified:
- `lib/services/chat_service.dart` - Added `deleteOldChats()` method
- `lib/screens/mechanic/mechanic_chats_list_screen.dart` - Integrated cleanup
- `lib/screens/client/client_chats_list_screen.dart` - Integrated cleanup

#### Key Features:
```dart
Future<int> deleteOldChats({
  Duration maxAge = const Duration(days: 1),
})
```

**Deletion Logic:**
1. Query chats with `updated_at < (now - 1 day)`
2. For each chat:
   - Check if linked to active service request
   - Skip if service request is pending/accepted/in_progress
   - Delete all messages in subcollection
   - Delete chat document
3. Return count of deleted chats

### 4. **Firestore Structure**

**Chats Collection:**
```
chats/{chatId}/
  - participants: [clientId, mechanicId]
  - service_request_id: string (optional)
  - created_at: Timestamp
  - updated_at: Timestamp ← Used for cleanup
  - last_message: string
  
  messages/{messageId}/
    - sender_id: string
    - message: string
    - timestamp: Timestamp
    - read: boolean
```

### 5. **Customization**

To change the deletion timeframe, modify the `deleteOldChats()` call:

```dart
// Delete chats older than 2 days
await _chatService.deleteOldChats(maxAge: Duration(days: 2));

// Delete chats older than 12 hours
await _chatService.deleteOldChats(maxAge: Duration(hours: 12));
```

### 6. **Performance Considerations**

- **Batch Deletion**: Messages are deleted in Firestore batches for efficiency
- **Background Operation**: Cleanup runs asynchronously without blocking UI
- **Single Run**: Each screen instance runs cleanup only once to avoid redundant queries
- **Silent Failure**: Cleanup errors don't disrupt the user experience

### 7. **Testing**

To test the auto-cleanup:

1. Create several chats with different timestamps
2. Manually set `updated_at` to 2+ days ago:
   ```
   // In Firebase Console or via script
   chats/{chatId}.updated_at = Timestamp(2 days ago)
   ```
3. Open chat list screen
4. Verify old chats are deleted but active ones remain

### 8. **Future Enhancements**

Potential improvements:
- Add user preference to enable/disable auto-cleanup
- Allow custom retention periods per user
- Add "Archive" feature instead of permanent deletion
- Implement server-side Cloud Function for scheduled cleanup
- Add analytics to track cleanup statistics

## Security Notes

- Firestore Security Rules should allow users to delete their own chats
- Consider adding a `deleted_at` timestamp for soft deletes if needed for audit trails
- Ensure chat deletion doesn't affect service request history or payment records

## Benefits

✅ **Cleaner UI**: Users see only recent, relevant conversations  
✅ **Better Performance**: Fewer chat documents improve query speed  
✅ **Storage Savings**: Reduces Firestore storage costs  
✅ **Privacy**: Old conversations are automatically removed  
✅ **Smart Protection**: Important chats linked to active jobs are preserved
