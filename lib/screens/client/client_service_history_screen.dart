import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/screens/client/client_active_request_screen.dart';
import 'package:mechaline/screens/client/client_review_screen.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';

/// The database refuses to cancel once the mechanic has arrived.
bool canCancel(String status) => ['pending', 'accepted', 'on_the_way'].contains(status);

/// Asks, then cancels. True when the request was cancelled.
Future<bool> cancelRequest(BuildContext context, ServiceRequest request) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Cancel Request'),
      content: Text('Cancel "${request.title}"? This can\'t be undone.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep Request')),
        ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Cancel Request')),
      ],
    ),
  );
  if (yes != true) return false;
  try {
    await ServiceRequestService().updateRequestFields(
        request.id, {'status': 'cancelled', 'cancelled_by': 'client'},
        stampField: 'cancelled_at');
    if (context.mounted) showMessage(context, 'Request cancelled');
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// All of the client's requests, open and finished.
class ClientServiceHistoryScreen extends StatefulWidget {
  const ClientServiceHistoryScreen({super.key});

  @override
  State<ClientServiceHistoryScreen> createState() =>
      _ClientServiceHistoryScreenState();
}

class _ClientServiceHistoryScreenState
    extends State<ClientServiceHistoryScreen> {
  List<ServiceRequest>? _requests;
  Object? _error;
  StreamSubscription? _changes;

  @override
  void initState() {
    super.initState();
    _load();
    final uid = currentUid;
    if (uid != null) {
      _changes = ServiceRequestService()
          .watchRequests(clientId: uid)
          .skip(1) // the first event is the list just loaded
          .listen((_) => _load(), onError: (_) {});
    }
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final requests = await ServiceRequestService().getServiceHistory();
      if (mounted) {
        setState(() {
          _requests = requests;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  static Color _color(String status) => switch (status) {
        'pending' => Colors.orange[800]!,
        'completed' => Colors.green[700]!,
        'cancelled' => Colors.red[700]!,
        _ => Colors.blue[700]!,
      };

  @override
  Widget build(BuildContext context) {
    final requests = _requests;
    return Scaffold(
      appBar: AppBar(title: const Text('My Bookings'), centerTitle: true),
      body: requests == null
          ? (_error != null
              ? LoadError(_error, onRetry: () {
                  setState(() => _error = null);
                  _load();
                })
              : const Center(
                  child: CircularProgressIndicator(color: AppColors.primary)))
          : RefreshIndicator(
              onRefresh: _load,
              child: requests.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 160),
                      Icon(Icons.history, size: 70, color: Colors.grey),
                      SizedBox(height: 16),
                      Center(child: Text('No bookings yet')),
                    ])
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: requests.length,
                      itemBuilder: (_, i) => _card(requests[i]),
                    ),
            ),
    );
  }

  Widget _card(ServiceRequest r) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final grey = TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.black54);
    final mechanic = r.mechanic?.shopName?.isNotEmpty == true
        ? r.mechanic!.shopName!
        : r.mechanic?.name ?? r.targetMechanicName ?? 'Not assigned';
    return Card(
      key: ValueKey(r.id),
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: isDark ? AppColors.darkCard : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(ClientActiveRequestScreen(requestId: r.id)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.title,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: isDark ? Colors.white : Colors.black)),
              const SizedBox(height: 6),
              Text('Mechanic: $mechanic', style: grey),
              Text(DateFormat('d MMM yyyy, h:mm a').format(r.createdAt), style: grey),
              if (r.finalCost != null) Text('Paid: ${rs(r.finalCost)}', style: grey),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                        color: _color(r.status), borderRadius: BorderRadius.circular(6)),
                    child: Text(statusLabel(r.status).toUpperCase(),
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                  ),
                  if (canCancel(r.status))
                    TextButton(
                        onPressed: () async {
                          if (await cancelRequest(context, r)) _load();
                        },
                        child: const Text('Cancel')),
                  if (r.status == 'completed' && !r.reviewed)
                    TextButton.icon(
                        onPressed: () => _open(ClientReviewScreen(serviceRequest: r)),
                        icon: const Icon(Icons.star, size: 18),
                        label: const Text('Review')),
                  if (r.status == 'completed' && r.reviewed)
                    Text('Reviewed ✓', style: grey),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
