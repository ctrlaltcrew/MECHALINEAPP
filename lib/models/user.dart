
class User {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String userType; // 'client' or 'mechanic'
  final String? profileImage;
  final double? rating;
  final int? totalReviews;
  final String? specialization; // For mechanics
  final String? vehicleType; // For clients
  final String? vehicleModel; // For clients
  final String? vehicleYear; // For clients
  final bool isOnline;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Additional mechanic fields
  final String? shopName;
  final String? bio;
  final List<String>? skills;
  final int? experience;
  final String? address;
  final Map<String, dynamic>? location; // {lat: double, lng: double}
  final bool? offersCargo; // Whether mechanic offers cargo/transport service
  final double?
      totalSpent; // Total amount spent by client (for payment tracking)
  final double?
      totalEarnings; // Total amount earned by mechanic (for payment tracking)
  final String approvalStatus; // 'approved' or 'pending'

  User({
    required this.id,
    this.name = '',
    this.email = '',
    this.phone = '',
    required this.userType,
    this.profileImage,
    this.rating,
    this.totalReviews,
    this.specialization,
    this.vehicleType,
    this.vehicleModel,
    this.vehicleYear,
    this.isOnline = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.shopName,
    this.bio,
    this.skills,
    this.experience,
    this.address,
    this.location,
    this.offersCargo,
    this.totalSpent,
    this.totalEarnings,
    this.approvalStatus = 'pending',
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  // -----------------------------
  // FROM FIRESTORE DOCUMENT
  // -----------------------------
  factory User.fromMap(Map<String, dynamic> data, String docId) {
    DateTime parseDate(dynamic v) {
      if (v == null) return DateTime.now();
      if (v is DateTime) return v;
      return DateTime.tryParse(v.toString()) ?? DateTime.now();
    }

    final expRaw = data['experience_years'] ?? data['experience'];

    return User(
      id: docId,
      name: data['name'] ?? '',
      email: data['email'] ?? '',
      phone: data['phone'] ?? '',
      userType: (data['user_type'] ?? data['userType'] ?? data['role'] ?? 'client').toString().toLowerCase(),
      profileImage: data['profile_image'],
      rating: data['rating'] != null
          ? double.tryParse(data['rating'].toString())
          : null,
      totalReviews: data['total_reviews'] != null
          ? int.tryParse(data['total_reviews'].toString())
          : null,
      specialization: data['specialization'],
      vehicleType: data['vehicle_type'],
      vehicleModel: data['vehicle_model'],
      vehicleYear: data['vehicle_year'],
      isOnline: data['is_online'] ?? data['isOnline'] ?? false,
      createdAt: parseDate(data['created_at'] ?? data['createdAt']),
      updatedAt: parseDate(data['updated_at'] ?? data['updatedAt']),
      shopName: data['shop_name'],
      bio: data['bio'] ?? data['about'],
      skills: data['skills'] != null ? List<String>.from(data['skills']) : null,
      experience: expRaw != null ? int.tryParse(expRaw.toString()) : null,
      address: data['address'],
      location: data['location'] is Map
          ? () {
              final m = Map<String, dynamic>.from(data['location']);
              final lat = double.tryParse((m['lat'] ?? m['latitude'])?.toString() ?? '') ?? 0.0;
              final lng = double.tryParse((m['lng'] ?? m['longitude'])?.toString() ?? '') ?? 0.0;
              return <String, dynamic>{
                'lat': lat,
                'lng': lng,
                'latitude': lat,
                'longitude': lng,
              };
            }()
          : null,
      offersCargo: data['offers_cargo'],
      totalSpent: data['total_spent'] != null
          ? double.tryParse(data['total_spent'].toString())
          : null,
      totalEarnings: data['total_earnings'] != null
          ? double.tryParse(data['total_earnings'].toString())
          : null,
      approvalStatus: data['approval_status'] ?? data['approvalStatus'] ?? 'pending',
    );
  }

  // -----------------------------
  // FROM JSON (alias for nested maps)
  // Handle both Map and List (defensive against API/platform channel mismatches)
  // -----------------------------
  factory User.fromJson(dynamic json) {
    // If json is a List (type mismatch), extract first element or default
    if (json is List) {
      if (json.isEmpty) {
        throw Exception('Cannot parse User from empty List');
      }
      // Try to get the first map element from the list
      if (json.first is Map<String, dynamic>) {
        json = json.first;
      } else {
        throw Exception(
            'Cannot parse User: List contains non-Map elements. Expected List<Map<String, dynamic>> or Map<String, dynamic>, got List<${json.first.runtimeType}>');
      }
    }

    // Now json should be a Map
    if (json is! Map<String, dynamic>) {
      throw Exception(
          'Cannot parse User: Expected Map or List<Map>, got ${json.runtimeType}. Data: $json');
    }

    final id = json['id']?.toString() ?? '';
    return User.fromMap(json, id);
  }

  // -----------------------------
  // TO MAP (for Firestore)
  // -----------------------------
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'phone': phone,
      'user_type': userType,
      'profile_image': profileImage,
      'rating': rating,
      'total_reviews': totalReviews,
      'specialization': specialization,
      'vehicle_type': vehicleType,
      'vehicle_model': vehicleModel,
      'vehicle_year': vehicleYear,
      'is_online': isOnline,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'shop_name': shopName,
      'skills': skills,
      'experience': experience,
      'address': address,
      'location': location,
      'offers_cargo': offersCargo,
      'total_spent': totalSpent,
      'total_earnings': totalEarnings,
      'approval_status': approvalStatus,
    };
  }

  // -----------------------------
  // COPYWITH
  // -----------------------------
  User copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? userType,
    String? profileImage,
    double? rating,
    int? totalReviews,
    String? specialization,
    String? vehicleType,
    String? vehicleModel,
    String? vehicleYear,
    bool? isOnline,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? shopName,
    List<String>? skills,
    int? experience,
    String? address,
    Map<String, dynamic>? location,
    bool? offersCargo,
    double? totalSpent,
    double? totalEarnings,
    String? approvalStatus,
  }) {
    return User(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      userType: userType ?? this.userType,
      profileImage: profileImage ?? this.profileImage,
      rating: rating ?? this.rating,
      totalReviews: totalReviews ?? this.totalReviews,
      specialization: specialization ?? this.specialization,
      vehicleType: vehicleType ?? this.vehicleType,
      vehicleModel: vehicleModel ?? this.vehicleModel,
      vehicleYear: vehicleYear ?? this.vehicleYear,
      isOnline: isOnline ?? this.isOnline,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      shopName: shopName ?? this.shopName,
      skills: skills ?? this.skills,
      experience: experience ?? this.experience,
      address: address ?? this.address,
      location: location ?? this.location,
      offersCargo: offersCargo ?? this.offersCargo,
      totalSpent: totalSpent ?? this.totalSpent,
      totalEarnings: totalEarnings ?? this.totalEarnings,
      approvalStatus: approvalStatus ?? this.approvalStatus,
    );
  }
}
