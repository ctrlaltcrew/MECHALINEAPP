import 'package:mechaline/models/review.dart';
import 'package:mechaline/services/db.dart';

class ReviewService {
  /// Saves the review; the database marks the request reviewed and updates
  /// the mechanic's rating.
  Future<void> submitReview({
    required String serviceRequestId,
    required String clientId,
    required String clientName,
    required String mechanicId,
    required String mechanicName,
    required double rating,
    required String comment,
  }) async {
    await db.from('reviews').insert({
      'client_id': clientId,
      'client_name': clientName,
      'mechanic_id': mechanicId,
      'mechanic_name': mechanicName,
      'service_request_id': serviceRequestId,
      'rating': rating,
      'comment': comment,
    });
  }

  /// The review left for a request, or null.
  Future<Map<String, dynamic>?> getReviewForRequest(String serviceRequestId) async {
    final r = await db
        .from('reviews')
        .select()
        .eq('service_request_id', serviceRequestId)
        .maybeSingle();
    return r == null ? null : row(r);
  }

  /// A mechanic's reviews, newest first.
  Future<List<Review>> getMechanicReviews(String mechanicId, {int limit = 50}) async {
    final res = await db
        .from('reviews')
        .select()
        .eq('mechanic_id', mechanicId)
        .order('created_at', ascending: false)
        .limit(limit);
    return res.map((r) => Review.fromMap(row(r))).toList();
  }

  /// Average rating (0 when none) and number of reviews for a mechanic.
  Future<({double average, int count})> getMechanicRating(String mechanicId) async {
    final p = await db
        .from('profiles')
        .select('rating, total_reviews')
        .eq('id', mechanicId)
        .maybeSingle();
    return (
      average: (p?['rating'] as num?)?.toDouble() ?? 0.0,
      count: (p?['total_reviews'] as num?)?.toInt() ?? 0,
    );
  }
}
