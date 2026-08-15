import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mechaline/models/user.dart';

class ServiceRequest {
  final String id;
  final String clientId;
  final String? mechanicId;
  final String title;
  final String description;
  final String status;

  // Newly added fields
  final String? location;
  final String? serviceType;
  final double? price;
  final String? clientName;
  final String? clientPhone;
  final bool needsCargo; // Whether client needs cargo/transport service
  final double? cargoDistance; // Distance for cargo pricing
  final String? targetMechanicId; // Direct request to specific mechanic shop
  final String? targetMechanicName;

  final double latitude;
  final double longitude;
  final String address;
  final List<String>? images;
  final double? estimatedCost;
  final double? finalCost;
  final DateTime? scheduledTime;
  final DateTime? startTime;
  final DateTime? endTime;
  final User? client;
  final User? mechanic;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool reviewed;

  ServiceRequest({
    required this.id,
    required this.clientId,
    this.mechanicId,
    required this.title,
    required this.description,
    required this.status,
    this.location,
    this.serviceType,
    this.price,
    this.clientName,
    this.clientPhone,
    this.needsCargo = false,
    this.cargoDistance,
    this.targetMechanicId,
    this.targetMechanicName,
    required this.latitude,
    required this.longitude,
    required this.address,
    this.images,
    this.estimatedCost,
    this.finalCost,
    this.scheduledTime,
    this.startTime,
    this.endTime,
    this.client,
    this.mechanic,
    required this.createdAt,
    required this.updatedAt,
    this.reviewed = false,
  });

  // -----------------------------
  // FROM FIRESTORE DOCUMENT
  // -----------------------------
  factory ServiceRequest.fromMap(Map<String, dynamic> data, String docId) {
    double tryDouble(dynamic v) =>
        v == null ? 0.0 : double.tryParse(v.toString()) ?? 0.0;

    DateTime? tryDate(dynamic v) {
      if (v == null) return null;
      if (v is Timestamp) return v.toDate();
      return DateTime.tryParse(v.toString());
    }

    return ServiceRequest(
      id: docId,
      clientId: data['client_id']?.toString() ?? '',
      mechanicId: data['mechanic_id']?.toString(),
      title: data['title'] ?? '',
      description: data['description'] ?? '',
      status: data['status'] ?? '',

      // New fields
      location: data['location'],
      serviceType: data['service_type'],
      price: data['price'] != null ? tryDouble(data['price']) : null,
      clientName: data['client_name'],
      clientPhone: data['client_phone'],
      needsCargo: data['needs_cargo'] ?? false,
      cargoDistance: data['cargo_distance'] != null
          ? tryDouble(data['cargo_distance'])
          : null,
      targetMechanicId: data['target_mechanic_id']?.toString(),
      targetMechanicName: data['target_mechanic_name']?.toString(),

      latitude: tryDouble(data['latitude']),
      longitude: tryDouble(data['longitude']),
      address: data['address'] ?? '',
      images: data['images'] != null ? List<String>.from(data['images']) : null,
      estimatedCost: data['estimated_cost'] != null
          ? tryDouble(data['estimated_cost'])
          : null,
      finalCost:
          data['final_cost'] != null ? tryDouble(data['final_cost']) : null,
      scheduledTime: tryDate(data['scheduled_time']),
      startTime: tryDate(data['start_time']),
      endTime: tryDate(data['end_time']),
      client: data['client'] != null
          ? (data['client'] is List
              ? (data['client'].isEmpty ? null : User.fromJson(data['client']))
              : User.fromJson(data['client']))
          : null,
      mechanic: data['mechanic'] != null
          ? (data['mechanic'] is List
              ? (data['mechanic'].isEmpty
                  ? null
                  : User.fromJson(data['mechanic']))
              : User.fromJson(data['mechanic']))
          : null,
      createdAt: tryDate(data['created_at']) ?? DateTime.now(),
      updatedAt: tryDate(data['updated_at']) ?? DateTime.now(),
      reviewed: data['reviewed'] ?? false,
    );
  }

  // -----------------------------
  // TO MAP (for Firestore)
  // -----------------------------
  Map<String, dynamic> toMap() {
    return {
      'client_id': clientId,
      'mechanic_id': mechanicId,
      'title': title,
      'description': description,
      'status': status,

      // New fields
      'location': location,
      'service_type': serviceType,
      'price': price,
      'client_name': clientName,
      'client_phone': clientPhone,
      'needs_cargo': needsCargo,
      'cargo_distance': cargoDistance,

      'latitude': latitude,
      'longitude': longitude,
      'address': address,
      'images': images,
      'estimated_cost': estimatedCost,
      'final_cost': finalCost,
      'scheduled_time':
          scheduledTime != null ? Timestamp.fromDate(scheduledTime!) : null,
      'start_time': startTime != null ? Timestamp.fromDate(startTime!) : null,
      'end_time': endTime != null ? Timestamp.fromDate(endTime!) : null,
      'client': client?.toMap(),
      'mechanic': mechanic?.toMap(),
      'created_at': Timestamp.fromDate(createdAt),
      'updated_at': Timestamp.fromDate(updatedAt),
      'reviewed': reviewed,
    };
  }

  // -----------------------------
  // COPYWITH
  // -----------------------------
  ServiceRequest copyWith({
    String? id,
    String? clientId,
    String? mechanicId,
    String? title,
    String? description,
    String? status,
    String? location,
    String? serviceType,
    double? price,
    String? clientName,
    String? clientPhone,
    bool? needsCargo,
    double? cargoDistance,
    double? latitude,
    double? longitude,
    String? address,
    List<String>? images,
    double? estimatedCost,
    double? finalCost,
    DateTime? scheduledTime,
    DateTime? startTime,
    DateTime? endTime,
    User? client,
    User? mechanic,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? reviewed,
  }) {
    return ServiceRequest(
      id: id ?? this.id,
      clientId: clientId ?? this.clientId,
      mechanicId: mechanicId ?? this.mechanicId,
      title: title ?? this.title,
      description: description ?? this.description,
      status: status ?? this.status,
      location: location ?? this.location,
      serviceType: serviceType ?? this.serviceType,
      price: price ?? this.price,
      clientName: clientName ?? this.clientName,
      clientPhone: clientPhone ?? this.clientPhone,
      needsCargo: needsCargo ?? this.needsCargo,
      cargoDistance: cargoDistance ?? this.cargoDistance,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      images: images ?? this.images,
      estimatedCost: estimatedCost ?? this.estimatedCost,
      finalCost: finalCost ?? this.finalCost,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      client: client ?? this.client,
      mechanic: mechanic ?? this.mechanic,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      reviewed: reviewed ?? this.reviewed,
    );
  }
}
