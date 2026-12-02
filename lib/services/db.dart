import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase project. The publishable key is meant to ship inside the app;
/// row level security in supabase/migrations decides what each user can do.
const supabaseUrl = 'https://pncgrvpjvomnghvthwep.supabase.co';
const supabasePublishableKey = 'sb_publishable_FR63y64CMKXOjvXB80EhKw_usO_8Flu';
const storageBucket = 'mechaline';

SupabaseClient get db => Supabase.instance.client;
String? get currentUid => db.auth.currentUser?.id;

/// Signed out by the server (account deleted, session expired), not by the user.
bool sessionEnded(AuthState s) =>
    s.event == AuthChangeEvent.signedOut &&
    s.signOutReason != SignOutReason.userInitiated;

String requireUid() {
  final id = currentUid;
  if (id == null) throw Exception('Not authenticated');
  return id;
}

bool _isTimeKey(String k) =>
    k.endsWith('_at') || k == 'last_seen' || k == 'scheduled_time';

/// A database row as screens expect it: timestamps as DateTime, no PostGIS blobs.
Map<String, dynamic> row(Map<String, dynamic> r) {
  final out = <String, dynamic>{};
  r.forEach((k, v) {
    if (k == 'location' || k == 'shop_location') return;
    if (v is String && _isTimeKey(k)) {
      out[k] = DateTime.tryParse(v)?.toLocal() ?? v;
    } else if (v is Map<String, dynamic>) {
      out[k] = row(v);
    } else {
      out[k] = v;
    }
  });
  return out;
}

/// Rows once each: a live query can deliver a new row twice, from its first
/// load and from the live update.
List<Map<String, dynamic>> rows(List<dynamic> list) => {
      for (final (i, e) in list.indexed)
        (e as Map)['id'] ?? i: row(Map<String, dynamic>.from(e))
    }.values.toList();

/// Values ready to send: DateTime → ISO string.
Map<String, dynamic> toDb(Map<String, dynamic> m) => m.map((k, v) =>
    MapEntry(k, v is DateTime ? v.toUtc().toIso8601String() : v));

String nowIso() => DateTime.now().toUtc().toIso8601String();

/// A live query that survives bad connections. supabase_flutter reconnects live
/// updates by itself, so those errors are dropped; if the first load fails the
/// listener sees the error once and the query is opened again every 5 s.
/// Unlike an asyncMap stream, the result can be listened to more than once, so
/// it is safe to keep in a State.
Stream<T> live<T>(Stream<T> Function() open) => Stream<T>.multi((c) {
      StreamSubscription<T>? sub;
      Timer? retry;
      var hasData = false, failed = false, cancelled = false;
      late void Function() start;
      start = () {
        failed = false;
        sub = open().listen((v) {
          hasData = true;
          c.add(v);
        }, onError: (Object e, StackTrace s) {
          if (e is RealtimeSubscribeException) return;
          failed = true;
          if (!hasData) c.addError(e, s);
        }, onDone: () {
          if (cancelled) return;
          if (failed) {
            retry = Timer(const Duration(seconds: 5), start);
          } else {
            c.close();
          }
        });
      };
      start();
      c.onCancel = () {
        cancelled = true;
        retry?.cancel();
        return sub?.cancel();
      };
    });

// ---------------------------------------------------------------- storage

final _signed = <String, ({String url, DateTime until})>{};

/// Signed URL for a bucket path (cached ~50 min). External URLs pass through.
Future<String?> signedUrl(String? path) async {
  if (path == null || path.isEmpty) return null;
  if (path.startsWith('http')) return path;
  final hit = _signed[path];
  if (hit != null && hit.until.isAfter(DateTime.now())) return hit.url;
  try {
    final url = await db.storage.from(storageBucket).createSignedUrl(path, 3600);
    _signed[path] = (url: url, until: DateTime.now().add(const Duration(minutes: 50)));
    return url;
  } catch (_) {
    return null;
  }
}
