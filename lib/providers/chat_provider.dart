import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/chat_message.dart';

class ChatProvider extends ChangeNotifier {
  bool _isLoading = false;
  List<ChatMessage> _messages = [];

  bool get isLoading => _isLoading;
  List<ChatMessage> get messages => _messages;

  Future<void> loadMessages(String requestId) async {
    _isLoading = true;
    notifyListeners();

    final snap = await FirebaseFirestore.instance
        .collection('messages')
        .where('service_request_id', isEqualTo: requestId)
        .orderBy('created_at')
        .get();

    _messages = snap.docs
        .map((doc) => ChatMessage.fromMap(doc.data(), doc.id))
        .toList();

    _isLoading = false;
    notifyListeners();
  }

  Future<void> sendMessage(ChatMessage msg) async {
    await FirebaseFirestore.instance.collection('messages').doc(msg.id).set(msg.toMap());
    _messages.add(msg);
    notifyListeners();
  }
}
