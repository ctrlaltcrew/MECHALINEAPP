import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mechaline/services/firestore_utils.dart';

class ReviewService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Saves the review and marks the request as reviewed, together.
  Future<void> submitReview({
    required String serviceRequestId,
    required String clientId,
    required String clientName,
    required String mechanicId,
    required String mechanicName,
    required double rating,
    required String comment,
  }) async {
    final reviewRef = _db.collection('reviews').doc();
    final batch = _db.batch();
    batch.set(reviewRef, {
      'id': reviewRef.id,
      'client_id': clientId,
      'client_name': clientName,
      'mechanic_id': mechanicId,
      'mechanic_name': mechanicName,
      'service_request_id': serviceRequestId,
      'rating': rating,
      'comment': comment,
      'created_at': FieldValue.serverTimestamp(),
    });
    batch.update(_db.collection('serviceRequests').doc(serviceRequestId),
        {'reviewed': true});
    await batch.commit();
  }

  /// The review left for a request, or null.
  Future<Map<String, dynamic>?> getReviewForRequest(String serviceRequestId) async {
    final snap = await _db
        .collection('reviews')
        .where('service_request_id', isEqualTo: serviceRequestId)
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : docToMap(snap.docs.first);
  }

  /// Average rating (0 when none) and number of reviews for a mechanic.
  Future<({double average, int count})> getMechanicRating(String mechanicId) async {
    final snap = await _db
        .collection('reviews')
        .where('mechanic_id', isEqualTo: mechanicId)
        .get();
    if (snap.docs.isEmpty) return (average: 0.0, count: 0);
    final total = snap.docs.fold<double>(
        0, (sum, d) => sum + ((d.data()['rating'] as num?)?.toDouble() ?? 0));
    return (average: total / snap.docs.length, count: snap.docs.length);
  }
}
