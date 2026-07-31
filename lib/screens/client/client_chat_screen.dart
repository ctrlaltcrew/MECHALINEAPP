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
import 'package:mechaline/services/chat_service.dart'; // ✅ new Firebase service
import 'package:mechaline/utils/constants.dart';
import 'package:intl/intl.dart';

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
    // If chatId is provided directly, use it
    if (widget.chatId != null) {
      setState(() => _resolvedChatId = widget.chatId);
      return;
    }

    // If serviceRequest is provided, create or find the chat
    if (widget.serviceRequest != null) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final uid = authProvider.firebaseUser?.uid;
      final mechanicId = widget.serviceRequest!.mechanicId;

      if (uid == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to chat')),
          );
        }
        return;
      }

      if (mechanicId == null || mechanicId.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Mechanic information not available')),
          );
        }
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
      } catch (e) {
        debugPrint('Error creating chat: $e');
        setState(() => _isLoadingChat = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to create chat: $e')),
          );
        }
      }
    }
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
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _startRecording() async {
    try {
      // Request microphone permission
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone permission is required')),
          );
        }
        return;
      }

      // Get temporary directory for recording
      final tempDir = await getTemporaryDirectory();
      final path =
          '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(const RecordConfig(), path: path);

      setState(() {
        _isRecording = true;
        _recordingPath = path;
        _recordingDuration = 0;
      });

      // Update duration every second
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start recording: $e')),
        );
      }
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

      // Send voice message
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

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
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
    } catch (e) {
      debugPrint('Error canceling recording: $e');
    }
    setState(() {
      _isRecording = false;
      _recordingPath = null;
      _recordingDuration = 0;
    });
  }

  Future<void> _playVoiceMessage(String messageId, String voiceUrl) async {
    try {
      if (_playingMessageId == messageId) {
        // Stop playing
        await _audioPlayer.stop();
        setState(() => _playingMessageId = null);
      } else {
        // Start playing
        await _audioPlayer.stop();
        await _audioPlayer.play(UrlSource(voiceUrl));
        setState(() => _playingMessageId = messageId);

        // Listen for completion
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
    if (cleanNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
      return;
    }

    final url = Uri.parse('tel:$cleanNumber');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Cannot make phone call')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor:
          isDarkMode ? const Color(0xFF1A1A1A) : AppColors.lightBackground,
      appBar: AppBar(
        title: Text(widget.serviceRequest?.mechanic?.name ??
            (widget.chatId != null ? 'Chat' : 'Mechanic')),
        actions: [
          if (widget.serviceRequest?.mechanic?.phone != null)
            IconButton(
              icon: const Icon(Icons.phone),
              onPressed: () =>
                  _makePhoneCall(widget.serviceRequest!.mechanic!.phone),
              tooltip: 'Call Mechanic',
            ),
        ],
      ),
      body: Column(
        children: [
          // ✅ StreamBuilder for Firestore messages
          Expanded(
            child: _isLoadingChat
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primary))
                : _resolvedChatId == null
                    ? const Center(child: Text('Chat not found'))
                    : StreamBuilder<List<ChatMessage>>(
                        stream:
                            ChatService().getMessagesByChat(_resolvedChatId!),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData)
                            return const Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.primary));
                          final messages = snapshot.data!;
                          return ListView.builder(
                            controller: _scrollController,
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
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Image.file(_selectedImage!,
                      width: 60, height: 60, fit: BoxFit.cover),
                  const Spacer(),
                  IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _selectedImage = null)),
                ],
              ),
            ),

          // Input bar
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: _isRecording
                  ? _buildRecordingBar(authProvider)
                  : Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.photo),
                          onPressed: () => _pickImage(ImageSource.gallery),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            minLines: 1,
                            maxLines: 3,
                            decoration: InputDecoration(
                              hintText: 'Type a message',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (!_hasText && _selectedImage == null)
                          CircleAvatar(
                            backgroundColor: AppColors.primary,
                            child: IconButton(
                              icon: const Icon(Icons.mic, color: Colors.white),
                              onPressed: _startRecording,
                            ),
                          )
                        else
                          CircleAvatar(
                            backgroundColor: AppColors.primary,
                            child: IconButton(
                              icon: const Icon(Icons.send, color: Colors.white),
                              onPressed: () => _sendMessage(authProvider),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(ChatMessage message, bool isMe) {
    // ✅ Handle system messages differently
    if (message.type == 'system' || message.senderId == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.amber[100],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber[300]!, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.info_outline, size: 16, color: Colors.amber[900]),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.amber[900],
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Regular user messages
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isMe
        ? AppColors.primary
        : (isDarkMode ? const Color(0xFF2C2C2E) : Colors.grey[200]!);
    final textColor = isMe
        ? Colors.white
        : (isDarkMode ? Colors.white : Colors.black);
    final secondaryTextColor = isMe
        ? Colors.white70
        : (isDarkMode ? Colors.white70 : Colors.black54);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.type == 'image' && message.imageUrl != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(message.imageUrl!,
                    width: 200, fit: BoxFit.cover),
              ),
            if (message.type == 'voice' && message.voiceUrl != null)
              _buildVoiceMessagePlayer(message, isMe, isDarkMode),
            if (message.type == 'text' && message.message.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                message.message,
                style: TextStyle(color: textColor),
              ),
            ],
            if (message.type != 'voice') const SizedBox(height: 4),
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

  Widget _buildVoiceMessagePlayer(ChatMessage message, bool isMe, bool isDarkMode) {
    final isPlaying = _playingMessageId == message.id;
    final duration = message.voiceDuration ?? 0;
    final iconTextColor = isMe
        ? Colors.white
        : (isDarkMode ? Colors.white : Colors.black);
    final secondaryTextColor = isMe
        ? Colors.white70
        : (isDarkMode ? Colors.white70 : Colors.black54);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(
            isPlaying ? Icons.pause : Icons.play_arrow,
            color: iconTextColor,
          ),
          onPressed: () => _playVoiceMessage(message.id, message.voiceUrl!),
        ),
        const SizedBox(width: 8),
        Icon(
          Icons.graphic_eq,
          color: secondaryTextColor,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          _formatDuration(duration),
          style: TextStyle(
            color: iconTextColor,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildRecordingBar(AuthProvider authProvider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.error.withOpacity(0.1),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _cancelRecording,
          ),
          const SizedBox(width: 8),
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: Colors.red,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatDuration(_recordingDuration),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Spacer(),
          const Text('Slide to cancel', style: TextStyle(color: Colors.grey)),
          const SizedBox(width: 16),
          CircleAvatar(
            backgroundColor: AppColors.primary,
            child: IconButton(
              icon: const Icon(Icons.send, color: Colors.white),
              onPressed: () => _stopRecording(authProvider),
            ),
          ),
        ],
      ),
    );
  }
}
