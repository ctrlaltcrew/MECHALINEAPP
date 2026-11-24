import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'dart:async';
import 'package:mechaline/services/db.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  StreamSubscription<List<Map<String, dynamic>>>? _jobsSub;

  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) return;

    const initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const initializationSettingsIOS = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _notifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    _isInitialized = true;
  }

  void _onNotificationTapped(NotificationResponse response) {
    // Handle notification tap - can navigate to specific screens
    print('Notification tapped: ${response.payload}');
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'mechaline_channel',
      'MechaLine Notifications',
      channelDescription: 'Notifications for service requests and updates',
      importance: Importance.high,
      priority: Priority.high,
      showWhen: true,
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notifications.show(id, title, body, notificationDetails,
        payload: payload);
  }


  /// While the app is open, shows a local notification for each new job this
  /// mechanic can take (the database decides which ones: nearby or direct).
  Future<void> startListeningForNearbyJobs() async {
    if (currentUid == null) return;
    await _jobsSub?.cancel();
    Set<String>? seen;
    _jobsSub = db
        .from('service_requests')
        .stream(primaryKey: ['id'])
        .eq('status', 'pending')
        .listen((list) async {
      final open = await db.rpc('nearby_requests') as List;
      final ids = {for (final r in open) r['id'] as String};
      if (seen == null) {
        seen = ids; // jobs already open when listening started
        return;
      }
      for (final r in open) {
        final id = r['id'] as String;
        if (!seen!.add(id)) continue;
        final direct = r['target_mechanic_id'] == currentUid;
        await showNotification(
          id: id.hashCode,
          title: direct ? '📌 Direct Job Booking!' : '🔧 New Job Nearby!',
          body: '${r['title'] ?? 'New Service Request'}\n${r['address'] ?? 'Near your location'}',
          payload: id,
        );
      }
      seen!.retainAll(ids);
    });
  }

  /// Phase 6: push to nearby mechanics from the server
  /// (nearby_mechanics_for_request gives them nearest first).
  Future<void> notifyNewServiceRequest({
    required String requestId,
    required String title,
    required double latitude,
    required double longitude,
    required String address,
    String? targetMechanicId,
  }) async {}

  /// Notify client when mechanic accepts their job
  Future<void> notifyJobAccepted({
    required String clientId,
    required String mechanicName,
    required String serviceTitle,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '✅ Mechanic Accepted!',
        body:
            '$mechanicName has accepted your request for $serviceTitle. Fare negotiation will begin.',
        payload: 'job_accepted',
      );
    } catch (e) {
      debugPrint('Error sending job accepted notification: $e');
    }
  }

  /// Notify client when mechanic proposes a fare
  Future<void> notifyFareProposed({
    required String clientId,
    required String mechanicName,
    required double fareAmount,
    required String serviceTitle,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '💰 New Fare Proposal',
        body:
            '$mechanicName proposed Rs ${fareAmount.toStringAsFixed(0)} for $serviceTitle. Review and confirm.',
        payload: 'fare_proposed',
      );
    } catch (e) {
      debugPrint('Error sending fare proposed notification: $e');
    }
  }

  /// Notify mechanic when client confirms fare
  Future<void> notifyFareConfirmed({
    required String mechanicId,
    required String clientName,
    required double fareAmount,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '✅ Fare Confirmed!',
        body:
            '$clientName confirmed the fare of Rs ${fareAmount.toStringAsFixed(0)}. You can start the work.',
        payload: 'fare_confirmed',
      );
    } catch (e) {
      debugPrint('Error sending fare confirmed notification: $e');
    }
  }

  /// Notify when someone proposes a counter-offer
  Future<void> notifyFareCounterOffer({
    required String userId,
    required String senderName,
    required double newAmount,
    required String serviceTitle,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '💰 New Fare Counter-Offer',
        body:
            '$senderName proposed Rs ${newAmount.toStringAsFixed(0)} for $serviceTitle',
        payload: 'fare_counter_offer',
      );
    } catch (e) {
      debugPrint('Error sending counter-offer notification: $e');
    }
  }

  /// Notify client when mechanic is on the way
  Future<void> notifyMechanicEnRoute({
    required String clientId,
    required String mechanicName,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '🚗 Mechanic On The Way',
        body: '$mechanicName is heading to your location',
        payload: 'mechanic_enroute',
      );
    } catch (e) {
      debugPrint('Error sending enroute notification: $e');
    }
  }

  /// Notify client when mechanic has arrived
  Future<void> notifyMechanicArrived({
    required String clientId,
    required String mechanicName,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '📍 Mechanic Arrived',
        body: '$mechanicName has arrived at your location',
        payload: 'mechanic_arrived',
      );
    } catch (e) {
      debugPrint('Error sending arrival notification: $e');
    }
  }

  /// Notify client when work is in progress
  Future<void> notifyWorkInProgress({
    required String clientId,
    required String mechanicName,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '🔧 Work Started',
        body: '$mechanicName has started working on your vehicle',
        payload: 'work_in_progress',
      );
    } catch (e) {
      debugPrint('Error sending work progress notification: $e');
    }
  }

  /// Notify client when work is completed
  Future<void> notifyWorkCompleted({
    required String clientId,
    required String mechanicName,
    required String serviceTitle,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '✅ Work Completed',
        body:
            '$mechanicName completed $serviceTitle. Please review the service.',
        payload: 'work_completed',
      );
    } catch (e) {
      debugPrint('Error sending completion notification: $e');
    }
  }

  /// Notify when someone sends a chat message
  Future<void> notifyNewChatMessage({
    required String receiverId,
    required String senderName,
    required String message,
  }) async {
    try {
      await showNotification(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: '💬 New Message from $senderName',
        body: message.length > 50 ? '${message.substring(0, 50)}...' : message,
        payload: 'new_message',
      );
    } catch (e) {
      debugPrint('Error sending chat notification: $e');
    }
  }
}
