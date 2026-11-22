import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mechaline/models/fare.dart';
import 'package:mechaline/services/firestore_utils.dart';

/// One fare per service request: proposed, countered and confirmed here.
class FareService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _fares => _db.collection('fares');

  Query<Map<String, dynamic>> _forRequest(String requestId) =>
      _fares.where('service_request_id', isEqualTo: requestId).limit(1);

  static Fare? _first(QuerySnapshot<Map<String, dynamic>> snap) => snap.docs.isEmpty
      ? null
      : Fare.fromMap(plainData(snap.docs.first), snap.docs.first.id);

  Future<Fare?> getFareForRequest(String requestId) async =>
      _first(await _forRequest(requestId).get());

  Stream<Fare?> watchFareForRequest(String requestId) =>
      _forRequest(requestId).snapshots().map(_first);

  /// Live fares of a client (plain maps with 'id').
  Stream<List<Map<String, dynamic>>> watchClientFares(String clientId) =>
      _fares.where('client_id', isEqualTo: clientId).snapshots().map(docsToMaps);

  /// Proposes a new fare, or updates [existing]. The side submitting
  /// ([byMechanic]) confirms; an earlier confirmation by the other side is kept.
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
      await _fares.add({
        'service_request_id': serviceRequestId,
        'amount': amount,
        'description': description,
        'mechanic_id': mechanicId,
        'client_id': clientId,
        'currency': 'PKR',
        'mechanic_confirmed': byMechanic,
        'client_confirmed': !byMechanic,
        'created_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      });
    } else {
      await updateFare(existing.id, {
        'amount': amount,
        'description': description,
        'mechanic_confirmed': byMechanic || existing.mechanicConfirmed,
        'client_confirmed': !byMechanic || existing.clientConfirmed,
      });
    }
  }

  /// Changes fare fields and stamps updated_at.
  Future<void> updateFare(String fareId, Map<String, dynamic> fields) =>
      _fares.doc(fareId).update({...fields, 'updated_at': FieldValue.serverTimestamp()});
}
