import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mechaline/models/chat_message.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:intl/intl.dart';

/// One chat, for clients and mechanics.
class ChatScreen extends StatefulWidget {
  final String chatId;
  const ChatScreen({super.key, required this.chatId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  File? _selectedImage;
  bool _isRecording = false;
  String? _recordingPath;
  int _recordingDuration = 0;
  String? _playingMessageId;
  bool _hasText = false;
  bool _sending = false;
  Map<String, dynamic>? _other; // profile of the person on the other side
  late final Stream<List<ChatMessage>> _messages =
      ChatService().getMessagesByChat(widget.chatId);

  @override
  void initState() {
    super.initState();
    NotificationService().openChatId = widget.chatId;
    _messageController.addListener(() {
      final hasText = _messageController.text.trim().isNotEmpty;
      if (hasText != _hasText) setState(() => _hasText = hasText);
    });
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingMessageId = null);
    });
    _loadOther();
  }

  Future<void> _loadOther() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final uid = auth.uid;
    if (uid == null) return;
    try {
      final id = await ChatService().getOtherParticipantId(widget.chatId, uid);
      final data = id == null ? null : await auth.getUserById(id);
      if (data != null && mounted) setState(() => _other = data);
    } catch (e) {
      debugPrint('Chat partner not loaded: $e');
    }
  }

  /// Everything the other person sent is read once it is on this screen.
  void _markRead(List<ChatMessage> messages, String? uid) {
    final senders = {
      for (final m in messages)
        if (!m.isRead && m.senderId != uid && m.type != 'system') m.senderId
    };
    for (final s in senders) {
      ChatService()
          .markMessagesAsRead(chatId: widget.chatId, senderId: s)
          .catchError((e) => debugPrint('Mark read failed: $e'));
    }
  }

  /// The list starts at the newest message (it is reversed).
  void _toNewest() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  void dispose() {
    // A tapped push may already have opened another chat.
    if (NotificationService().openChatId == widget.chatId) {
      NotificationService().openChatId = null;
    }
    _messageController.dispose();
    _scrollController.dispose();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(AuthProvider authProvider) async {
    final uid = authProvider.uid;
    final text = _messageController.text.trim();
    final image = _selectedImage;
    if (uid == null || _sending || (text.isEmpty && image == null)) return;

    setState(() => _sending = true);
    try {
      await ChatService().sendMessageToChat(
        chatId: widget.chatId,
        senderId: uid,
        message: text,
        imageFile: image,
      );
      if (!mounted) return;
      _messageController.clear(); // only now, so a failed message isn't lost
      setState(() => _selectedImage = null);
      _toNewest();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startRecording() async {
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone permission is required')),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(const RecordConfig(), path: path);

      setState(() {
        _isRecording = true;
        _recordingPath = path;
        _recordingDuration = 0;
      });

      Future.doWhile(() async {
        if (!_isRecording) return false;
        await Future.delayed(const Duration(seconds: 1));
        if (_isRecording && mounted) {
          setState(() => _recordingDuration++);
        }
        return _isRecording;
      });
    } catch (e) {
      debugPrint('Error starting recording: $e');
    }
  }

  Future<void> _stopRecording(AuthProvider authProvider) async {
    final uid = authProvider.uid;
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await _audioRecorder.stop();
      if (uid != null && _recordingPath != null) {
        await ChatService().sendMessageToChat(
          chatId: widget.chatId,
          senderId: uid,
          message: 'Voice message',
          voiceFile: File(_recordingPath!),
          voiceDuration: _recordingDuration,
        );
        _toNewest();
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _isRecording = false;
      _recordingPath = null;
      _recordingDuration = 0;
    });
  }

  Future<void> _cancelRecording() async {
    try {
      await _audioRecorder.stop();
      if (_recordingPath != null) {
        final file = File(_recordingPath!);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (_) {}
    setState(() {
      _isRecording = false;
      _recordingPath = null;
      _recordingDuration = 0;
    });
  }

  Future<void> _playVoiceMessage(String messageId, String voiceUrl) async {
    try {
      if (_playingMessageId == messageId) {
        await _audioPlayer.stop();
        setState(() => _playingMessageId = null);
      } else {
        await _audioPlayer.stop();
        await _audioPlayer.play(UrlSource(voiceUrl));
        setState(() => _playingMessageId = messageId);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _playingMessageId = null);
      showError(context, e);
    }
  }

  String _formatDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  Future<void> _pickImage(ImageSource source) async {
    final pickedFile =
        await _imagePicker.pickImage(source: source, imageQuality: 70);
    if (pickedFile != null) {
      setState(() => _selectedImage = File(pickedFile.path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final nameToShow = _other?['name'] ?? _other?['shop_name'] ?? '';
    final phoneToShow = _other?['phone'] as String?;
    final isOnline = _other?['is_online'] == true;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // the header is dark in both themes
      child: Scaffold(
      backgroundColor: const Color(0xFF18181A),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // 1. Custom Top Dark AppBar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(backgroundColor: Colors.white12),
                    icon: const Icon(Icons.chevron_left, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Avatar(image: _other?['profile_image'], name: nameToShow),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nameToShow,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (isOnline)
                          const Text(
                            'Online',
                            style: TextStyle(fontSize: 11, color: Colors.white70),
                          ),
                      ],
                    ),
                  ),
                  if (phoneToShow != null && phoneToShow.isNotEmpty)
                    IconButton(
                      tooltip: 'Call',
                      icon: const Icon(Icons.phone_outlined,
                          color: Colors.white, size: 22),
                      onPressed: () => callNumber(context, phoneToShow),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 6),

            // 2. Main Chat Messages Canvas Sheet (Rounded top corners)
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: StreamBuilder<List<ChatMessage>>(
                          stream: _messages,
                          builder: (context, snapshot) {
                            if (snapshot.hasError && !snapshot.hasData) {
                              return LoadError(snapshot.error);
                            }
                            if (!snapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.primary),
                              );
                            }
                            final messages = snapshot.data!.reversed.toList();
                            _markRead(messages, authProvider.uid);
                            return ListView.builder(
                              controller: _scrollController,
                              reverse: true,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 16),
                              itemCount: messages.length,
                              itemBuilder: (context, index) {
                                final msg = messages[index];
                                final older = index + 1 < messages.length
                                    ? messages[index + 1]
                                    : null;
                                final newDay = older == null ||
                                    !DateUtils.isSameDay(
                                        older.createdAt, msg.createdAt);
                                return Column(
                                  key: ValueKey(msg.id),
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (newDay)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        child: Text(
                                          dayLabel(msg.createdAt),
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDarkMode
                                                  ? Colors.white60
                                                  : const Color(0xFF666666)),
                                        ),
                                      ),
                                    _buildMessageItem(
                                        msg, msg.senderId == authProvider.uid),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ),

                      if (_selectedImage != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(_selectedImage!,
                                    width: 60, height: 60, fit: BoxFit.cover),
                              ),
                              const SizedBox(width: 10),
                              const Text('Image attached',
                                  style: TextStyle(fontSize: 13)),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: _sending
                                    ? null
                                    : () => setState(() => _selectedImage = null),
                              ),
                            ],
                          ),
                        ),

                      // 3. Bottom Floating Input Bar
                      SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDarkMode
                                ? const Color(0xFF1E1E1E)
                                : Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 10,
                                offset: const Offset(0, -2),
                              ),
                            ],
                          ),
                          child: _isRecording
                              ? _buildRecordingBar(authProvider)
                              : Row(
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        Icons.photo_library_outlined,
                                        color: isDarkMode
                                            ? Colors.white70
                                            : const Color(0xFF666666),
                                        size: 24,
                                      ),
                                      onPressed: () =>
                                          _pickImage(ImageSource.gallery),
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller: _messageController,
                                        minLines: 1,
                                        maxLines: 4,
                                        style: TextStyle(
                                          color: isDarkMode
                                              ? Colors.white
                                              : Colors.black,
                                          fontSize: 14,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Type a message...',
                                          hintStyle: TextStyle(
                                            color: isDarkMode
                                                ? Colors.white38
                                                : const Color(0xFF9E9E9E),
                                            fontSize: 14,
                                          ),
                                          filled: true,
                                          fillColor: isDarkMode
                                              ? const Color(0xFF2C2C2E)
                                              : const Color(0xFFF2F2F7),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(24),
                                            borderSide: BorderSide.none,
                                          ),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 10,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFE50914),
                                        shape: BoxShape.circle,
                                      ),
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        tooltip: (!_hasText && _selectedImage == null)
                                            ? 'Record a voice message'
                                            : 'Send',
                                        icon: _sending
                                            ? const SizedBox(
                                                width: 20,
                                                height: 20,
                                                child: CircularProgressIndicator(
                                                    color: Colors.white,
                                                    strokeWidth: 2))
                                            : Icon(
                                                (!_hasText && _selectedImage == null)
                                                    ? Icons.mic
                                                    : Icons.send_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                        onPressed: _sending ? null : () {
                                          if (!_hasText &&
                                              _selectedImage == null) {
                                            _startRecording();
                                          } else {
                                            _sendMessage(authProvider);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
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

  Widget _buildMessageItem(ChatMessage message, bool isMe) {
    if (message.type == 'system' || message.senderId == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFFE082)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, size: 16, color: Color(0xFFF57F17)),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message.message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF57F17),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isMe
        ? (isDarkMode ? const Color(0xFFB0000C) : const Color(0xFF1E1E1E))
        : (isDarkMode ? const Color(0xFF2C2C2E) : const Color(0xFFEFEFEF));
    final textColor = isMe
        ? Colors.white
        : (isDarkMode ? Colors.white : const Color(0xFF1A1A1A));
    final secondaryTextColor = isMe
        ? Colors.white70
        : (isDarkMode ? Colors.white60 : const Color(0xFF777777));

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isMe ? 18 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 18),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (message.type == 'image' && message.imageUrl != null)
              GestureDetector(
                onTap: () => openPhoto(context, NetworkImage(message.imageUrl!)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    message.imageUrl!,
                    width: 200,
                    // a fixed height, so the list doesn't move when it loads
                    height: 200,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                        width: 200,
                        height: 200,
                        child: Icon(Icons.broken_image, color: Colors.grey)),
                  ),
                ),
              ),
            if (message.type == 'voice' && message.voiceUrl != null)
              _buildVoiceMessagePlayer(message, isMe, isDarkMode),
            if (message.type != 'voice' && message.message.isNotEmpty)
              Text(
                message.message,
                style: TextStyle(
                  color: textColor,
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              DateFormat('h:mm a').format(message.createdAt),
              style: TextStyle(
                fontSize: 10,
                color: secondaryTextColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceMessagePlayer(
      ChatMessage message, bool isMe, bool isDarkMode) {
    final isPlaying = _playingMessageId == message.id;
    final duration = message.voiceDuration ?? 0;
    final iconTextColor = isMe
        ? Colors.white
        : (isDarkMode ? Colors.white : Colors.black);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          icon: Icon(
            isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill,
            color: iconTextColor,
            size: 32,
          ),
          onPressed: () => _playVoiceMessage(message.id, message.voiceUrl!),
        ),
        const SizedBox(width: 8),
        Icon(
          Icons.graphic_eq,
          color: isMe ? Colors.white70 : Colors.grey,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          _formatDuration(duration),
          style: TextStyle(
            color: iconTextColor,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildRecordingBar(AuthProvider authProvider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _cancelRecording,
          ),
          const SizedBox(width: 6),
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _formatDuration(_recordingDuration),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          const Text('Recording...', style: TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(width: 12),
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.primary,
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.send, color: Colors.white, size: 16),
              onPressed: () => _stopRecording(authProvider),
            ),
          ),
        ],
      ),
    );
  }
}
