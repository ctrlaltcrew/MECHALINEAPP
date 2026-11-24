import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:mechaline/models/chat_message.dart';
import 'package:mechaline/services/db.dart';

class ChatService {
  /// A message as screens expect it: system messages carry sender 'system',
  /// media paths become signed URLs.
  static Future<Map<String, dynamic>> _message(Map<String, dynamic> r) async {
    final m = row(r);
    if (m['type'] == 'system') m['sender_id'] = 'system';
    m['read'] = m['is_read'];
    m['timestamp'] = m['created_at'];
    m['image_url'] = await signedUrl(m['image_url'] as String?);
    m['voice_url'] = await signedUrl(m['voice_url'] as String?);
    return m;
  }

  /// The chat between the two users (reused across requests), as a chat id.
  Future<String> createChat({
    required String clientId,
    required String mechanicId,
    String? serviceRequestId,
  }) async {
    final me = requireUid();
    final other = me == clientId ? mechanicId : clientId;
    final id = await db.rpc('get_or_create_chat', params: {
      'p_other_user_id': other,
      'p_service_request_id': serviceRequestId,
    });
    return id as String;
  }

  /// Live chats the user takes part in (plain maps with 'id' and 'participants').
  /// RLS already limits the stream to the user's own chats.
  Stream<List<Map<String, dynamic>>> watchUserChats(String uid) => db
          .from('chats')
          .stream(primaryKey: ['id'])
          .asyncMap((list) async {
        final chats = rows(list);
        if (chats.isEmpty) return chats;
        final members = await db
            .from('chat_participants')
            .select('chat_id, user_id')
            .inFilter('chat_id', chats.map((c) => c['id']).toList());
        for (final c in chats) {
          c['participants'] = [
            for (final m in members)
              if (m['chat_id'] == c['id']) m['user_id'] as String
          ];
        }
        return chats;
      });

  /// Live newest message of a chat, or null.
  Stream<Map<String, dynamic>?> watchLastMessage(String chatId) => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('chat_id', chatId)
      .order('created_at', ascending: false)
      .limit(1)
      .asyncMap((l) async => l.isEmpty ? null : await _message(l.first));

  /// The other participant of a chat, or null.
  Future<String?> getOtherParticipantId(String chatId, String myUid) async {
    final res = await db
        .from('chat_participants')
        .select('user_id')
        .eq('chat_id', chatId)
        .neq('user_id', myUid)
        .limit(1);
    return res.isEmpty ? null : res.first['user_id'] as String;
  }

  /// Stream messages for a chatId, oldest first.
  Stream<List<ChatMessage>> getMessagesByChat(String chatId) => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('chat_id', chatId)
      .order('created_at', ascending: true)
      .asyncMap((list) async => [
            for (final r in list)
              ChatMessage.fromMap(await _message(r), r['id'].toString())
          ]);

  /// Send a message (text, or with an image / voice note) to a chat.
  /// The database updates the chat's last message.
  Future<void> sendMessageToChat({
    required String chatId,
    required String senderId,
    required String message,
    File? imageFile,
    File? voiceFile,
    int? voiceDuration,
  }) async {
    String? imagePath;
    String? voicePath;
    String type = 'text';
    final stamp = DateTime.now().millisecondsSinceEpoch;

    if (imageFile != null) {
      imagePath = 'chat_images/$chatId/$stamp.jpg';
      await db.storage.from(storageBucket).upload(imagePath, imageFile);
      type = 'image';
    }
    if (voiceFile != null) {
      voicePath = 'chat_voices/$chatId/$stamp.m4a';
      await db.storage.from(storageBucket).upload(voicePath, voiceFile);
      type = 'voice';
    }

    await db.from('messages').insert({
      'chat_id': chatId,
      'sender_id': senderId,
      'message': message,
      'image_url': imagePath,
      'voice_url': voicePath,
      'voice_duration': voiceDuration,
      'type': type,
    });
  }

  /// Send a system message (fare update, status change, etc.).
  Future<void> sendSystemMessage({
    required String chatId,
    required String message,
  }) async {
    await db.from('messages').insert({
      'chat_id': chatId,
      'sender_id': requireUid(),
      'message': message,
      'type': 'system',
      'is_read': true,
    });
  }

  /// Mark the other person's messages in a chat as read.
  Future<void> markMessagesAsRead({
    required String chatId,
    required String senderId,
  }) async {
    await db
        .from('messages')
        .update({'is_read': true})
        .eq('chat_id', chatId)
        .eq('sender_id', senderId)
        .eq('is_read', false);
  }

  /// Delete the user's chats idle for longer than [maxAge], unless linked to an
  /// open request. Messages go with them (cascade).
  Future<int> deleteOldChats({Duration maxAge = const Duration(days: 1)}) async {
    try {
      final cutoff = DateTime.now().subtract(maxAge).toUtc().toIso8601String();
      final old = await db
          .from('chats')
          .select('id, request:service_requests(status)')
          .lt('updated_at', cutoff);
      final ids = [
        for (final c in old)
          if (!['pending', 'accepted', 'on_the_way', 'arrived', 'in_progress']
              .contains((c['request'] as Map?)?['status']))
            c['id']
      ];
      if (ids.isNotEmpty) await db.from('chats').delete().inFilter('id', ids);
      return ids.length;
    } catch (e) {
      debugPrint('Error in deleteOldChats: $e');
      return 0;
    }
  }
}
