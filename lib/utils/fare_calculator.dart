import 'dart:math';

/// Utility class to calculate suggested fares based on service type and distance
class FareCalculator {
  // Base rates per service type (in PKR)
  static const Map<String, double> _serviceBaseRates = {
    'Engine Repair': 1500.0,
    'Brake System': 800.0,
    'Transmission': 2000.0,
    'Electrical': 600.0,
    'Air Conditioning': 1200.0,
    'Suspension': 1000.0,
    'Oil Change': 400.0,
    'Tire Service': 500.0,
    'Diagnostics': 700.0,
    'Body Work': 1800.0,
    'Battery': 600.0,
    'Wheel Alignment': 500.0,
    'General Service': 800.0,
  };

  // Distance rate: PKR per kilometer
  static const double _distanceRatePerKm = 15.0;

  // Minimum fare
  static const double _minimumFare = 300.0;

  // Service call charge
  static const double _serviceCallCharge = 200.0;

  /// Calculate suggested fare based on service type and distance
  ///
  /// Formula: Base Rate + (Distance × Distance Rate) + Service Call Charge
  static double calculateSuggestedFare({
    required String? serviceType,
    required double distanceInKm,
  }) {
    // Get base rate for service type (default to General Service if not found)
    final baseRate =
        _serviceBaseRates[serviceType] ?? _serviceBaseRates['General Service']!;

    // Calculate distance charge
    final distanceCharge = distanceInKm * _distanceRatePerKm;

    // Calculate total
    double total = baseRate + distanceCharge + _serviceCallCharge;

    // Ensure minimum fare
    if (total < _minimumFare) {
      total = _minimumFare;
    }

    // Round to nearest 50
    return (total / 50).round() * 50.0;
  }

  /// Calculate distance between two coordinates in kilometers
  /// Using Haversine formula
  static double calculateDistance({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    const double earthRadiusKm = 6371.0;

    final dLat = _degreesToRadians(lat2 - lat1);
    final dLon = _degreesToRadians(lon2 - lon1);

    final a = sin(dLat / 2) * sin(dLat / 2) +
        cos(_degreesToRadians(lat1)) *
            cos(_degreesToRadians(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);

    final c = 2 * atan2(sqrt(a), sqrt(1 - a));

    return earthRadiusKm * c;
  }

  static double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  /// Get breakdown of fare components
  static Map<String, double> getFareBreakdown({
    required String? serviceType,
    required double distanceInKm,
  }) {
    final baseRate =
        _serviceBaseRates[serviceType] ?? _serviceBaseRates['General Service']!;
    final distanceCharge = distanceInKm * _distanceRatePerKm;
    final total = calculateSuggestedFare(
      serviceType: serviceType,
      distanceInKm: distanceInKm,
    );

    return {
      'baseRate': baseRate,
      'distanceCharge': distanceCharge,
      'serviceCallCharge': _serviceCallCharge,
      'total': total,
    };
  }

  /// Get distance rate per km
  static double get distanceRatePerKm => _distanceRatePerKm;

  /// Get service base rate for a specific service type
  static double? getServiceBaseRate(String? serviceType) {
    if (serviceType == null || serviceType.isEmpty) {
      return _serviceBaseRates['General Service'];
    }

    // Try exact match first
    if (_serviceBaseRates.containsKey(serviceType)) {
      return _serviceBaseRates[serviceType];
    }

    // Try partial match (case insensitive)
    final lowerService = serviceType.toLowerCase();
    for (var entry in _serviceBaseRates.entries) {
      if (entry.key.toLowerCase().contains(lowerService) ||
          lowerService.contains(entry.key.toLowerCase())) {
        return entry.value;
      }
    }

    // Default to General Service
    return _serviceBaseRates['General Service'];
  }

  /// Get all available service types and their base rates
  static Map<String, double> get allServiceRates => Map.from(_serviceBaseRates);
}
