import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart'; // FirebaseAuth User
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/user.dart'
    as app_models; // ✅ alias for your app's User model
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/payment_service.dart';
import 'package:mechaline/services/firestore_utils.dart';
import 'package:mechaline/services/review_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class ServiceRequestService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final PaymentService _paymentService = PaymentService();

  // -------------------------
  // Live request lists (plain maps with 'id')
  // -------------------------
  Stream<List<Map<String, dynamic>>> watchRequests({
    String? clientId,
    String? mechanicId,
    List<String>? statuses,
  }) {
    Query<Map<String, dynamic>> q = _db.collection('serviceRequests');
    if (clientId != null) q = q.where('client_id', isEqualTo: clientId);
    if (mechanicId != null) q = q.where('mechanic_id', isEqualTo: mechanicId);
    if (statuses != null) q = q.where('status', whereIn: statuses);
    return q.snapshots().map(docsToMaps);
  }

  /// Live single request, null if deleted.
  Stream<Map<String, dynamic>?> watchRequest(String requestId) => _db
      .collection('serviceRequests')
      .doc(requestId)
      .snapshots()
      .map((d) => d.exists ? docToMap(d) : null);

  /// Updates fields on a request and stamps updated_at.
  /// [stampField] (e.g. 'cancelled_at') is also set to server time.
  Future<void> updateRequestFields(String requestId, Map<String, dynamic> fields,
      {String? stampField}) {
    return _db.collection('serviceRequests').doc(requestId).update({
      ...fields,
      'updated_at': FieldValue.serverTimestamp(),
      if (stampField != null) stampField: FieldValue.serverTimestamp(),
    });
  }

  // -------------------------
  // Active Requests (Client)
  // -------------------------
  Future<List<ServiceRequest>> getActiveRequests() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final snap = await _db
        .collection('serviceRequests')
        .where('status', isEqualTo: 'active')
        .where('client_id', isEqualTo: uid)
        .get();

    return snap.docs
        .map((doc) => ServiceRequest.fromMap(plainData(doc), doc.id))
        .toList();
  }

  // -------------------------
  // Active Jobs (Mechanic)
  // -------------------------
  Future<List<ServiceRequest>> getMechanicActiveJobs() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final snap = await _db
        .collection('serviceRequests')
        .where('mechanic_id', isEqualTo: uid)
        .where('status', whereIn: ['accepted', 'in_progress']).get();

    final requests = <ServiceRequest>[];
    for (var doc in snap.docs) {
      final data = plainData(doc);
      final clientId = data['client_id'];

      // Fetch client details
      if (clientId != null && clientId.isNotEmpty) {
        try {
          final clientDoc = await _db.collection('users').doc(clientId).get();
          if (clientDoc.exists) {
            data['client'] = docToMap(clientDoc);
          }
        } catch (e) {
          debugPrint('Error fetching client data: $e');
        }
      }

      requests.add(ServiceRequest.fromMap(data, doc.id));
    }

    return requests;
  }

  // -------------------------
  // History
  // -------------------------
  Future<List<ServiceRequest>> getServiceHistory() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final snap = await _db
        .collection('serviceRequests')
        .where('client_id', isEqualTo: uid)
        .where('status', isEqualTo: 'completed')
        .get();

    return snap.docs
        .map((doc) => ServiceRequest.fromMap(plainData(doc), doc.id))
        .toList();
  }

  // -------------------------
  // Mechanic History
  // -------------------------
  Future<List<ServiceRequest>> getMechanicServiceHistory() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final snap = await _db
        .collection('serviceRequests')
        .where('mechanic_id', isEqualTo: uid)
        .where('status', isEqualTo: 'completed')
        .orderBy('updated_at', descending: true)
        .get();

    final requests = <ServiceRequest>[];
    for (var doc in snap.docs) {
      final data = plainData(doc);
      final clientId = data['client_id'];

      // Fetch client details
      if (clientId != null && clientId.isNotEmpty) {
        try {
          final clientDoc = await _db.collection('users').doc(clientId).get();
          if (clientDoc.exists) {
            data['client'] = docToMap(clientDoc);
          }
        } catch (e) {
          debugPrint('Error fetching client data: $e');
        }
      }

      requests.add(ServiceRequest.fromMap(data, doc.id));
    }

    return requests;
  }

  // -------------------------
  // Details
  // -------------------------
  Future<ServiceRequest?> getServiceRequestDetails(String requestId) async {
    final snap = await _db.collection('serviceRequests').doc(requestId).get();
    if (!snap.exists) return null;
    return ServiceRequest.fromMap(plainData(snap), snap.id);
  }

  // -------------------------
  // Create Request
  // -------------------------
  Future<void> createServiceRequest({
    required String title,
    required String description,
    required double latitude,
    required double longitude,
    required String address,
    List<File>? images,
    DateTime? scheduledTime,
    bool needsCargo = false,
    double? cargoDistance,
    String? targetMechanicId,
    String? targetMechanicName,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final data = {
      'title': title,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'client_id': uid,
      'status': 'pending',
      'needs_cargo': needsCargo,
      if (cargoDistance != null) 'cargo_distance': cargoDistance,
      if (targetMechanicId != null) 'target_mechanic_id': targetMechanicId,
      if (targetMechanicName != null) 'target_mechanic_name': targetMechanicName,
      'created_at': FieldValue.serverTimestamp(),
      if (scheduledTime != null)
        'scheduled_time': Timestamp.fromDate(scheduledTime),
    };

    final docRef = await _db.collection('serviceRequests').add(data);

    // Upload images if provided
    if (images != null && images.isNotEmpty) {
      final urls = <String>[];
      for (var i = 0; i < images.length; i++) {
        final ref =
            _storage.ref().child('service_requests/${docRef.id}/image_$i.jpg');
        await ref.putFile(images[i]);
        final url = await ref.getDownloadURL();
        urls.add(url);
      }
      await docRef.update({'images': urls});
    }

    // Notify nearby mechanics about the new job
    try {
      await NotificationService().notifyNewServiceRequest(
        requestId: docRef.id,
        title: title,
        latitude: latitude,
        longitude: longitude,
        address: address,
        targetMechanicId: targetMechanicId,
      );
    } catch (e) {
      debugPrint('Error sending notifications: $e');
    }
  }

  // -------------------------
  // Update Status
  // -------------------------
  Future<void> updateServiceRequestStatus({
    required String requestId,
    required String status,
    double? finalCost,
  }) async {
    final update = {
      'status': status,
      if (finalCost != null) 'final_cost': finalCost,
      'updated_at': FieldValue.serverTimestamp(),
      if (status == 'completed') 'completed_at': FieldValue.serverTimestamp(),
    };
    await _db.collection('serviceRequests').doc(requestId).update(update);

    // Get request details for notifications
    try {
      final requestDoc =
          await _db.collection('serviceRequests').doc(requestId).get();
      if (!requestDoc.exists) return;

      final requestData = requestDoc.data()!;
      final clientId = requestData['client_id'];
      final mechanicId = requestData['mechanic_id'];
      final serviceTitle = requestData['title'] ?? 'service';

      if (clientId == null || mechanicId == null) return;

      // Get mechanic name
      final mechanicDoc = await _db.collection('users').doc(mechanicId).get();
      final mechanicName = mechanicDoc.data()?['name'] ?? 'Mechanic';

      // Create chat and send system message + notification based on status
      final chatService = ChatService();
      final chatId = await chatService.createChat(
        clientId: clientId,
        mechanicId: mechanicId,
        serviceRequestId: requestId,
      );

      switch (status) {
        case 'in_progress':
          await chatService.sendSystemMessage(
            chatId: chatId,
            message: '🔧 Mechanic has started working on your vehicle',
          );
          await NotificationService().notifyWorkInProgress(
            clientId: clientId,
            mechanicName: mechanicName,
          );
          break;

        case 'on_the_way':
          await chatService.sendSystemMessage(
            chatId: chatId,
            message: '🚗 Mechanic is on the way to your location',
          );
          await NotificationService().notifyMechanicEnRoute(
            clientId: clientId,
            mechanicName: mechanicName,
          );
          break;

        case 'arrived':
          await chatService.sendSystemMessage(
            chatId: chatId,
            message: '📍 Mechanic has arrived at your location',
          );
          await NotificationService().notifyMechanicArrived(
            clientId: clientId,
            mechanicName: mechanicName,
          );
          break;

        case 'completed':
          await chatService.sendSystemMessage(
            chatId: chatId,
            message: '✅ Work completed! Please review the service.',
          );
          await NotificationService().notifyWorkCompleted(
            clientId: clientId,
            mechanicName: mechanicName,
            serviceTitle: serviceTitle,
          );

          // Record payment and update total spent if final cost is provided
          if (finalCost != null && finalCost > 0) {
            try {
              await _paymentService.recordPayment(
                clientId: clientId,
                serviceRequestId: requestId,
                amount: finalCost,
                paymentMethod:
                    'cash', // Default to cash, can be updated when payment gateway is integrated
                mechanicId: mechanicId,
                metadata: {
                  'service_title': serviceTitle,
                  'completed_at': DateTime.now().toIso8601String(),
                },
              );
              debugPrint(
                  '✅ Payment recorded: Rs $finalCost for request $requestId');
            } catch (e) {
              debugPrint('❌ Error recording payment: $e');
              // Don't throw error - payment tracking is supplementary
            }
          }
          break;
      }
    } catch (e) {
      debugPrint('Error sending status update notification: $e');
    }
  }

  // -------------------------
  // Accept Request (Mechanic)
  // -------------------------
  Future<void> acceptServiceRequest({
    required String requestId,
    required double estimatedCost,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    // Get mechanic and service request details
    final mechanicDoc = await _db.collection('users').doc(uid).get();
    final requestDoc =
        await _db.collection('serviceRequests').doc(requestId).get();

    if (!mechanicDoc.exists || !requestDoc.exists) {
      throw Exception('Mechanic or request not found');
    }

    final mechanicName = mechanicDoc.data()?['name'] ?? 'Mechanic';
    final requestData = requestDoc.data()!;
    final clientId = requestData['client_id'];
    final serviceTitle = requestData['title'] ?? 'service request';

    await _db.collection('serviceRequests').doc(requestId).update({
      'mechanic_id': uid,
      'status': 'accepted',
      'estimated_cost': estimatedCost,
      'accepted_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });

    // Send notification to client
    if (clientId != null) {
      try {
        await NotificationService().notifyJobAccepted(
          clientId: clientId,
          mechanicName: mechanicName,
          serviceTitle: serviceTitle,
        );
      } catch (e) {
        debugPrint('Error sending job accepted notification: $e');
      }
    }
  }

  // -------------------------
  // Nearby Requests (Mechanic)
  // -------------------------
  Future<List<ServiceRequest>> getNearbyServiceRequests({
    required double latitude,
    required double longitude,
    double radiusKm = 50.0,
  }) async {
    final currentMechanicId = _auth.currentUser?.uid;
    final snap = await _db
        .collection('serviceRequests')
        .where('status', isEqualTo: 'pending')
        .get();

    final origin = LatLng(latitude, longitude);
    final locationService = LocationService();

    final requests = <ServiceRequest>[];

    for (final doc in snap.docs) {
      try {
        final data = plainData(doc);

        // Skip jobs that already have a mechanic assigned
        if (data['mechanic_id'] != null &&
            data['mechanic_id'].toString().isNotEmpty) {
          continue;
        }

        // Direct Service Request Filtering:
        // If request is targeted to a specific shop, ONLY that shop should see it!
        final targetMechanicId = data['target_mechanic_id']?.toString();
        if (targetMechanicId != null && targetMechanicId.isNotEmpty) {
          if (currentMechanicId == null || targetMechanicId != currentMechanicId) {
            continue; // Skip this request for other mechanics
          }
          // Direct request to me: show it regardless of distance
          requests.add(ServiceRequest.fromMap(data, doc.id));
          continue;
        }

        // Get request location
        final double reqLat =
            double.tryParse(data['latitude'].toString()) ?? 0.0;
        final double reqLng =
            double.tryParse(data['longitude'].toString()) ?? 0.0;

        if (reqLat == 0.0 && reqLng == 0.0) {
          // Skip requests with invalid coordinates
          continue;
        }

        // Calculate distance to request
        final distanceMeters = locationService.calculateDistance(
          origin,
          LatLng(reqLat, reqLng),
        );

        // Only include if within radius
        if (distanceMeters <= radiusKm * 1000) {
          requests.add(ServiceRequest.fromMap(data, doc.id));
        }
      } catch (e) {
        debugPrint('Error parsing service request doc ${doc.id}: $e');
        continue;
      }
    }

    return requests;
  }

  // -------------------------
  // Nearby Mechanics (Client)
  // -------------------------
  /// Returns a list of mechanics along with their distance (in meters)
  /// from the provided `latitude`/`longitude`.
  ///
  /// Each entry in the returned list is a `Map<String, dynamic>` with keys:
  /// - 'user': an instance of `app_models.User`
  /// - 'distanceMeters': a `double` distance in meters
  Future<List<Map<String, dynamic>>> getNearbyMechanics({
    required double latitude,
    required double longitude,
    double radiusKm = 30.0,
  }) async {
    // Query users collection without strict server-side filtering on user_type
    // to avoid missing documents due to case sensitivity or field variations.
    final snap = await _db.collection('users').get();

    final origin = LatLng(latitude, longitude);
    final locationService = LocationService();

    final results = <Map<String, dynamic>>[];

    for (final doc in snap.docs) {
      try {
        final data = plainData(doc);

        // 1. Filter user_type (case-insensitive check for mechanic)
        final rawUserType =
            (data['user_type'] ?? data['userType'] ?? data['role'])
                ?.toString()
                .toLowerCase() ??
                '';
        if (rawUserType != 'mechanic') {
          continue;
        }

        // 2. Filter approval_status (only skip if explicitly 'pending')
        final approvalStatus =
            (data['approval_status'] ?? data['approvalStatus'])
                ?.toString()
                .toLowerCase();
        if (approvalStatus == 'pending') {
          continue;
        }

        // 3. Extract latitude and longitude flexibly
        double? lat;
        double? lng;

        final locData = data['location'];
        if (locData is Map) {
          final latVal = locData['lat'] ?? locData['latitude'];
          final lngVal = locData['lng'] ?? locData['longitude'];
          if (latVal != null) lat = double.tryParse(latVal.toString());
          if (lngVal != null) lng = double.tryParse(lngVal.toString());
        }

        // Fallback to top-level fields
        lat ??= double.tryParse(
            (data['latitude'] ?? data['lat'])?.toString() ?? '');
        lng ??= double.tryParse(
            (data['longitude'] ?? data['lng'])?.toString() ?? '');

        if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) {
          debugPrint(
              'getNearbyMechanics: Skipping ${doc.id} (${data['name']}) - no location data');
          continue;
        }

        // 4. Calculate distance
        final distanceMeters =
            locationService.calculateDistance(origin, LatLng(lat, lng));
        if (distanceMeters.isNaN || distanceMeters > (radiusKm * 1000.0)) {
          debugPrint(
              'getNearbyMechanics: Mechanic ${doc.id} (${data['name']}) distance ${(distanceMeters / 1000.0).toStringAsFixed(1)}km exceeds $radiusKm km');
          continue;
        }

        debugPrint(
            'getNearbyMechanics: Found mechanic ${doc.id} (${data['name']}) at ${(distanceMeters / 1000.0).toStringAsFixed(1)}km');

        // 5. Fetch reviews in separate try-catch so permission errors don't fail mechanic discovery
        double averageRating = 0.0;
        int reviewCount = 0;

        try {
          final r = await ReviewService().getMechanicRating(doc.id);
          averageRating = r.average;
          reviewCount = r.count;
        } catch (e) {
          debugPrint(
              'getNearbyMechanics: Review fetch failed for ${doc.id}: $e');
        }

        // is_online is never cleared if the app is killed, so treat a
        // mechanic with no heartbeat in 10 min as offline.
        final lastSeen = data['last_seen'];
        data['is_online'] = data['is_online'] == true &&
            lastSeen is DateTime &&
            DateTime.now().difference(lastSeen).inMinutes < 10;

        // Ensure location map is available in standard format
        data['location'] = {
          'lat': lat,
          'lng': lng,
          'latitude': lat,
          'longitude': lng,
        };

        final user = app_models.User.fromMap(data, doc.id);

        results.add({
          'user': user,
          'distanceMeters': distanceMeters,
          'rating': averageRating,
          'reviewCount': reviewCount,
        });
      } catch (e) {
        debugPrint(
            'getNearbyMechanics: Exception parsing doc ${doc.id}: $e');
        continue;
      }
    }

    // Sort by proximity
    results.sort((a, b) => (a['distanceMeters'] as double)
        .compareTo(b['distanceMeters'] as double));
    return results;
  }

  // -------------------------
  // Create lightweight chat session as a ServiceRequest
  // -------------------------
  Future<ServiceRequest> createChatSession({
    required String mechanicId,
    String title = 'Chat',
    String description = '',
    double? latitude,
    double? longitude,
    String address = '',
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw Exception('Not authenticated');

    final data = {
      'title': title,
      'description': description,
      'latitude': latitude ?? 0.0,
      'longitude': longitude ?? 0.0,
      'address': address,
      'client_id': uid,
      'mechanic_id': mechanicId,
      'status': 'chat',
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    };

    final docRef = await _db.collection('serviceRequests').add(data);
    // Wait for the document to exist and read it back
    final snap = await docRef.get();
    return ServiceRequest.fromMap(plainData(snap), docRef.id);
  }
}
