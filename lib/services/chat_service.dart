import 'dart:io';
import 'package:mechaline/models/chat_message.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';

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

  /// Live chats the user takes part in, newest first: plain maps with 'id',
  /// 'other' (the other person's profile, or null) and 'unread' (a count).
  /// RLS already limits the stream to the user's own chats.
  Stream<List<Map<String, dynamic>>> watchUserChats(String uid) => live(() => db
          .from('chats')
          .stream(primaryKey: ['id'])
          .asyncMap((list) async {
        final chats = rows(list);
        if (chats.isEmpty) return chats;
        final ids = chats.map((c) => c['id']).toList();
        final (members, unread) = await (
          db
              .from('chat_participants')
              .select('chat_id, user:profiles(*)')
              .inFilter('chat_id', ids)
              .neq('user_id', uid),
          db
              .from('messages')
              .select('chat_id')
              .inFilter('chat_id', ids)
              .neq('sender_id', uid)
              .eq('is_read', false),
        ).wait;
        for (final c in chats) {
          final other = members.where((m) => m['chat_id'] == c['id']).firstOrNull?['user'];
          c['other'] = other == null ? null : appProfile(Map<String, dynamic>.from(other));
          c['unread'] = unread.where((m) => m['chat_id'] == c['id']).length;
        }
        chats.sort((a, b) =>
            (b['updated_at'] as DateTime).compareTo(a['updated_at'] as DateTime));
        return chats;
      }));

  /// Live newest message of a chat, or null.
  Stream<Map<String, dynamic>?> watchLastMessage(String chatId) => live(() => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('chat_id', chatId)
      .order('created_at', ascending: false)
      .limit(1)
      .asyncMap((l) async => l.isEmpty ? null : await _message(l.first)));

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
  Stream<List<ChatMessage>> getMessagesByChat(String chatId) => live(() => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('chat_id', chatId)
      .order('created_at', ascending: true)
      .asyncMap((list) async => [
            for (final r in rows(list))
              ChatMessage.fromMap(await _message(r), r['id'].toString())
          ]));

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
}
