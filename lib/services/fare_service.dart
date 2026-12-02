import 'package:mechaline/models/fare.dart';
import 'package:mechaline/services/db.dart';

/// One fare per service request: proposed, countered and confirmed here.
/// The database lets each side set only its own confirmation, clears the other
/// side's when the amount changes, and stamps confirmed_at when both agree.
class FareService {
  static Fare? _first(List<Map<String, dynamic>> l) {
    if (l.isEmpty) return null;
    final m = row(l.first);
    return Fare.fromMap(m, m['id'].toString());
  }

  Future<Fare?> getFareForRequest(String requestId) async => _first(
      await db.from('fares').select().eq('service_request_id', requestId).limit(1));

  Stream<Fare?> watchFareForRequest(String requestId) => live(() => db
      .from('fares')
      .stream(primaryKey: ['id'])
      .eq('service_request_id', requestId)
      .map(_first));

  /// Live fares of a client (plain maps with 'id').
  Stream<List<Map<String, dynamic>>> watchClientFares(String clientId) => live(() => db
      .from('fares')
      .stream(primaryKey: ['id'])
      .eq('client_id', clientId)
      .map(rows));

  /// Proposes a new fare, or updates [existing]. The side submitting
  /// ([byMechanic]) confirms.
  Future<void> submitFare({
    required String serviceRequestId,
    required String mechanicId,
    required String clientId,
    required double amount,
    required String description,
    required bool byMechanic,
    Fare? existing,
  }) async {
    if (existing == null) {
      await db.from('fares').insert({
        'service_request_id': serviceRequestId,
        'amount': amount,
        'description': description,
        'mechanic_id': mechanicId,
        'client_id': clientId,
        'currency': 'PKR',
      });
    } else {
      await updateFare(existing.id, {
        'amount': amount,
        'description': description,
        if (byMechanic) 'mechanic_confirmed': true else 'client_confirmed': true,
      });
    }
  }

  /// Changes fare fields (amount, description, own confirmation).
  Future<void> updateFare(String fareId, Map<String, dynamic> fields) =>
      db.from('fares').update(toDb(fields
        ..remove('updated_at')
        ..remove('confirmed_at'))).eq('id', fareId);
}
