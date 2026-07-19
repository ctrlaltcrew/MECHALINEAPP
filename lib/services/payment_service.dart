import 'package:cloud_firestore/cloud_firestore.dart';

/// Payment service for tracking client spending and payment integrations
/// Ready for EasyPaisa, bank transfer, and other payment gateway integrations
class PaymentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // ===================
  // UPDATE TOTAL SPENT
  // ===================
  /// Updates the total_spent field for a client after payment
  /// This is called after payment is confirmed (EasyPaisa, bank, etc.)
  Future<void> updateClientTotalSpent(String clientId, double amount) async {
    try {
      final userRef = _firestore.collection('users').doc(clientId);

      // Use transaction to ensure atomicity
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(userRef);

        if (!snapshot.exists) {
          throw Exception('Client not found');
        }

        final currentTotal = double.tryParse(
                snapshot.data()?['total_spent']?.toString() ?? '0') ??
            0.0;
        final newTotal = currentTotal + amount;

        transaction.update(userRef, {
          'total_spent': newTotal,
          'updated_at': FieldValue.serverTimestamp(),
        });
      });

      print('✅ Updated total spent for client $clientId: +Rs $amount');
    } catch (e) {
      print('❌ Error updating total spent: $e');
      rethrow;
    }
  }

  // ===================
  // UPDATE MECHANIC TOTAL EARNINGS
  // ===================
  /// Updates the total_earnings field for a mechanic after receiving payment
  /// This is called after payment is confirmed
  Future<void> updateMechanicTotalEarnings(
      String mechanicId, double amount) async {
    try {
      final userRef = _firestore.collection('users').doc(mechanicId);

      // Use transaction to ensure atomicity
      await _firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(userRef);

        if (!snapshot.exists) {
          throw Exception('Mechanic not found');
        }

        final currentTotal = double.tryParse(
                snapshot.data()?['total_earnings']?.toString() ?? '0') ??
            0.0;
        final newTotal = currentTotal + amount;

        transaction.update(userRef, {
          'total_earnings': newTotal,
          'updated_at': FieldValue.serverTimestamp(),
        });
      });

      print('✅ Updated total earnings for mechanic $mechanicId: +Rs $amount');
    } catch (e) {
      print('❌ Error updating total earnings: $e');
      rethrow;
    }
  }

  // ===================
  // RECORD PAYMENT
  // ===================
  /// Records a payment transaction in Firestore
  /// This creates a payment history record
  Future<String> recordPayment({
    required String clientId,
    required String serviceRequestId,
    required double amount,
    required String
        paymentMethod, // 'easypaisa', 'bank', 'cash', 'jazzcash', etc.
    String? transactionId, // Transaction ID from payment gateway
    String? mechanicId,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final paymentData = {
        'client_id': clientId,
        'service_request_id': serviceRequestId,
        'amount': amount,
        'payment_method': paymentMethod,
        'transaction_id': transactionId,
        'mechanic_id': mechanicId,
        'status': 'completed', // 'pending', 'completed', 'failed', 'refunded'
        'created_at': FieldValue.serverTimestamp(),
        'metadata': metadata ?? {},
      };

      final docRef = await _firestore.collection('payments').add(paymentData);

      // Update client's total spent
      await updateClientTotalSpent(clientId, amount);

      // Update mechanic's total earnings if mechanicId is provided
      if (mechanicId != null) {
        await updateMechanicTotalEarnings(mechanicId, amount);
      }

      print('✅ Payment recorded: ${docRef.id}');
      return docRef.id;
    } catch (e) {
      print('❌ Error recording payment: $e');
      rethrow;
    }
  }

  // ===================
  // GET PAYMENT HISTORY
  // ===================
  /// Retrieves payment history for a client
  Stream<List<Map<String, dynamic>>> getClientPaymentHistory(String clientId) {
    return _firestore
        .collection('payments')
        .where('client_id', isEqualTo: clientId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  /// Retrieves payment history for a mechanic (earnings)
  Stream<List<Map<String, dynamic>>> getMechanicPaymentHistory(
      String mechanicId) {
    return _firestore
        .collection('payments')
        .where('mechanic_id', isEqualTo: mechanicId)
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    });
  }

  // ===================
  // GET TOTAL SPENT/EARNED (REAL-TIME)
  // ===================
  /// Gets the current total spent for a client from their user profile
  Future<double> getClientTotalSpent(String clientId) async {
    try {
      final doc = await _firestore.collection('users').doc(clientId).get();

      if (!doc.exists) {
        return 0.0;
      }

      return double.tryParse(doc.data()?['total_spent']?.toString() ?? '0') ??
          0.0;
    } catch (e) {
      print('❌ Error getting total spent: $e');
      return 0.0;
    }
  }

  /// Gets the current total earnings for a mechanic from their user profile
  Future<double> getMechanicTotalEarnings(String mechanicId) async {
    try {
      final doc = await _firestore.collection('users').doc(mechanicId).get();

      if (!doc.exists) {
        return 0.0;
      }

      return double.tryParse(
              doc.data()?['total_earnings']?.toString() ?? '0') ??
          0.0;
    } catch (e) {
      print('❌ Error getting total earnings: $e');
      return 0.0;
    }
  }

  // ===================
  // CALCULATE FROM SERVICE REQUESTS (FALLBACK)
  // ===================
  /// Calculates total spent from completed service requests
  /// This is a fallback method if total_spent field is not set
  Future<double> calculateTotalSpentFromRequests(String clientId) async {
    try {
      final snapshot = await _firestore
          .collection('serviceRequests')
          .where('client_id', isEqualTo: clientId)
          .where('status', isEqualTo: 'completed')
          .get();

      double total = 0.0;
      for (var doc in snapshot.docs) {
        final finalCost = doc.data()['final_cost'];
        if (finalCost != null) {
          total += double.tryParse(finalCost.toString()) ?? 0.0;
        }
      }

      return total;
    } catch (e) {
      print('❌ Error calculating total from requests: $e');
      return 0.0;
    }
  }

  /// Calculates total earnings from completed service requests
  /// This is a fallback method if total_earnings field is not set
  Future<double> calculateTotalEarningsFromRequests(String mechanicId) async {
    try {
      final snapshot = await _firestore
          .collection('serviceRequests')
          .where('mechanic_id', isEqualTo: mechanicId)
          .where('status', isEqualTo: 'completed')
          .get();

      double total = 0.0;
      for (var doc in snapshot.docs) {
        final finalCost = doc.data()['final_cost'];
        if (finalCost != null) {
          total += double.tryParse(finalCost.toString()) ?? 0.0;
        }
      }

      return total;
    } catch (e) {
      print('❌ Error calculating total earnings from requests: $e');
      return 0.0;
    }
  }

  // ===================
  // SYNC TOTAL SPENT/EARNED (ONE-TIME MIGRATION)
  // ===================
  /// Syncs the total_spent field with actual payment history
  /// Call this once to migrate existing data
  Future<void> syncClientTotalSpent(String clientId) async {
    try {
      // Calculate from service requests
      final calculatedTotal = await calculateTotalSpentFromRequests(clientId);

      // Update user profile
      await _firestore.collection('users').doc(clientId).update({
        'total_spent': calculatedTotal,
        'updated_at': FieldValue.serverTimestamp(),
      });

      print('✅ Synced total spent for client $clientId: Rs $calculatedTotal');
    } catch (e) {
      print('❌ Error syncing total spent: $e');
      rethrow;
    }
  }

  /// Syncs the total_earnings field with actual payment history
  /// Call this once to migrate existing data for mechanics
  Future<void> syncMechanicTotalEarnings(String mechanicId) async {
    try {
      // Calculate from service requests
      final calculatedTotal =
          await calculateTotalEarningsFromRequests(mechanicId);

      // Update user profile
      await _firestore.collection('users').doc(mechanicId).update({
        'total_earnings': calculatedTotal,
        'updated_at': FieldValue.serverTimestamp(),
      });

      print(
          '✅ Synced total earnings for mechanic $mechanicId: Rs $calculatedTotal');
    } catch (e) {
      print('❌ Error syncing total earnings: $e');
      rethrow;
    }
  }

  // ===================
  // PAYMENT METHOD VALIDATION
  // ===================
  /// Validates if payment method is supported
  bool isPaymentMethodSupported(String method) {
    const supportedMethods = [
      'cash',
      'easypaisa',
      'jazzcash',
      'bank_transfer',
      'credit_card',
      'debit_card',
    ];
    return supportedMethods.contains(method.toLowerCase());
  }

  // ===================
  // FUTURE: PAYMENT GATEWAY INTEGRATION
  // ===================
  /// Placeholder for EasyPaisa payment initiation
  /// Will be implemented when EasyPaisa SDK is integrated
  Future<Map<String, dynamic>> initiateEasyPaisaPayment({
    required double amount,
    required String orderId,
    required String clientPhone,
  }) async {
    // TODO: Integrate with EasyPaisa API
    // For now, return mock response
    return {
      'success': false,
      'message': 'EasyPaisa integration pending',
      'transaction_id': null,
    };
  }

  /// Placeholder for bank transfer initiation
  /// Will be implemented when bank API is integrated
  Future<Map<String, dynamic>> initiateBankTransfer({
    required double amount,
    required String orderId,
    required String accountNumber,
  }) async {
    // TODO: Integrate with bank API
    // For now, return mock response
    return {
      'success': false,
      'message': 'Bank transfer integration pending',
      'transaction_id': null,
    };
  }
}
