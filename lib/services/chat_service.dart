import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:mechaline/models/chat_message.dart';
import 'package:mechaline/services/firestore_utils.dart';

class ChatService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Create or find a chat between two participants.
  /// Returns existing chat if one already exists between these two users.
  /// If `serviceRequestId` is provided it will be attached to the chat for linkage.
  Future<String> createChat({
    required String clientId,
    required String mechanicId,
    String? serviceRequestId,
  }) async {
    // ✅ FIXED: Always reuse existing chat between same two participants
    // This prevents duplicate chat entries for the same client-mechanic pair
    Query query =
        _db.collection('chats').where('participants', arrayContains: clientId);

    final snap = await query.get();
    for (var doc in snap.docs) {
      final data = doc.data() as Map<String, dynamic>? ?? <String, dynamic>{};
      final participants =
          List<String>.from(data['participants'] ?? <String>[]);
      if (participants.contains(mechanicId)) {
        // Found existing chat between these two users - reuse it!
        return doc.id;
      }
    }

    // No existing chat found - create a new one
    final docRef = await _db.collection('chats').add({
      'participants': [clientId, mechanicId],
      'service_request_id': serviceRequestId,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
      'last_message': '',
    });
    return docRef.id;
  }

  /// Live chats the user takes part in (plain maps with 'id').
  Stream<List<Map<String, dynamic>>> watchUserChats(String uid) => _db
      .collection('chats')
      .where('participants', arrayContains: uid)
      .snapshots()
      .map(docsToMaps);

  /// Live newest message of a chat, or null.
  Stream<Map<String, dynamic>?> watchLastMessage(String chatId) => _db
      .collection('chats')
      .doc(chatId)
      .collection('messages')
      .orderBy('timestamp', descending: true)
      .limit(1)
      .snapshots()
      .map((s) => s.docs.isEmpty ? null : docToMap(s.docs.first));

  /// The other participant of a chat, or null.
  Future<String?> getOtherParticipantId(String chatId, String myUid) async {
    final doc = await _db.collection('chats').doc(chatId).get();
    final participants = List<String>.from(doc.data()?['participants'] ?? []);
    return participants.where((id) => id != myUid).firstOrNull;
  }

  /// Stream messages for a chatId
  Stream<List<ChatMessage>> getMessagesByChat(String chatId) {
    return _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => ChatMessage.fromMap(plainData(doc), doc.id))
            .toList());
  }

  /// Send a message (text or with optional image/voice) to a chat
  Future<void> sendMessageToChat({
    required String chatId,
    required String senderId,
    required String message,
    File? imageFile,
    File? voiceFile,
    int? voiceDuration,
  }) async {
    String? imageUrl;
    String? voiceUrl;
    String type = 'text';

    // Upload image if provided
    if (imageFile != null) {
      final ref = _storage.ref().child(
          'chat_images/$chatId/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(imageFile);
      imageUrl = await ref.getDownloadURL();
      type = 'image';
    }

    // Upload voice message if provided
    if (voiceFile != null) {
      final ref = _storage.ref().child(
          'chat_voices/$chatId/${DateTime.now().millisecondsSinceEpoch}.m4a');
      await ref.putFile(voiceFile);
      voiceUrl = await ref.getDownloadURL();
      type = 'voice';
    }

    await _db.collection('chats').doc(chatId).collection('messages').add({
      'sender_id': senderId,
      'message': message,
      'image_url': imageUrl,
      'voice_url': voiceUrl,
      'voice_duration': voiceDuration,
      'type': type,
      'timestamp': FieldValue.serverTimestamp(),
      'read': false,
    });

    // Update chat document with last message and updated_at
    String lastMessageText = message;
    if (type == 'image') lastMessageText = '📷 Image';
    if (type == 'voice') lastMessageText = '🎤 Voice message';

    await _db.collection('chats').doc(chatId).update({
      'updated_at': FieldValue.serverTimestamp(),
      'last_message': lastMessageText,
    });
    return;
  }

  /// Send a system message (fare update, status change, etc.)
  /// System messages appear differently in the chat and don't have a sender
  Future<void> sendSystemMessage({
    required String chatId,
    required String message,
  }) async {
    await _db.collection('chats').doc(chatId).collection('messages').add({
      'sender_id': 'system',
      'message': message,
      'type': 'system',
      'timestamp': FieldValue.serverTimestamp(),
      'read': true, // System messages are always marked as read
    });

    // Update chat document with last message and updated_at
    await _db.collection('chats').doc(chatId).update({
      'updated_at': FieldValue.serverTimestamp(),
      'last_message': '💡 $message',
    });
  }

  /// Mark messages as read for a chat
  Future<void> markMessagesAsRead({
    required String chatId,
    required String senderId,
  }) async {
    final query = await _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .where('sender_id', isEqualTo: senderId)
        .where('read', isEqualTo: false)
        .get();

    for (var doc in query.docs) {
      await doc.reference.update({'read': true});
    }
  }

  /// Get unread message count
  Future<int> getUnreadMessageCount(String chatId) async {
    final query = await _db
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .where('read', isEqualTo: false)
        .get();
    return query.size;
  }

  /// Auto-delete chats older than 1 day
  /// This helps keep the chat list clean by removing old conversations
  /// Only deletes chats without active service requests to avoid data loss
  Future<int> deleteOldChats({
    Duration maxAge = const Duration(days: 1),
  }) async {
    try {
      final cutoffTime = DateTime.now().subtract(maxAge);
      final cutoffTimestamp = Timestamp.fromDate(cutoffTime);

      // Query chats older than cutoff time
      final oldChatsQuery = await _db
          .collection('chats')
          .where('updated_at', isLessThan: cutoffTimestamp)
          .get();

      int deletedCount = 0;

      for (final chatDoc in oldChatsQuery.docs) {
        final chatData = chatDoc.data();
        final serviceRequestId = chatData['service_request_id'];

        // Skip deletion if chat is linked to an active service request
        if (serviceRequestId != null &&
            serviceRequestId.toString().isNotEmpty) {
          // Check if service request is still active
          try {
            final requestDoc = await _db
                .collection('serviceRequests')
                .doc(serviceRequestId.toString())
                .get();

            if (requestDoc.exists) {
              final status = requestDoc.data()?['status'];
              // Don't delete if service request is active
              if (status == 'pending' ||
                  status == 'accepted' ||
                  status == 'in_progress') {
                continue;
              }
            }
          } catch (e) {
            debugPrint('Error checking service request: $e');
            continue;
          }
        }

        try {
          // Delete all messages in the chat
          final messagesQuery =
              await chatDoc.reference.collection('messages').get();
          final batch = _db.batch();

          for (final msgDoc in messagesQuery.docs) {
            batch.delete(msgDoc.reference);
          }

          // Delete the chat document itself
          batch.delete(chatDoc.reference);

          await batch.commit();
          deletedCount++;
        } catch (e) {
          debugPrint('Error deleting chat ${chatDoc.id}: $e');
        }
      }

      if (deletedCount > 0) {
        debugPrint('✅ Auto-deleted $deletedCount old chats');
      }

      return deletedCount;
    } catch (e) {
      debugPrint('Error in deleteOldChats: $e');
      return 0;
    }
  }

  /// Migrate messages from `serviceRequests/{requestId}/messages` into `chats/{chatId}/messages`.
  ///
  /// This method is intended as a one-time, debug-only migration helper.
  /// It will:
  ///  - iterate serviceRequests (optionally limited),
  ///  - for each request with messages, create/find a `chat` for the client/mechanic,
  ///  - copy messages into `chats/{chatId}/messages` preserving fields and timestamps,
  ///  - set `chat_id` on the original service request document,
  ///  - optionally delete the original messages.
  ///
  /// IMPORTANT: This runs only in debug mode (`kDebugMode`) to avoid accidental production runs.
  Future<Map<String, int>> migrateFromServiceRequests({
    bool deleteSourceMessages = false,
    int limit = 200,
  }) async {
    if (!kDebugMode) throw Exception('Migration may only be run in debug mode');

    int migratedChats = 0;
    int migratedMessages = 0;

    final reqQuery = _db.collection('serviceRequests').limit(limit);
    final reqSnap = await reqQuery.get();

    for (final reqDoc in reqSnap.docs) {
      try {
        final reqData =
            reqDoc.data() as Map<String, dynamic>? ?? <String, dynamic>{};
        final requestId = reqDoc.id;

        // Read messages under serviceRequests/{id}/messages
        final msgSnap = await reqDoc.reference
            .collection('messages')
            .orderBy('timestamp', descending: false)
            .get();
        if (msgSnap.docs.isEmpty) continue;

        final clientId = reqData['client_id']?.toString();
        final mechanicId = reqData['mechanic_id']?.toString();

        // If we don't have client or mechanic, skip — we need participants
        if (clientId == null || mechanicId == null) {
          debugPrint(
              'Skipping request $requestId: missing client_id or mechanic_id');
          continue;
        }

        // create or find chat for participants + serviceRequestId
        final chatId = await createChat(
            clientId: clientId,
            mechanicId: mechanicId,
            serviceRequestId: requestId);

        // Copy messages preserving fields (timestamp may be Timestamp or server Timestamp)
        final chatMessagesRef =
            _db.collection('chats').doc(chatId).collection('messages');
        for (final m in msgSnap.docs) {
          final mData =
              m.data() as Map<String, dynamic>? ?? <String, dynamic>{};
          final preserved = <String, dynamic>{
            'sender_id': mData['sender_id'],
            'message': mData['message'] ?? '',
            'image_url': mData['image_url'],
            'type': mData['type'] ?? 'text',
            'timestamp': mData['timestamp'] ?? FieldValue.serverTimestamp(),
            'read': mData['read'] ?? false,
          };

          await chatMessagesRef.add(preserved);
          migratedMessages++;
        }

        // Update serviceRequest to reference the created chatId
        await reqDoc.reference
            .set({'chat_id': chatId}, SetOptions(merge: true));
        migratedChats++;

        if (deleteSourceMessages) {
          // Delete source messages in batches
          final batch = _db.batch();
          for (final m in msgSnap.docs) {
            batch.delete(m.reference);
          }
          await batch.commit();
        }
      } catch (e) {
        debugPrint('Error migrating serviceRequest ${reqDoc.id}: $e');
        continue;
      }
    }

    return {
      'migratedChats': migratedChats,
      'migratedMessages': migratedMessages,
    };
  }
}
