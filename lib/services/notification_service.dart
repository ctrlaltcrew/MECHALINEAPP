import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mechaline/services/db.dart';

/// Push notifications. The server (Edge Function `send-push`) decides who gets
/// what; this class only registers the phone and shows pushes while the app is
/// open (Android shows them itself when the app is in the background or closed).
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static const _channel = AndroidNotificationChannel(
    'mechaline_channel', // same id the server puts on every push
    'MechaLine Notifications',
    description: 'Notifications for service requests and updates',
    importance: Importance.high,
  );

  /// Data of every push received while the app is open (`type`: new_job,
  /// job_taken, accepted, fare, message, ...). Screens listen to refresh.
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get events => _events.stream;

  /// Opens the screen for a tapped push (set in main.dart, which knows the screens).
  void Function(Map<String, dynamic> data)? onOpen;

  /// False while the splash is up: a tap then waits in [_pending], otherwise
  /// its screen would open on top of the splash.
  bool splashDone = false;
  Map<String, dynamic>? _pending;
  bool _launchChecked = false;

  /// The chat on screen: its messages need no notification.
  String? openChatId;

  bool _isInitialized = false;
  String? _token;
  StreamSubscription<String>? _tokenSub;

  Future<void> initialize() async {
    if (_isInitialized) return;

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      iOS: DarwinInitializationSettings(),
    );
    await _notifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (r) {
        if (r.payload != null) _open(jsonDecode(r.payload!));
      },
    );
    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    FirebaseMessaging.onMessage.listen((m) {
      _events.add(m.data);
      final n = m.notification;
      if (n != null && (openChatId == null || m.data['chat_id'] != openChatId)) {
        showNotification(
            id: m.hashCode,
            title: n.title ?? 'MechaLine',
            body: n.body ?? '',
            payload: jsonEncode(m.data));
      }
    });
    // Tapped while the app was in the background.
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));

    _isInitialized = true;
  }

  void _open(Map<String, dynamic> data) =>
      splashDone ? onOpen?.call(data) : _pending = data;

  /// Tapped while the app was closed: call once the home screen is shown.
  Future<void> openInitialPush() async {
    try {
      var data = _pending ??
          (await FirebaseMessaging.instance.getInitialMessage())?.data;
      _pending = null;
      // One the app showed itself (it was open then, closed since).
      if (data == null && !_launchChecked) {
        final launch = await _notifications.getNotificationAppLaunchDetails();
        final payload = launch?.notificationResponse?.payload;
        if (launch?.didNotificationLaunchApp == true && payload != null) {
          data = jsonDecode(payload) as Map<String, dynamic>;
        }
      }
      _launchChecked = true;
      if (data != null) onOpen?.call(data);
    } catch (e) {
      debugPrint('Initial push failed: $e');
    }
  }

  /// After sign-in: ask for permission and save this phone's token for the user.
  Future<void> registerDevice() async {
    if (currentUid == null) return;
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      _token = await fm.getToken();
      if (_token != null) await _save(_token!);
      await _tokenSub?.cancel();
      _tokenSub = fm.onTokenRefresh.listen((t) {
        _token = t;
        _save(t);
      });
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> _save(String token) async {
    if (currentUid == null) return;
    await db.rpc('register_device_token', params: {
      'p_token': token,
      'p_platform': Platform.isIOS ? 'ios' : 'android',
    });
  }

  /// Before sign-out (needs the session): stop pushes to this phone.
  Future<void> unregisterDevice() async {
    // The next person on this phone must not read this user's notifications.
    _notifications.cancelAll().catchError(
        (Object e) => debugPrint('Clearing notifications failed: $e'));
    await _tokenSub?.cancel();
    _tokenSub = null;
    final t = _token ?? await FirebaseMessaging.instance.getToken();
    _token = null;
    if (t == null) return;
    try {
      // Without a session the server can't be told: make the token useless.
      if (currentUid == null) return await FirebaseMessaging.instance.deleteToken();
      await db.rpc('unregister_device_token', params: {'p_token': t});
    } catch (e) {
      debugPrint('Push unregister failed: $e');
    }
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await _notifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }
}
