import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/utils/constants.dart';

/// Highest price the database accepts (fares.amount_max, complete_request).
const maxAmount = 1000000;

/// 'Rs 12,500'. Money is whole rupees everywhere.
String rs(num? amount) => 'Rs ${NumberFormat('#,##0').format((amount ?? 0).round())}';

/// For price fields: digits only, up to [maxAmount].
final moneyInput = <TextInputFormatter>[
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(7),
];

/// The amount typed, or null when it isn't a price between 1 and [maxAmount].
double? parseAmount(String text) {
  final n = int.tryParse(text.trim());
  return n == null || n < 1 || n > maxAmount ? null : n.toDouble();
}

const amountError = 'Enter an amount from 1 to 1,000,000';

/// A latitude ([limit] 90) or longitude (180), or null when it isn't one.
double? parseCoordinate(String text, double limit) {
  final n = double.tryParse(text.trim());
  return n == null || !(n.abs() <= limit) ? null : n;
}

bool isValidPhone(String phone) =>
    RegExp(r'^\+?\d{10,15}$').hasMatch(phone.replaceAll(RegExp(r'[\s()-]'), ''));

const phoneError = 'Enter a valid phone number';

/// 'in_progress' → 'in progress'.
String statusLabel(String? status) => (status ?? '').replaceAll('_', ' ');

/// '4.7', or 'New' when nobody has reviewed yet.
String ratingLabel(num? rating) =>
    rating == null || rating <= 0 ? 'New' : rating.toStringAsFixed(1);

String distanceLabel(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

/// Rough driving time in town at 30 km/h.
String etaLabel(double meters) {
  final minutes = (meters / 1000 / 30 * 60).ceil().clamp(1, 999);
  return '$minutes min';
}

/// 'Today', 'Yesterday' or '3 Dec 2026'.
String dayLabel(DateTime t) {
  final now = DateTime.now();
  if (DateUtils.isSameDay(t, now)) return 'Today';
  if (DateUtils.isSameDay(t, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  return DateFormat('d MMM yyyy').format(t);
}

/// What went wrong, in words for the user. Details go to the log.
String friendlyError(Object? e) {
  debugPrint('Error shown to user: $e');
  final s = e.toString();
  if (e is TimeoutException ||
      s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('ClientException') ||
      s.contains('HandshakeException') ||
      s.contains('timedOut') ||
      s.contains('TimeoutException')) {
    return 'No internet connection. Please try again.';
  }
  const known = {
    'already taken': 'This job was taken by another mechanic.',
    'can not be cancelled any more': 'This request can\'t be cancelled any more.',
    'job is completed': 'This job is already completed.',
    'job is cancelled': 'This job was cancelled.',
    'only approved mechanics': 'Your account is still waiting for approval.',
    'row-level security': 'You don\'t have permission to do that.',
  };
  for (final k in known.entries) {
    if (s.contains(k.key)) return k.value;
  }
  // Our own `throw Exception('…')` messages are written for users.
  if (e is LocationOff) return e.message;
  return 'Something went wrong. Please try again.';
}

/// No usable GPS position. [message] is for the user.
class LocationOff implements Exception {
  final String message;
  const LocationOff(this.message);
  @override
  String toString() => message;
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text, style: const TextStyle(color: Colors.white)),
      backgroundColor: error ? AppColors.error : Colors.green[700],
    ));
}

void showError(BuildContext context, Object? e) =>
    showMessage(context, friendlyError(e), error: true);

/// Opens [uri] in another app. canLaunchUrl is skipped on purpose: it answers
/// no on Android 11+ for anything missing from the manifest's <queries>.
Future<void> openUri(BuildContext context, Uri uri, {String? failed}) async {
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) {
    showMessage(context, failed ?? 'No app on this phone can open this.', error: true);
  }
}

Future<void> callNumber(BuildContext context, String? phone) async {
  final number = (phone ?? '').replaceAll(RegExp(r'[^\d+]'), '');
  if (number.isEmpty) {
    showMessage(context, 'No phone number available', error: true);
    return;
  }
  await openUri(context, Uri(scheme: 'tel', path: number),
      failed: 'Could not open the dialer. The number is $number');
}

/// A profile photo or other stored picture: a web address, or a path in the
/// private bucket (read with the signed-in user's token).
ImageProvider photo(String pathOrUrl) => pathOrUrl.startsWith('http')
    ? NetworkImage(pathOrUrl)
    : NetworkImage('$supabaseUrl/storage/v1/object/authenticated/$storageBucket/$pathOrUrl',
        headers: {
            'apikey': supabasePublishableKey,
            'Authorization': 'Bearer ${db.auth.currentSession?.accessToken ?? ''}',
          });

/// Full-screen, zoomable picture.
void openPhoto(BuildContext context, ImageProvider image) =>
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
            backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(
            child: InteractiveViewer(
                maxScale: 5,
                child: Image(
                    image: image,
                    errorBuilder: (_, __, ___) => const Text('Photo not available',
                        style: TextStyle(color: Colors.white))))),
      ),
    ));

/// Row of small pictures from the private bucket; tap to enlarge.
class PhotoStrip extends StatelessWidget {
  final List<String> paths;
  const PhotoStrip(this.paths, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 72,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: paths.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, i) => Semantics(
            button: true,
            label: 'Photo ${i + 1}',
            child: GestureDetector(
              onTap: () => openPhoto(context, photo(paths[i])),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image(
                  image: photo(paths[i]),
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                      width: 72,
                      height: 72,
                      color: Colors.grey[300],
                      child: const Icon(Icons.broken_image, color: Colors.grey)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Error with a Retry button, for screens whose data didn't load.
class LoadError extends StatelessWidget {
  final Object? error;
  final VoidCallback? onRetry;
  const LoadError(this.error, {this.onRetry, super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(friendlyError(error), textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ]),
        ),
      );
}

/// Round profile photo, or the first letter of the name.
class Avatar extends StatelessWidget {
  final String? image;
  final String? name;
  final double radius;
  const Avatar({this.image, this.name, this.radius = 20, super.key});

  @override
  Widget build(BuildContext context) {
    final hasImage = image != null && image!.isNotEmpty;
    final n = (name ?? '').trim();
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFFBDADC), // pale red, also on dark headers
      foregroundImage: hasImage ? photo(image!) : null,
      onForegroundImageError: hasImage ? (_, __) {} : null, // the letter shows instead
      child: Text(n.isEmpty ? '?' : n[0].toUpperCase(),
          style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.bold,
              fontSize: radius * 0.85)),
    );
  }
}

/// Asks for a phone number until a valid one is saved; can't be skipped.
Future<void> requirePhone(
    BuildContext context, Future<void> Function(String phone) save) {
  final controller = TextEditingController();
  String? error;
  var saving = false;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Phone number required'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('It is shared with the person you share a job with.'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  labelText: 'Phone number',
                  hintText: '03001234567',
                  errorText: error,
                  prefixIcon: const Icon(Icons.phone)),
            ),
          ]),
          actions: [
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final phone = controller.text.trim();
                      if (!isValidPhone(phone)) {
                        setDialog(() => error = phoneError);
                        return;
                      }
                      setDialog(() => saving = true);
                      try {
                        await save(phone);
                        if (context.mounted) Navigator.of(context).pop();
                      } catch (e) {
                        if (!context.mounted) return;
                        setDialog(() {
                          saving = false;
                          error = friendlyError(e);
                        });
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// "Exit App" question on Back from a home screen.
Future<void> confirmExit(BuildContext context) async {
  final exit = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Exit App'),
      content: const Text('Do you want to exit MechaLine?'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(context, true), child: const Text('Exit')),
      ],
    ),
  );
  // Not Navigator.pop: the home screen is the only route, popping it leaves black.
  if (exit == true) await SystemNavigator.pop();
}
