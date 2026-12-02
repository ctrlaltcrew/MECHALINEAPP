import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:location/location.dart' as loc; // ✅ alias to avoid conflict
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geocoding/geocoding.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/utils/ui_helpers.dart' show LocationOff;

class LocationService {
  final loc.Location _location = loc.Location();

  /// True while the phone gives us no position, so screens can say so.
  static final isOff = ValueNotifier<bool>(false);

  static loc.LocationData? _last;
  static DateTime _lastAt = DateTime(0);
  static bool _asked = false;
  static Future<loc.LocationData>? _running; // callers at the same time share one fix

  /// The phone's position. Asks for permission when needed and gives up after
  /// 10 s, falling back to the last known position.
  ///
  /// With [orSaved] the address saved in the profile is used when there is no
  /// GPS at all; good for browsing, not for "use my current location".
  /// Throws [LocationOff] with a message for the user.
  Future<loc.LocationData> getCurrentLocation({bool orSaved = false}) async {
    if (_last != null && DateTime.now().difference(_lastAt).inSeconds < 60) return _last!;
    try {
      // Browsing asks once per app start; a button press always asks.
      final fix = await (_running ??= _fix(ask: !orSaved || !_asked)
          .whenComplete(() => _running = null));
      _last = fix;
      _lastAt = DateTime.now();
      isOff.value = false;
      return fix;
    } on LocationOff {
      isOff.value = true;
      if (!orSaved) rethrow;
      final saved = await _saved();
      if (saved == null) rethrow;
      return saved;
    }
  }

  Future<loc.LocationData> _fix({required bool ask}) async {
    _asked = true;
    bool granted(loc.PermissionStatus p) =>
        p == loc.PermissionStatus.granted || p == loc.PermissionStatus.grantedLimited;
    try {
      var permission = await _location.hasPermission();
      if (!granted(permission) && ask) permission = await _location.requestPermission();
      if (!granted(permission)) {
        throw const LocationOff('Location permission is off. Turn it on in Settings.');
      }
      if (!await _location.serviceEnabled() &&
          !(ask && await _location.requestService())) {
        throw const LocationOff('Location is turned off on this phone.');
      }
      final fix = await _location.getLocation().timeout(const Duration(seconds: 10));
      if (fix.latitude != null && fix.longitude != null) return fix;
    } on LocationOff {
      rethrow;
    } catch (e) {
      debugPrint('Location fix failed: $e');
    }
    if (_last != null) return _last!;
    throw const LocationOff('Could not find your location. Please try again.');
  }

  Future<loc.LocationData?> _saved() async {
    final id = currentUid;
    if (id == null) return null;
    final p = await db.from('profiles').select('latitude, longitude').eq('id', id).maybeSingle();
    if (p?['latitude'] == null || p?['longitude'] == null) return null;
    return loc.LocationData.fromMap({
      'latitude': (p!['latitude'] as num).toDouble(),
      'longitude': (p['longitude'] as num).toDouble(),
    });
  }

  // -----------------------------
  // Geocoding
  // -----------------------------
  Future<String> getAddressFromCoordinates({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 10));
      if (placemarks.isEmpty) return 'Unknown location';
      final p = placemarks.first;
      return joinAddress([
        p.name,
        p.street,
        p.subLocality,
        p.locality,
        p.administrativeArea,
        p.postalCode,
        p.country,
      ]);
    } catch (e) {
      debugPrint('Reverse geocoding error: $e');
      return 'Unknown location';
    }
  }

  /// Address parts once each, without Google plus codes ('G9C5+5F5').
  static String joinAddress(List<String?> parts) {
    final out = <String>[];
    for (final part in parts) {
      final text = (part ?? '')
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty && !RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,3}').hasMatch(t));
      for (final t in text) {
        if (!out.any((o) => o.toLowerCase() == t.toLowerCase())) out.add(t);
      }
    }
    return out.isEmpty ? 'Unknown location' : out.join(', ');
  }

  /// Where a typed address is, or null when it can't be found.
  Future<LatLng?> findAddress(String address) async {
    try {
      final found = await locationFromAddress(address).timeout(const Duration(seconds: 10));
      return found.isEmpty ? null : LatLng(found.first.latitude, found.first.longitude);
    } catch (e) {
      debugPrint('Geocoding error: $e');
      return null;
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
}
