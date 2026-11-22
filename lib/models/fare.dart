
class Fare {
  final String id;
  final String serviceRequestId;
  final String mechanicId;
  final String clientId;
  final double amount;
  final String description;
  final String currency;
  final bool mechanicConfirmed;
  final bool clientConfirmed;
  final DateTime createdAt;
  final DateTime? confirmedAt;

  Fare({
    required this.id,
    required this.serviceRequestId,
    required this.mechanicId,
    required this.clientId,
    required this.amount,
    required this.description,
    this.currency = 'PKR',
    this.mechanicConfirmed = false,
    this.clientConfirmed = false,
    required this.createdAt,
    this.confirmedAt,
  });

  bool get isBothConfirmed => mechanicConfirmed && clientConfirmed;

  factory Fare.fromMap(Map<String, dynamic> map, String docId) {
    return Fare(
      id: docId,
      serviceRequestId: map['service_request_id'] ?? '',
      mechanicId: map['mechanic_id'] ?? '',
      clientId: map['client_id'] ?? '',
      amount: (map['amount'] ?? 0).toDouble(),
      description: map['description'] ?? '',
      currency: map['currency'] ?? 'PKR',
      mechanicConfirmed: map['mechanic_confirmed'] ?? false,
      clientConfirmed: map['client_confirmed'] ?? false,
      createdAt: map['created_at'] is DateTime ? map['created_at'] : DateTime.now(),
      confirmedAt: map['confirmed_at'] is DateTime ? map['confirmed_at'] : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'service_request_id': serviceRequestId,
      'mechanic_id': mechanicId,
      'client_id': clientId,
      'amount': amount,
      'description': description,
      'currency': currency,
      'mechanic_confirmed': mechanicConfirmed,
      'client_confirmed': clientConfirmed,
      'created_at': createdAt,
      'confirmed_at': confirmedAt,
    };
  }
}
