import 'package:mechaline/services/db.dart';

/// Payment history and totals. Payments are recorded, and totals kept, by the
/// database's complete_request function when a job is completed.
class PaymentService {
  Stream<List<Map<String, dynamic>>> _history(String column, String id) => db
      .from('payments')
      .stream(primaryKey: ['id'])
      .eq(column, id)
      .order('created_at', ascending: false)
      .map(rows);

  /// Payment history of a client.
  Stream<List<Map<String, dynamic>>> getClientPaymentHistory(String clientId) =>
      _history('client_id', clientId);

  /// Payment history of a mechanic (earnings).
  Stream<List<Map<String, dynamic>>> getMechanicPaymentHistory(String mechanicId) =>
      _history('mechanic_id', mechanicId);

  Future<double> _total(String id, String column) async {
    try {
      final p = await db.from('profiles').select(column).eq('id', id).maybeSingle();
      return (p?[column] as num?)?.toDouble() ?? 0.0;
    } catch (_) {
      return 0.0;
    }
  }

  Future<double> getClientTotalSpent(String clientId) => _total(clientId, 'total_spent');

  Future<double> getMechanicTotalEarnings(String mechanicId) =>
      _total(mechanicId, 'total_earnings');

  /// Totals are kept in sync by the database; nothing to do.
  Future<void> syncMechanicTotalEarnings(String mechanicId) async {}
}
