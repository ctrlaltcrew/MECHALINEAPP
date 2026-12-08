import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions, SearchOptions;
import 'package:mechaline/services/db.dart';

/// Columns of `profiles` the app may write (the database rejects protected ones).
const _profileColumns = {
  'name', 'phone', 'whatsapp', 'city', 'gender', 'address', 'bio',
  'profile_image', 'shop_name', 'latitude', 'longitude', 'skills',
  'experience_years', 'offers_cargo', 'kyc_completed', 'max_distance_km',
  'is_available', 'last_seen', 'vehicle_type', 'vehicle_make', 'vehicle_model',
  'vehicle_year', 'notifications_enabled', 'price_list',
};
const _privateColumns = {'cnic', 'license_number', 'dob'};

/// Kept by the server, readable only by the owner and admins.
const _privateReadOnly = {'email', 'total_spent', 'total_earnings'};

/// A profile row in the shape screens already use: `location` map, `is_online`.
Map<String, dynamic> appProfile(Map<String, dynamic> r, [Map<String, dynamic>? private]) {
  final p = row(r);
  final lat = (p['latitude'] as num?)?.toDouble();
  final lng = (p['longitude'] as num?)?.toDouble();
  if (lat != null && lng != null) {
    p['location'] = {'lat': lat, 'lng': lng, 'latitude': lat, 'longitude': lng};
  }
  final seen = p['last_seen'];
  p['is_online'] = seen is DateTime && DateTime.now().difference(seen).inMinutes < 10;
  p['uid'] = p['id'];
  if (private != null) {
    for (final k in {..._privateColumns, ..._privateReadOnly}) {
      p[k] = private[k];
    }
  }
  return p;
}

/// Splits app-style updates into `profiles` and `profile_private` columns.
/// `location: {lat, lng}` becomes latitude/longitude; unknown keys are dropped.
({Map<String, dynamic> profile, Map<String, dynamic> private}) splitProfileUpdates(
    Map<String, dynamic> updates) {
  final profile = <String, dynamic>{};
  final private = <String, dynamic>{};
  updates.forEach((k, v) {
    if (k == 'location' && v is Map) {
      profile['latitude'] = ((v['lat'] ?? v['latitude']) as num?)?.toDouble();
      profile['longitude'] = ((v['lng'] ?? v['longitude']) as num?)?.toDouble();
    } else if (k == 'experience' && v != null) {
      profile['experience_years'] = int.tryParse(v.toString());
    } else if (k == 'experience_years' && v != null) {
      profile[k] = v is int ? v : int.tryParse(v.toString());
    } else if (_profileColumns.contains(k)) {
      profile[k] = v;
    } else if (_privateColumns.contains(k)) {
      private[k] = v?.toString();
    }
  });
  return (profile: toDb(profile), private: private);
}

/// Writes app-style updates for [id] into both tables.
Future<void> saveProfileUpdates(String id, Map<String, dynamic> updates) async {
  final parts = splitProfileUpdates(updates);
  // Private first: kyc_completed must not be set without the CNIC.
  if (parts.private.isNotEmpty) {
    await db.from('profile_private').upsert({'id': id, ...parts.private});
  }
  if (parts.profile.isNotEmpty) {
    await db.from('profiles').update(parts.profile).eq('id', id);
  }
}

Future<Map<String, dynamic>?> fetchProfile(String id, {bool withPrivate = false}) async {
  final r = await db.from('profiles').select().eq('id', id).maybeSingle();
  if (r == null) {
    // Own profile gone: the account may be deleted. A refresh asks the server,
    // and ends the session if it is.
    if (id == currentUid) db.auth.refreshSession().ignore();
    return null;
  }
  Map<String, dynamic>? priv;
  if (withPrivate) {
    priv = await db.from('profile_private').select().eq('id', id).maybeSingle();
  }
  return appProfile(r, priv ?? (withPrivate ? {} : null));
}

Stream<Map<String, dynamic>?> watchProfile(String id) => live(() => db
    .from('profiles')
    .stream(primaryKey: ['id'])
    .eq('id', id)
    .map((l) => l.isEmpty ? null : appProfile(l.first)));

/// Uploads the signed-in user's profile photo and returns its path, which is
/// what `profile_image` stores. A new name each time, so no phone shows an old
/// cached picture.
Future<String> uploadProfilePhoto(File file) async {
  final id = requireUid();
  final folder = db.storage.from(storageBucket);
  final path = 'profile_images/$id/${DateTime.now().millisecondsSinceEpoch}.jpg';
  final old = (await db.from('profiles').select('profile_image').eq('id', id).maybeSingle())
      ?['profile_image'] as String?;
  await folder.upload(path, file);
  await db.from('profiles').update({'profile_image': path}).eq('id', id);
  if (old != null && old.startsWith('profile_images/$id/')) {
    try {
      await folder.remove([old]);
    } catch (_) {} // an unused old photo is harmless
  }
  return path;
}

/// Shop photos sit next to the profile photo as profile_images/{id}/gallery_*.jpg,
/// so the existing storage rules and account deletion already cover them.
Future<List<String>> shopPhotos(String mechanicId) async {
  final files = await db.storage.from(storageBucket).list(
      path: 'profile_images/$mechanicId',
      searchOptions: const SearchOptions(search: 'gallery_', limit: 100));
  final names = [for (final f in files) if (f.name.startsWith('gallery_')) f.name]..sort();
  return [for (final n in names.reversed) 'profile_images/$mechanicId/$n']; // newest first
}

Future<void> addShopPhoto(File file) => db.storage.from(storageBucket).upload(
    'profile_images/${requireUid()}/gallery_${DateTime.now().millisecondsSinceEpoch}.jpg', file);

Future<void> removeShopPhoto(String path) => db.storage.from(storageBucket).remove([path]);

/// Uploads the signed-in mechanic's CNIC photos for the admin to check.
Future<void> uploadCnicPhotos(File front, File back) async {
  final id = requireUid();
  final folder = db.storage.from(storageBucket);
  const replace = FileOptions(upsert: true);
  await folder.upload('cnic/$id/front.jpg', front, fileOptions: replace);
  await folder.upload('cnic/$id/back.jpg', back, fileOptions: replace);
}

/// Deletes the signed-in user's files, then their account and data on the server.
Future<void> deleteMyAccount() async {
  final id = requireUid();
  final folder = db.storage.from(storageBucket);
  // shortcut: chat photos and voice notes stay with the other person's chat.
  final requests = await db.from('service_requests').select('images').eq('client_id', id);
  final photos = await folder.list(path: 'profile_images/$id');
  final paths = [
    for (final r in requests) ...List<String>.from(r['images'] ?? const []),
    for (final f in photos) 'profile_images/$id/${f.name}',
    'cnic/$id/front.jpg', 'cnic/$id/back.jpg',
  ];
  try {
    await folder.remove(paths);
  } catch (_) {} // leftover files are unreachable once the account is gone
  await db.rpc('delete_my_account');
}
