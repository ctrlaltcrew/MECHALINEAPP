import 'package:cloud_firestore/cloud_firestore.dart';

/// Converts Firestore values to plain Dart: Timestamp -> DateTime,
/// GeoPoint -> {lat, lng}. Screens and models only ever see plain data.
dynamic plain(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is GeoPoint) return {'lat': v.latitude, 'lng': v.longitude};
  if (v is Map) return v.map((k, x) => MapEntry(k.toString(), plain(x)));
  if (v is List) return v.map(plain).toList();
  return v;
}

/// Doc fields as plain data (without the id).
Map<String, dynamic> plainData(DocumentSnapshot<Map<String, dynamic>> doc) =>
    Map<String, dynamic>.from(plain(doc.data() ?? <String, dynamic>{}));

/// Doc fields as plain data, plus 'id'.
Map<String, dynamic> docToMap(DocumentSnapshot<Map<String, dynamic>> doc) =>
    {...plainData(doc), 'id': doc.id};

List<Map<String, dynamic>> docsToMaps(QuerySnapshot<Map<String, dynamic>> snap) =>
    snap.docs.map(docToMap).toList();
