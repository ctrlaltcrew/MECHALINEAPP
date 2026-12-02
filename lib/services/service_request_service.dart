import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/services/chat_service.dart';

/// A mechanic is working on these (accepted until completed).
const activeJobStatuses = ['accepted', 'on_the_way', 'arrived', 'in_progress'];

class ServiceRequestService {
  ServiceRequest _model(Map<String, dynamic> r) {
    final m = row(r);
    if (m['client'] is Map<String, dynamic>) m['client'] = appProfile(m['client']);
    if (m['mechanic'] is Map<String, dynamic>) m['mechanic'] = appProfile(m['mechanic']);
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
    Stream<List<Map<String, dynamic>>> open() {
      final base = db.from('service_requests').stream(primaryKey: ['id']);
      return clientId != null
          ? base.eq('client_id', clientId)
          : mechanicId != null
              ? base.eq('mechanic_id', mechanicId)
              : statuses != null
                  ? base.inFilter('status', statuses)
                  : base;
    }

    return live(open).map((list) => rows(list)
        .where((r) =>
            (clientId == null || r['client_id'] == clientId) &&
            (mechanicId == null || r['mechanic_id'] == mechanicId) &&
            (statuses == null || statuses.contains(r['status'])))
        .toList()
      ..sort((a, b) => (b['created_at'] as DateTime).compareTo(a['created_at'] as DateTime)));
  }

  /// Live single request, null if deleted.
  Stream<Map<String, dynamic>?> watchRequest(String requestId) => live(() => db
      .from('service_requests')
      .stream(primaryKey: ['id'])
      .eq('id', requestId)
      .map((l) => l.isEmpty ? null : row(l.first)));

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
        .inFilter('status', ['pending', ...activeJobStatuses])
        .eq('client_id', uid)
        .order('created_at', ascending: false);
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
        .inFilter('status', activeJobStatuses)
        .order('accepted_at', ascending: true);
    return res.map(_model).toList();
  }

  /// The mechanic's finished jobs with the client, newest first; live.
  Stream<List<ServiceRequest>> watchMechanicHistory() {
    final uid = requireUid();
    return watchRequests(mechanicId: uid, statuses: ['completed']).asyncMap((_) async {
      final res = await db
          .from('service_requests')
          .select('*, client:profiles!service_requests_client_id_fkey(*)')
          .eq('mechanic_id', uid)
          .eq('status', 'completed')
          .order('completed_at', ascending: false);
      return res.map(_model).toList();
    });
  }

  // -------------------------
  // History
  // -------------------------
  /// All of the client's requests with the mechanic, newest first.
  Future<List<ServiceRequest>> getServiceHistory() async {
    final uid = requireUid();
    final res = await db
        .from('service_requests')
        .select('*, mechanic:profiles!service_requests_mechanic_id_fkey(*)')
        .eq('client_id', uid)
        .order('created_at', ascending: false);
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
    // Pushes to nearby mechanics are sent by the database (send-push).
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
          .select('client_id, mechanic_id')
          .eq('id', requestId)
          .maybeSingle();
      if (r == null || r['client_id'] == null || r['mechanic_id'] == null) return;
      final chatService = ChatService();
      final chatId = await chatService.createChat(
        clientId: r['client_id'] as String,
        mechanicId: r['mechanic_id'] as String,
        serviceRequestId: requestId,
      );

      switch (status) {
        case 'in_progress':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '🔧 Mechanic has started working on your vehicle');
          break;
        case 'on_the_way':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '🚗 Mechanic is on the way to your location');
          break;
        case 'arrived':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '📍 Mechanic has arrived at your location');
          break;
        case 'completed':
          await chatService.sendSystemMessage(
              chatId: chatId, message: '✅ Work completed! Please review the service.');
          break;
      }
    } catch (e) {
      debugPrint('Error sending status chat message: $e');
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
  }

  // -------------------------
  // Nearby Requests (Mechanic)
  // -------------------------
  /// Open jobs within the radius of the mechanic's *shop* plus direct requests
  /// to them. Empty for pending or unavailable mechanics (decided by the database).
  Future<List<ServiceRequest>> getNearbyServiceRequests({double radiusKm = 30.0}) async {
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
