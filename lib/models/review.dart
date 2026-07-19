import 'package:cloud_firestore/cloud_firestore.dart';

class Review {
  final String id;
  final String clientId;
  final String clientName;
  final String mechanicId;
  final String mechanicName;
  final String serviceRequestId;
  final double rating; // 1-5 stars
  final String comment;
  final DateTime createdAt;

  Review({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.mechanicId,
    required this.mechanicName,
    required this.serviceRequestId,
    required this.rating,
    required this.comment,
    required this.createdAt,
  });

  factory Review.fromMap(Map<String, dynamic> map) {
    return Review(
      id: map['id'] ?? '',
      clientId: map['client_id'] ?? '',
      clientName: map['client_name'] ?? '',
      mechanicId: map['mechanic_id'] ?? '',
      mechanicName: map['mechanic_name'] ?? '',
      serviceRequestId: map['service_request_id'] ?? '',
      rating: (map['rating'] ?? 0).toDouble(),
      comment: map['comment'] ?? '',
      createdAt: map['created_at'] is Timestamp
          ? (map['created_at'] as Timestamp).toDate()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'client_id': clientId,
      'client_name': clientName,
      'mechanic_id': mechanicId,
      'mechanic_name': mechanicName,
      'service_request_id': serviceRequestId,
      'rating': rating,
      'comment': comment,
      'created_at': Timestamp.fromDate(createdAt),
    };
  }
}
