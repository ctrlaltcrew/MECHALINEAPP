import 'package:cloud_firestore/cloud_firestore.dart';

class ChatMessage {
  final String id;
  final String senderId;
  final String receiverId;
  final String serviceRequestId;
  final String message;
  final String? imageUrl;
  final String? voiceUrl;
  final int? voiceDuration; // in seconds
  final String type; // 'text', 'image', 'voice'
  final bool isRead;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.serviceRequestId,
    required this.message,
    this.imageUrl,
    this.voiceUrl,
    this.voiceDuration,
    this.type = 'text',
    required this.isRead,
    required this.createdAt,
  });

  // -----------------------------
  // FROM FIRESTORE DOCUMENT
  // -----------------------------
  factory ChatMessage.fromMap(Map<String, dynamic> data, String docId) {
    final ts = data['created_at'] ?? data['timestamp']; // handle both cases
    DateTime created;
    if (ts is Timestamp) {
      created = ts.toDate();
    } else if (ts is DateTime) {
      created = ts;
    } else {
      created = DateTime.tryParse(ts?.toString() ?? '') ?? DateTime.now();
    }

    return ChatMessage(
      id: docId,
      senderId: data['sender_id'] ?? '',
      receiverId: data['receiver_id'] ?? '',
      serviceRequestId: data['service_request_id'] ?? '',
      message: data['message'] ?? '',
      imageUrl: data['image_url'],
      voiceUrl: data['voice_url'],
      voiceDuration: data['voice_duration'],
      type: data['type'] ?? 'text',
      isRead: data['is_read'] ?? false,
      createdAt: created,
    );
  }

  // -----------------------------
  // TO MAP (for Firestore)
  // -----------------------------
  Map<String, dynamic> toMap() {
    return {
      'sender_id': senderId,
      'receiver_id': receiverId,
      'voice_url': voiceUrl,
      'voice_duration': voiceDuration,
      'type': type,
      'service_request_id': serviceRequestId,
      'message': message,
      'image_url': imageUrl,
      'is_read': isRead,
      'created_at': Timestamp.fromDate(createdAt),
    };
  }

  // -----------------------------
  // COPYWITH
  // -----------------------------
  ChatMessage copyWith({
    String? id,
    String? senderId,
    String? receiverId,
    String? serviceRequestId,
    String? message,
    String? imageUrl,
    String? voiceUrl,
    int? voiceDuration,
    String? type,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      senderId: senderId ?? this.senderId,
      receiverId: receiverId ?? this.receiverId,
      serviceRequestId: serviceRequestId ?? this.serviceRequestId,
      message: message ?? this.message,
      imageUrl: imageUrl ?? this.imageUrl,
      voiceUrl: voiceUrl ?? this.voiceUrl,
      voiceDuration: voiceDuration ?? this.voiceDuration,
      type: type ?? this.type,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
