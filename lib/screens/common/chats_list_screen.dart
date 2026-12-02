import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/common/chat_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:intl/intl.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/utils/ui_helpers.dart';

/// All chats of the signed-in client or mechanic.
class ChatsListScreen extends StatefulWidget {
  const ChatsListScreen({super.key});

  @override
  State<ChatsListScreen> createState() => _ChatsListScreenState();
}

class _ChatsListScreenState extends State<ChatsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Stream<List<Map<String, dynamic>>>? _chats;

  @override
  void initState() {
    super.initState();
    _load();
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

  void _load() {
    final uid = currentUid;
    if (uid != null) _chats = ChatService().watchUserChats(uid);
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final uid = authProvider.uid;

    if (uid == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in')),
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // the header is dark in both themes
      child: Scaffold(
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
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Search Bar Overlay (White rounded input + Red search button)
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
                              hintText: 'Search chats',
                              hintStyle: TextStyle(
                                color: Color(0xFF9E9E9E),
                                fontSize: 13,
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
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

            // 2. Main Sheet Area (Curved Top Sheet)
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
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _chats,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(color: AppColors.primary),
                        );
                      }

                      if (snapshot.hasError) {
                        return LoadError(snapshot.error);
                      }

                      if (!snapshot.hasData || snapshot.data!.isEmpty) {
                        return _buildEmptyState(isDarkMode);
                      }

                      final chats = snapshot.data!.where((c) {
                        final name = '${c['other']?['name'] ?? ''}';
                        return _searchQuery.isEmpty ||
                            name.toLowerCase().contains(_searchQuery) ||
                            '${c['last_message'] ?? ''}'
                                .toLowerCase()
                                .contains(_searchQuery);
                      }).toList();
                      if (chats.isEmpty) {
                        return const Center(child: Text('No chats found'));
                      }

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
                          final other = chat['other'] as Map<String, dynamic>?;
                          final name =
                              other?['name'] ?? other?['shop_name'] ?? 'Deleted user';
                          final unread = chat['unread'] as int;
                          final lastMessage = chat['last_message']?.toString() ?? '';

                          return ListTile(
                            key: ValueKey(chat['id']),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 6),
                            leading: Stack(children: [
                              Avatar(
                                  image: other?['profile_image'], name: name, radius: 26),
                              if (other?['is_online'] == true)
                                Positioned(
                                  right: 2,
                                  bottom: 2,
                                  child: Semantics(
                                    label: 'Online',
                                    child: const CircleAvatar(
                                        radius: 6, backgroundColor: Colors.green),
                                  ),
                                ),
                            ]),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: isDarkMode
                                    ? Colors.white
                                    : const Color(0xFF1E1E1E),
                              ),
                            ),
                            subtitle: Text(
                              lastMessage.isEmpty ? 'No messages yet' : lastMessage,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: unread > 0 ? FontWeight.w600 : null,
                                color: isDarkMode
                                    ? Colors.white60
                                    : const Color(0xFF666666),
                              ),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _formatTime(chat['updated_at'] as DateTime),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDarkMode
                                        ? Colors.white54
                                        : const Color(0xFF777777),
                                  ),
                                ),
                                if (unread > 0) ...[
                                  const SizedBox(height: 4),
                                  Badge(
                                      label: Text('$unread new'),
                                      backgroundColor: AppColors.primary),
                                ],
                              ],
                            ),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatScreen(chatId: chat['id']),
                                ),
                              );
                              // Messages read there don't change the chat row.
                              if (mounted) setState(_load);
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
            'Your conversations will appear here',
            style: TextStyle(
              fontSize: 13,
              color: isDarkMode ? Colors.white54 : const Color(0xFF777777),
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime t) {
    if (DateUtils.isSameDay(t, DateTime.now())) return DateFormat('h:mm a').format(t);
    return dayLabel(t);
  }
}
