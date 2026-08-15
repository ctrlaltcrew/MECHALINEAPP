import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mechaline/models/chat_message.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ClientChatScreen extends StatefulWidget {
  final ServiceRequest? serviceRequest;
  final String? chatId;

  const ClientChatScreen({super.key, this.serviceRequest, this.chatId});

  @override
  State<ClientChatScreen> createState() => _ClientChatScreenState();
}

class _ClientChatScreenState extends State<ClientChatScreen> {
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
  String? _resolvedChatId;
  bool _isLoadingChat = false;
  String _otherUserName = 'Mechanic';
  String? _otherUserPhone;
  String? _otherUserAvatar;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(() {
      final hasText = _messageController.text.trim().isNotEmpty;
      if (hasText != _hasText) {
        setState(() {
          _hasText = hasText;
        });
      }
    });
    _initializeChat();
  }

  Future<void> _initializeChat() async {
    if (widget.chatId != null) {
      setState(() => _resolvedChatId = widget.chatId);
      _fetchOtherParticipantDetails(widget.chatId!);
      return;
    }

    if (widget.serviceRequest != null) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final uid = authProvider.firebaseUser?.uid;
      final mechanicId = widget.serviceRequest!.mechanicId;

      if (uid == null || mechanicId == null || mechanicId.isEmpty) {
        return;
      }

      setState(() => _isLoadingChat = true);

      try {
        final chatId = await ChatService().createChat(
          clientId: uid,
          mechanicId: mechanicId,
          serviceRequestId: widget.serviceRequest!.id,
        );
        setState(() {
          _resolvedChatId = chatId;
          _isLoadingChat = false;
        });
        _fetchOtherParticipantDetails(chatId);
      } catch (e) {
        debugPrint('Error creating chat: $e');
        setState(() => _isLoadingChat = false);
      }
    }
  }

  Future<void> _fetchOtherParticipantDetails(String chatId) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final uid = authProvider.firebaseUser?.uid;
      if (uid == null) return;

      final chatDoc = await FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .get();
      if (!chatDoc.exists) return;

      final participants =
          List<String>.from(chatDoc.data()?['participants'] ?? []);
      final otherUserId =
          participants.firstWhere((id) => id != uid, orElse: () => '');
      if (otherUserId.isEmpty) return;

      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(otherUserId)
          .get();
      if (userDoc.exists && mounted) {
        final data = userDoc.data();
        setState(() {
          _otherUserName = data?['name'] ?? data?['shop_name'] ?? 'Mechanic';
          _otherUserPhone = data?['phone'];
          _otherUserAvatar = data?['profileImage'] ?? data?['avatar'];
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(AuthProvider authProvider) async {
    final uid = authProvider.firebaseUser?.uid;
    if (uid == null) return;

    final text = _messageController.text.trim();
    if (text.isEmpty && _selectedImage == null) return;
    if (_resolvedChatId == null) return;

    _messageController.clear();

    await ChatService().sendMessageToChat(
      chatId: _resolvedChatId!,
      senderId: uid,
      message: text,
      imageFile: _selectedImage,
    );

    setState(() => _selectedImage = null);
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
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
    try {
      await _audioRecorder.stop();
      final uid = authProvider.firebaseUser?.uid;

      if (uid == null || _resolvedChatId == null || _recordingPath == null) {
        setState(() {
          _isRecording = false;
          _recordingPath = null;
          _recordingDuration = 0;
        });
        return;
      }

      final voiceFile = File(_recordingPath!);
      final duration = _recordingDuration;

      await ChatService().sendMessageToChat(
        chatId: _resolvedChatId!,
        senderId: uid,
        message: 'Voice message',
        voiceFile: voiceFile,
        voiceDuration: duration,
      );

      setState(() {
        _isRecording = false;
        _recordingPath = null;
        _recordingDuration = 0;
      });

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      debugPrint('Error stopping recording: $e');
      setState(() {
        _isRecording = false;
        _recordingPath = null;
        _recordingDuration = 0;
      });
    }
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

        _audioPlayer.onPlayerComplete.listen((_) {
          if (mounted) {
            setState(() => _playingMessageId = null);
          }
        });
      }
    } catch (e) {
      debugPrint('Error playing voice message: $e');
      setState(() => _playingMessageId = null);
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

  Future<void> _makePhoneCall(String phoneNumber) async {
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanNumber.isEmpty) return;

    final url = Uri.parse('tel:$cleanNumber');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final nameToShow = widget.serviceRequest?.mechanic?.name ?? _otherUserName;
    final phoneToShow =
        widget.serviceRequest?.mechanic?.phone ?? _otherUserPhone;

    return Scaffold(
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
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: Colors.white12,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFF2C3E50),
                        backgroundImage: _otherUserAvatar != null &&
                                _otherUserAvatar!.isNotEmpty
                            ? NetworkImage(_otherUserAvatar!) as ImageProvider
                            : null,
                        child: (_otherUserAvatar == null ||
                                _otherUserAvatar!.isEmpty)
                            ? Text(
                                nameToShow.isNotEmpty
                                    ? nameToShow[0].toUpperCase()
                                    : 'M',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.greenAccent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF18181A),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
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
                        const SizedBox(height: 2),
                        const Text(
                          'Online',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (phoneToShow != null && phoneToShow.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.phone_outlined,
                          color: Colors.white, size: 22),
                      onPressed: () => _makePhoneCall(phoneToShow),
                    ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert,
                        color: Colors.white, size: 22),
                    color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                    itemBuilder: (context) => [
                      if (phoneToShow != null)
                        PopupMenuItem(
                          value: 'call',
                          child: Row(
                            children: const [
                              Icon(Icons.phone, size: 18),
                              SizedBox(width: 8),
                              Text('Call Mechanic'),
                            ],
                          ),
                        ),
                    ],
                    onSelected: (val) {
                      if (val == 'call' && phoneToShow != null) {
                        _makePhoneCall(phoneToShow);
                      }
                    },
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
                        child: _isLoadingChat
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.primary))
                            : _resolvedChatId == null
                                ? const Center(child: Text('Chat not found'))
                                : StreamBuilder<List<ChatMessage>>(
                                    stream: ChatService()
                                        .getMessagesByChat(_resolvedChatId!),
                                    builder: (context, snapshot) {
                                      if (!snapshot.hasData) {
                                        return const Center(
                                          child: CircularProgressIndicator(
                                              color: AppColors.primary),
                                        );
                                      }
                                      final messages = snapshot.data!;
                                      return ListView.builder(
                                        controller: _scrollController,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 16),
                                        itemCount: messages.length,
                                        itemBuilder: (context, index) {
                                          final msg = messages[index];
                                          final isMe = msg.senderId ==
                                              authProvider.firebaseUser?.uid;
                                          return _buildMessageItem(msg, isMe);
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
                                onPressed: () =>
                                    setState(() => _selectedImage = null),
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
                                      width: 42,
                                      height: 42,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFE50914),
                                        shape: BoxShape.circle,
                                      ),
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        icon: Icon(
                                          (!_hasText && _selectedImage == null)
                                              ? Icons.mic
                                              : Icons.send_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        onPressed: () {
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
        ? const Color(0xFF1E1E1E)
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
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  message.imageUrl!,
                  width: 200,
                  fit: BoxFit.cover,
                ),
              ),
            if (message.type == 'voice' && message.voiceUrl != null)
              _buildVoiceMessagePlayer(message, isMe, isDarkMode),
            if (message.type == 'text' && message.message.isNotEmpty)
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
              DateFormat('hh:mm a').format(message.createdAt),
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
