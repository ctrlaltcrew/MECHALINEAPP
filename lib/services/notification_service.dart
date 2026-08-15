import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'dart:math' as math;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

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

  // Calculate distance between two coordinates in kilometers
  double _calculateDistance(
      double lat1, double lon1, double lat2, double lon2) {
    const p = 0.017453292519943295; // Math.PI / 180
    final a = 0.5 -
        math.cos((lat2 - lat1) * p) / 2 +
        math.cos(lat1 * p) *
            math.cos(lat2 * p) *
            (1 - math.cos((lon2 - lon1) * p)) /
            2;
    return 12742 * math.asin(math.sqrt(a)); // 2 * R; R = 6371 km
  }

  Future<void> startListeningForNearbyJobs() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    // Get mechanic's profile to check if they're a mechanic
    final mechanicDoc = await _db.collection('users').doc(uid).get();
    if (!mechanicDoc.exists || mechanicDoc.data()?['user_type'] != 'mechanic') {
      return;
    }

    // Get mechanic's location
    final mechanicLocation = mechanicDoc.data()?['location'] as Map?;
    final approvalStatus = mechanicDoc.data()?['approval_status'] ?? 'approved';
    if (mechanicLocation == null || approvalStatus == 'pending') return;

    final double? mechanicLat = (mechanicLocation['lat'] ?? mechanicLocation['latitude']) != null
        ? double.tryParse((mechanicLocation['lat'] ?? mechanicLocation['latitude']).toString())
        : null;
    final double? mechanicLon = (mechanicLocation['lng'] ?? mechanicLocation['longitude']) != null
        ? double.tryParse((mechanicLocation['lng'] ?? mechanicLocation['longitude']).toString())
        : null;
    if (mechanicLat == null || mechanicLon == null) return;

    // Listen for new service requests
    _db
        .collection('serviceRequests')
        .where('status', isEqualTo: 'pending')
        .orderBy('created_at', descending: true)
        .limit(10)
        .snapshots()
        .listen((snapshot) async {
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;

          final jobLat = (data['latitude'] ?? data['lat']) != null
              ? double.tryParse((data['latitude'] ?? data['lat']).toString())
              : null;
          final jobLon = (data['longitude'] ?? data['lng']) != null
              ? double.tryParse((data['longitude'] ?? data['lng']).toString())
              : null;
          if (jobLat == null || jobLon == null) continue;

          final targetMechanicId = data['target_mechanic_id']?.toString();
          if (targetMechanicId != null && targetMechanicId.isNotEmpty) {
            if (targetMechanicId != uid) continue; // Only notify the target mechanic shop!
          }

          // Calculate distance
          final distance =
              _calculateDistance(mechanicLat, mechanicLon, jobLat, jobLon);

          // Notify if targeted or within 50 km broadcast radius
          if (targetMechanicId == uid || distance <= 50) {
            final title = data['title'] ?? 'New Service Request';
            final address = data['address'] ?? 'Near your location';

            await showNotification(
              id: change.doc.id.hashCode,
              title: targetMechanicId == uid ? '📌 Direct Job Booking!' : '🔧 New Job Nearby!',
              body: '$title - ${distance.toStringAsFixed(1)} km away\n$address',
              payload: change.doc.id,
            );
          }
        }
      }
    });
  }

  Future<void> notifyNewServiceRequest({
    required String requestId,
    required String title,
    required double latitude,
    required double longitude,
    required String address,
    String? targetMechanicId,
  }) async {
    // If targeted to a specific mechanic shop, notify ONLY that mechanic
    if (targetMechanicId != null && targetMechanicId.isNotEmpty) {
      final mechanicDoc = await _db.collection('users').doc(targetMechanicId).get();
      if (mechanicDoc.exists) {
        debugPrint('Direct notification sent to target mechanic: $targetMechanicId for job: $title');
      }
      return;
    }

    // Otherwise broadcast to all mechanics within 50 km
    final mechanicsSnap = await _db
        .collection('users')
        .where('user_type', isEqualTo: 'mechanic')
        .get();

    for (var mechanicDoc in mechanicsSnap.docs) {
      final mechanicData = mechanicDoc.data();
      final approvalStatus = mechanicData['approval_status'] ?? 'approved';
      if (approvalStatus == 'pending') continue;

      final mechanicLocation = mechanicData['location'] as Map?;
      if (mechanicLocation == null) continue;

      final double? mechanicLat = (mechanicLocation['lat'] ?? mechanicLocation['latitude']) != null
          ? double.tryParse((mechanicLocation['lat'] ?? mechanicLocation['latitude']).toString())
          : null;
      final double? mechanicLon = (mechanicLocation['lng'] ?? mechanicLocation['longitude']) != null
          ? double.tryParse((mechanicLocation['lng'] ?? mechanicLocation['longitude']).toString())
          : null;
      if (mechanicLat == null || mechanicLon == null) continue;

      // Calculate distance
      final distance =
          _calculateDistance(mechanicLat, mechanicLon, latitude, longitude);

      // Send notification if within 50 km broadcast radius and notifications enabled
      if (distance <= 50 && (mechanicData['notifications_enabled'] ?? true)) {
        debugPrint(
            'Would notify ${mechanicDoc.id}: $title is ${distance.toStringAsFixed(1)} km away');
      }
    }
  }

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
