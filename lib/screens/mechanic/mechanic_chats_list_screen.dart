import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

import '../../providers/auth_provider.dart';
import '../../utils/constants.dart';
import '../../screens/mechanic/mechanic_chat_screen.dart';
import '../../services/chat_service.dart';

class MechanicChatsListScreen extends StatefulWidget {
  const MechanicChatsListScreen({super.key});

  @override
  State<MechanicChatsListScreen> createState() =>
      _MechanicChatsListScreenState();
}

class _MechanicChatsListScreenState extends State<MechanicChatsListScreen> {
  final ChatService _chatService = ChatService();
  bool _hasCleanedUp = false;

  @override
  void initState() {
    super.initState();
    // Auto-delete old chats on screen load
    _cleanupOldChats();
  }

  Future<void> _cleanupOldChats() async {
    if (_hasCleanedUp) return;
    _hasCleanedUp = true;

    try {
      await _chatService.deleteOldChats();
    } catch (e) {
      // Silently fail - cleanup is not critical
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final mechanicId = authProvider.firebaseUser?.uid;

    if (mechanicId == null) {
      return const Center(child: Text('Please log in'));
    }

    return Scaffold(
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('chats')
            .where('participants', arrayContains: mechanicId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.primary));
          }

          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.chat_bubble_outline,
                      size: 64, color: Colors.grey[400]),
                  const SizedBox(height: 16),
                  Text(
                    'No Chats Yet',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Chats with clients will appear here',
                    style: TextStyle(color: Colors.grey[500]),
                  ),
                ],
              ),
            );
          }

          // ✅ Sort chats by updated_at in memory to avoid requiring composite index
          final chats = snapshot.data!.docs.toList()
            ..sort((a, b) {
              final aData = a.data() as Map<String, dynamic>?;
              final bData = b.data() as Map<String, dynamic>?;
              final aTime = aData?['updated_at'] as Timestamp?;
              final bTime = bData?['updated_at'] as Timestamp?;

              if (aTime == null && bTime == null) return 0;
              if (aTime == null) return 1;
              if (bTime == null) return -1;

              return bTime.compareTo(aTime); // Descending order (newest first)
            });

          return ListView.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final chat = chats[index];
              final chatId = chat.id;
              final data = chat.data() as Map<String, dynamic>? ?? {};
              final participants =
                  List<String>.from(data['participants'] ?? []);
              final updatedAt = data['updated_at'] as Timestamp?;

              // Get the other participant (client)
              final clientId = participants.firstWhere(
                (id) => id != mechanicId,
                orElse: () => '',
              );

              if (clientId.isEmpty) return const SizedBox.shrink();

              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(clientId)
                    .get(),
                builder: (context, userSnapshot) {
                  String clientName = 'Client';
                  if (userSnapshot.hasData && userSnapshot.data!.exists) {
                    final userData =
                        userSnapshot.data!.data() as Map<String, dynamic>?;
                    clientName = userData?['name'] ?? 'Client';
                  }

                  // Get last message
                  return StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('chats')
                        .doc(chatId)
                        .collection('messages')
                        .orderBy('timestamp', descending: true)
                        .limit(1)
                        .snapshots(),
                    builder: (context, msgSnapshot) {
                      String lastMessage = 'No messages yet';
                      bool hasUnread = false;

                      if (msgSnapshot.hasData &&
                          msgSnapshot.data!.docs.isNotEmpty) {
                        final lastMsg = msgSnapshot.data!.docs.first.data()
                            as Map<String, dynamic>?;
                        lastMessage = lastMsg?['message'] ?? 'Image';
                        if (lastMsg?['type'] == 'image' &&
                            (lastMsg?['message']?.isEmpty ?? true)) {
                          lastMessage = '📷 Image';
                        }
                        hasUnread = (lastMsg?['read'] == false) &&
                            (lastMsg?['sender_id'] != mechanicId);
                      }

                      return Container(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                          border: Border.all(color: Colors.grey.shade100),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.primary.withOpacity(0.1),
                            child: Text(
                              clientName[0].toUpperCase(),
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          title: Text(
                            clientName,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Text(
                            lastMessage,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (updatedAt != null)
                                Text(
                                  _formatTime(updatedAt.toDate()),
                                  style: TextStyle(
                                    color: Colors.grey.shade400,
                                    fontSize: 12,
                                  ),
                                ),
                              const SizedBox(height: 5),
                              if (hasUnread)
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    MechanicChatScreen(chatId: chatId),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays == 0) {
      return DateFormat('HH:mm').format(dateTime);
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return DateFormat('EEEE').format(dateTime);
    } else {
      return DateFormat('MMM d').format(dateTime);
    }
  }
}
