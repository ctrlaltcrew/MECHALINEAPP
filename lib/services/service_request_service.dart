import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/services/chat_service.dart';

const _activeJobStatuses = ['accepted', 'on_the_way', 'arrived', 'in_progress'];

class ServiceRequestService {
  ServiceRequest _model(Map<String, dynamic> r) {
    final m = row(r);
    if (m['client'] is Map<String, dynamic>) m['client'] = appProfile(m['client']);
    return ServiceRequest.fromMap(m, m['id'].toString());
  }

  // -------------------------
  // Live request lists (plain maps with 'id')
  // -------------------------
  /// Realtime streams take one filter, so the first given one runs on the
  /// server (RLS limits rows to what this user may see) and the rest here.
  Stream<List<Map<String, dynamic>>> watchRequests({
    String? clientId,
    String? mechanicId,
    List<String>? statuses,
  }) {
    final base = db.from('service_requests').stream(primaryKey: ['id']);
    final Stream<List<Map<String, dynamic>>> s = clientId != null
        ? base.eq('client_id', clientId)
        : mechanicId != null
            ? base.eq('mechanic_id', mechanicId)
            : statuses != null
                ? base.inFilter('status', statuses)
                : base;
    return s.map((list) => rows(list)
        .where((r) =>
            (clientId == null || r['client_id'] == clientId) &&
            (mechanicId == null || r['mechanic_id'] == mechanicId) &&
            (statuses == null || statuses.contains(r['status'])))
        .toList());
  }

  /// Live single request, null if deleted.
  Stream<Map<String, dynamic>?> watchRequest(String requestId) => db
      .from('service_requests')
      .stream(primaryKey: ['id'])
      .eq('id', requestId)
      .map((l) => l.isEmpty ? null : row(l.first));

  /// Updates fields on a request. [stampField] (e.g. 'cancelled_at') is set to now.
  Future<void> updateRequestFields(String requestId, Map<String, dynamic> fields,
      {String? stampField}) async {
    await db.from('service_requests').update(toDb({
      ...fields..remove('updated_at'),
      if (stampField != null) stampField: nowIso(),
    })).eq('id', requestId);
  }

  // -------------------------
  // Active Requests (Client)
  // -------------------------
  Future<List<ServiceRequest>> getActiveRequests() async {
    final uid = requireUid();
    final res = await db
        .from('service_requests')
        .select()
        .eq('status', 'active')
        .eq('client_id', uid);
    return res.map(_model).toList();
  }

  // -------------------------
  // Active Jobs (Mechanic)
  // -------------------------
  Future<List<ServiceRequest>> getMechanicActiveJobs() async {
    final uid = requireUid();
    final res = await db
        .from('service_requests')
        .select('*, client:profiles!service_requests_client_id_fkey(*)')
        .eq('mechanic_id', uid)
        .inFilter('status', _activeJobStatuses);
    return res.map(_model).toList();
  }

  // -------------------------
  // History
  // -------------------------
  Future<List<ServiceRequest>> getServiceHistory() async {
    final uid = requireUid();
    final res = await db
        .from('service_requests')
        .select()
        .eq('client_id', uid)
        .eq('status', 'completed');
    return res.map(_model).toList();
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
    final uid = requireUid();
    final created = await db.from('service_requests').insert(toDb({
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
      if (scheduledTime != null) 'scheduled_time': scheduledTime,
    })).select('id').single();
    final requestId = created['id'] as String;

    // Photos go to the private bucket; the row stores their paths.
    if (images != null && images.isNotEmpty) {
      final paths = <String>[];
      for (var i = 0; i < images.length; i++) {
        final path = 'service_requests/$requestId/image_$i.jpg';
        await db.storage.from(storageBucket).upload(path, images[i]);
        paths.add(path);
      }
      await db.from('service_requests').update({'images': paths}).eq('id', requestId);
    }

    try {
      await NotificationService().notifyNewServiceRequest(
        requestId: requestId,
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
  // Update Status (assigned mechanic)
  // -------------------------
  /// 'completed' goes through complete_request, which also records the payment
  /// and updates both totals.
  Future<void> updateServiceRequestStatus({
    required String requestId,
    required String status,
    double? finalCost,
  }) async {
    if (status == 'completed') {
      await db.rpc('complete_request', params: {
        'p_request_id': requestId,
        'p_final_cost': finalCost ?? 0,
        'p_payment_method': 'cash',
      });
    } else {
      await db.from('service_requests').update({'status': status}).eq('id', requestId);
    }

    try {
      final r = await db
          .from('service_requests')
          .select('client_id, mechanic_id, title, mechanic:profiles!service_requests_mechanic_id_fkey(name)')
          .eq('id', requestId)
          .maybeSingle();
      if (r == null || r['client_id'] == null || r['mechanic_id'] == null) return;
      final clientId = r['client_id'] as String;
      final mechanicName = (r['mechanic'] as Map?)?['name'] ?? 'Mechanic';
      final serviceTitle = r['title'] ?? 'service';

      final chatService = ChatService();
      final chatId = await chatService.createChat(
        clientId: clientId,
        mechanicId: r['mechanic_id'] as String,
        serviceRequestId: requestId,
      );

      switch (status) {
        case 'in_progress':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '🔧 Mechanic has started working on your vehicle');
          await NotificationService()
              .notifyWorkInProgress(clientId: clientId, mechanicName: mechanicName);
          break;
        case 'on_the_way':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '🚗 Mechanic is on the way to your location');
          await NotificationService()
              .notifyMechanicEnRoute(clientId: clientId, mechanicName: mechanicName);
          break;
        case 'arrived':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '📍 Mechanic has arrived at your location');
          await NotificationService()
              .notifyMechanicArrived(clientId: clientId, mechanicName: mechanicName);
          break;
        case 'completed':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '✅ Work completed! Please review the service.');
          await NotificationService().notifyWorkCompleted(
              clientId: clientId, mechanicName: mechanicName, serviceTitle: serviceTitle);
          break;
      }
    } catch (e) {
      debugPrint('Error sending status update notification: $e');
    }
  }

  // -------------------------
  // Accept Request (Mechanic) — first come, first served
  // -------------------------
  Future<void> acceptServiceRequest({
    required String requestId,
    required double estimatedCost,
  }) async {
    final won = await db.rpc('accept_request', params: {
      'p_request_id': requestId,
      'p_estimated_cost': estimatedCost,
    }) as bool;
    if (!won) throw Exception('Job already taken by another mechanic');

    try {
      final r = await db
          .from('service_requests')
          .select('client_id, title, mechanic:profiles!service_requests_mechanic_id_fkey(name)')
          .eq('id', requestId)
          .single();
      await NotificationService().notifyJobAccepted(
        clientId: r['client_id'] as String,
        mechanicName: (r['mechanic'] as Map?)?['name'] ?? 'Mechanic',
        serviceTitle: r['title'] ?? 'service request',
      );
    } catch (e) {
      debugPrint('Error sending job accepted notification: $e');
    }
  }

  // -------------------------
  // Nearby Requests (Mechanic)
  // -------------------------
  /// Open jobs within the radius of the mechanic's *shop* plus direct requests
  /// to them. Empty for pending or unavailable mechanics (decided by the database).
  Future<List<ServiceRequest>> getNearbyServiceRequests({
    required double latitude,
    required double longitude,
    double radiusKm = 30.0,
  }) async {
    final res = await db.rpc('nearby_requests',
        params: {'p_radius_km': radiusKm.clamp(0, 30)}) as List;
    return res.map((r) => _model(Map<String, dynamic>.from(r as Map))).toList();
  }

  // -------------------------
  // Nearby Mechanics (Client)
  // -------------------------
  /// Each entry: 'user' (app_models.User), 'distanceMeters', 'rating', 'reviewCount'.
  Future<List<Map<String, dynamic>>> getNearbyMechanics({
    required double latitude,
    required double longitude,
    double radiusKm = 30.0,
  }) async {
    final res = await db.rpc('nearby_mechanics', params: {
      'p_lat': latitude,
      'p_lng': longitude,
      'p_radius_km': radiusKm,
    }) as List;
    return res.map((e) {
      final r = Map<String, dynamic>.from(e as Map);
      final p = appProfile({...r, 'user_type': 'mechanic', 'approval_status': 'approved'});
      p['is_online'] = r['is_online'] == true;
      return {
        'user': app_models.User.fromMap(p, p['id'].toString()),
        'distanceMeters': ((r['distance_km'] as num?)?.toDouble() ?? 0) * 1000,
        'rating': (r['rating'] as num?)?.toDouble() ?? 0.0,
        'reviewCount': (r['total_reviews'] as num?)?.toInt() ?? 0,
      };
    }).toList();
  }
}
