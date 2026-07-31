import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:location/location.dart' as loc; // ✅ alias to avoid conflict
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geocoding/geocoding.dart'; // only used for placemarkFromCoordinates

class LocationService {
  final loc.Location _location = loc.Location();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // -----------------------------
  // Initialize Location Services
  // -----------------------------
  Future<loc.LocationData?> initializeLocation() async {
    try {
      bool serviceEnabled = await _location.serviceEnabled();
      if (!serviceEnabled) {
        serviceEnabled = await _location.requestService();
        if (!serviceEnabled) {
          throw Exception('Location services are disabled');
        }
      }

      loc.PermissionStatus permissionGranted = await _location.hasPermission();
      if (permissionGranted == loc.PermissionStatus.denied) {
        permissionGranted = await _location.requestPermission();
        if (permissionGranted != loc.PermissionStatus.granted &&
            permissionGranted != loc.PermissionStatus.grantedLimited) {
          throw Exception('Location permissions denied');
        }
      }

      return await _location.getLocation();
    } catch (e) {
      debugPrint('Error initializing location: $e');
      rethrow;
    }
  }

  // -----------------------------
  // Get Current Location
  // -----------------------------
  Future<loc.LocationData> getCurrentLocation() async {
    try {
      return await _location.getLocation();
    } catch (e) {
      debugPrint('Error getting current location: $e');
      rethrow;
    }
  }

  // -----------------------------
  // Stream Location Updates
  // -----------------------------
  Stream<loc.LocationData> getLocationUpdates({
    loc.LocationAccuracy accuracy = loc.LocationAccuracy.high,
    int intervalMs = 10000,
    double distanceFilterMeters = 10,
  }) {
    _location.changeSettings(
      accuracy: accuracy,
      interval: intervalMs,
      distanceFilter: distanceFilterMeters,
    );
    return _location.onLocationChanged;
  }

  // -----------------------------
  // Update user location in Firestore
  // -----------------------------
  Future<void> updateUserLocation({
    required double latitude,
    required double longitude,
    String collection = 'users',
  }) async {
    try {
      final user = _auth.currentUser;
      if (user == null) throw Exception('Not authenticated');

      await _db.collection(collection).doc(user.uid).set({
        'location': {
          'lat': latitude,
          'lng': longitude,
          'updated_at': FieldValue.serverTimestamp(),
        }
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error updating user location: $e');
      rethrow;
    }
  }

  // -----------------------------
  // Reverse geocoding (local via geocoding)
  // -----------------------------
  Future<String> getAddressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isEmpty) return 'Unknown location';
      final p = placemarks.first;
      final parts = [
        p.name,
        p.street,
        p.locality,
        p.subLocality,
        p.administrativeArea,
        p.postalCode,
        p.country,
      ].where((e) => e != null && e.trim().isNotEmpty).map((e) => e!.trim()).toList();
      return parts.join(', ');
    } catch (e) {
      debugPrint('Reverse geocoding error: $e');
      return 'Unknown location';
    }
  }

  // -----------------------------
  // Distance Calculation (Haversine)
  // -----------------------------
  double calculateDistance(LatLng a, LatLng b) {
    const R = 6371000; // meters
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLng = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);

    final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) * math.cos(lat2) * math.sin(dLng / 2) * math.sin(dLng / 2);

    final clampedH = math.min(1.0, math.max(0.0, h));
    final c = 2 * math.atan2(math.sqrt(clampedH), math.sqrt(1 - clampedH));
    final dist = R * c;
    return dist.isNaN ? 0.0 : dist;
  }

  double _degToRad(double deg) => deg * (math.pi / 180);

  // -----------------------------
  // ETA Calculator
  // -----------------------------
  String calculateEstimatedArrivalTime({
    required double distanceInMeters,
    double averageSpeedKmh = 30,
  }) {
    final distanceKm = distanceInMeters / 1000;
    final hours = distanceKm / averageSpeedKmh;
    final minutes = (hours * 60).round();

    if (minutes < 1) return 'Less than a minute';
    if (minutes < 60) return '$minutes minutes';

    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (m == 0) return '$h ${h == 1 ? "hour" : "hours"}';
    return '$h ${h == 1 ? "hour" : "hours"} $m minutes';
  }

  // -----------------------------
  // Fetch Nearby Mechanics (stub)
  // -----------------------------
  Future<void> fetchNearbyMechanics() async {
    // TODO: implement Firestore geo-query or API call
    debugPrint("Fetching nearby mechanics...");
  }
}
