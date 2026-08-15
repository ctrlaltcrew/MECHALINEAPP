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
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _hasCleanedUp = false;

  @override
  void initState() {
    super.initState();
    _cleanupOldChats();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _cleanupOldChats() async {
    if (_hasCleanedUp) return;
    _hasCleanedUp = true;
    try {
      await _chatService.deleteOldChats();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final mechanicId = authProvider.firebaseUser?.uid;

    if (mechanicId == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF18181A),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. Top Header Section (Dark Topography Wave Canvas)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Chats',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: -0.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Stay Connected',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white70,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert, color: Colors.white),
                        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                        onSelected: (val) {
                          if (val == 'refresh') {
                            _cleanupOldChats();
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'refresh',
                            child: Text('Refresh Conversations'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Search Bar Overlay
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            style: const TextStyle(
                              color: Color(0xFF1E1E1E),
                              fontSize: 14,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Search client messages',
                              hintStyle: TextStyle(
                                color: Color(0xFF9E9E9E),
                                fontSize: 13,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE50914),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            icon: const Icon(
                              Icons.search,
                              color: Colors.white,
                              size: 20,
                            ),
                            onPressed: () {
                              FocusScope.of(context).unfocus();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // 2. Main Sheet Area
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: isDarkMode ? AppColors.darkBackground : Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('chats')
                        .where('participants', arrayContains: mechanicId)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(color: AppColors.primary),
                        );
                      }

                      if (snapshot.hasError) {
                        return Center(child: Text('Error: ${snapshot.error}'));
                      }

                      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                        return _buildEmptyState(isDarkMode);
                      }

                      final chats = snapshot.data!.docs.toList()
                        ..sort((a, b) {
                          final aData = a.data() as Map<String, dynamic>?;
                          final bData = b.data() as Map<String, dynamic>?;
                          final aTime = aData?['updated_at'] as Timestamp?;
                          final bTime = bData?['updated_at'] as Timestamp?;

                          if (aTime == null && bTime == null) return 0;
                          if (aTime == null) return 1;
                          if (bTime == null) return -1;

                          return bTime.compareTo(aTime);
                        });

                      return ListView.separated(
                        padding: const EdgeInsets.only(top: 12, bottom: 24),
                        itemCount: chats.length,
                        separatorBuilder: (context, index) => Divider(
                          height: 1,
                          thickness: 0.8,
                          indent: 76,
                          endIndent: 16,
                          color: isDarkMode
                              ? Colors.white12
                              : const Color(0xFFEEEEEE),
                        ),
                        itemBuilder: (context, index) {
                          final chat = chats[index];
                          final chatId = chat.id;
                          final data = chat.data() as Map<String, dynamic>? ?? {};
                          final participants =
                              List<String>.from(data['participants'] ?? []);
                          final updatedAt = data['updated_at'] as Timestamp?;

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
                              String? avatarUrl;
                              if (userSnapshot.hasData &&
                                  userSnapshot.data!.exists) {
                                final userData = userSnapshot.data!.data()
                                    as Map<String, dynamic>?;
                                clientName = userData?['name'] ?? 'Client';
                                avatarUrl = userData?['profileImage'] ??
                                    userData?['avatar'];
                              }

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
                                  String lastSenderId = '';
                                  bool hasUnread = false;

                                  if (msgSnapshot.hasData &&
                                      msgSnapshot.data!.docs.isNotEmpty) {
                                    final lastMsg = msgSnapshot.data!.docs.first
                                        .data() as Map<String, dynamic>?;
                                    lastMessage =
                                        lastMsg?['message'] ?? 'Image';
                                    lastSenderId =
                                        lastMsg?['sender_id']?.toString() ?? '';
                                    if (lastMsg?['type'] == 'image' &&
                                        (lastMsg?['message']?.isEmpty ?? true)) {
                                      lastMessage = '📷 Image';
                                    }
                                    hasUnread = (lastMsg?['read'] == false) &&
                                        (lastMsg?['sender_id'] != mechanicId);
                                  }

                                  if (_searchQuery.isNotEmpty &&
                                      !clientName
                                          .toLowerCase()
                                          .contains(_searchQuery) &&
                                      !lastMessage
                                          .toLowerCase()
                                          .contains(_searchQuery)) {
                                    return const SizedBox.shrink();
                                  }

                                  final formattedTime = updatedAt != null
                                      ? _formatTime(updatedAt.toDate())
                                      : 'Just Now';
                                  final isSentByMe = lastSenderId == mechanicId;
                                  final messagePreview = isSentByMe
                                      ? 'You Sent: $lastMessage'
                                      : lastMessage;

                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 6,
                                    ),
                                    leading: Stack(
                                      children: [
                                        CircleAvatar(
                                          radius: 26,
                                          backgroundColor:
                                              const Color(0xFF2C3E50),
                                          backgroundImage: avatarUrl != null &&
                                                  avatarUrl.isNotEmpty
                                              ? NetworkImage(avatarUrl)
                                                  as ImageProvider
                                              : null,
                                          child: (avatarUrl == null ||
                                                  avatarUrl.isEmpty)
                                              ? Text(
                                                  clientName.isNotEmpty
                                                      ? clientName[0]
                                                          .toUpperCase()
                                                      : 'C',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 18,
                                                  ),
                                                )
                                              : null,
                                        ),
                                        Positioned(
                                          bottom: 0,
                                          right: 0,
                                          child: Container(
                                            width: 12,
                                            height: 12,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF1E1E1E),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: Colors.white,
                                                width: 2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    title: Text(
                                      clientName,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                        color: isDarkMode
                                            ? Colors.white
                                            : const Color(0xFF1E1E1E),
                                      ),
                                    ),
                                    subtitle: Text(
                                      messagePreview,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDarkMode
                                            ? Colors.white60
                                            : const Color(0xFF666666),
                                      ),
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          formattedTime,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDarkMode
                                                ? Colors.white38
                                                : const Color(0xFF999999),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        if (hasUnread)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF1E1E1E),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: const Text(
                                              'New',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                              ),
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
                                  );
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDarkMode) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDarkMode ? Colors.white10 : const Color(0xFFF2F2F7),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              size: 48,
              color: isDarkMode ? Colors.white54 : const Color(0xFF9E9E9E),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Chats Yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Chats with clients will appear here',
            style: TextStyle(
              fontSize: 13,
              color: isDarkMode ? Colors.white54 : const Color(0xFF777777),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'Just Now';
    } else if (difference.inDays == 0) {
      return DateFormat('hh:mm').format(dateTime);
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return DateFormat('EEE').format(dateTime);
    } else {
      return DateFormat('MMM dd').format(dateTime);
    }
  }
}
