import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:intl/intl.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/screens/client/client_review_screen.dart';

class ClientServiceHistoryScreen extends StatefulWidget {
  const ClientServiceHistoryScreen({super.key});

  @override
  State<ClientServiceHistoryScreen> createState() =>
      _ClientServiceHistoryScreenState();
}

class _ClientServiceHistoryScreenState
    extends State<ClientServiceHistoryScreen> {
  bool _isLoading = true;
  List<ServiceRequest> _historyRequests = [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final uid = auth.firebaseUser?.uid;
    if (uid != null) {
      final requests = await ServiceRequestService().getServiceHistory();
      setState(() {
        _historyRequests = requests; // ✅ already ServiceRequest objects
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Service History"),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : _historyRequests.isEmpty
              ? _buildEmptyState(isDark)
              : _buildHistoryList(isDark),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history,
              size: 70, color: isDark ? Colors.white30 : Colors.black26),
          const SizedBox(height: 16),
          Text("No service history yet",
              style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text("Completed services will appear here",
              style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white60 : Colors.black45)),
        ],
      ),
    );
  }

  Widget _buildHistoryList(bool isDark) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _historyRequests.length,
      itemBuilder: (context, index) {
        final request = _historyRequests[index];

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 2,
          color: isDark ? Colors.grey[850] : Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title + Date
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(request.title,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? Colors.white : Colors.black,
                        )),
                    Text(DateFormat('MMM dd, yyyy').format(request.createdAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : Colors.black45,
                        )),
                  ],
                ),
                const SizedBox(height: 6),

                // Description
                Text(request.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white70 : Colors.black54,
                    )),
                const SizedBox(height: 10),

                // Mechanic name
                Row(
                  children: [
                    Icon(Icons.build,
                        size: 16,
                        color: isDark ? Colors.white60 : Colors.black45),
                    const SizedBox(width: 6),
                    Expanded(
                      child:
                          Text("Mechanic: ${request.mechanic?.name ?? 'N/A'}",
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white60 : Colors.black45,
                              )),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Cost
                Row(
                  children: [
                    Icon(Icons.attach_money,
                        size: 16,
                        color: isDark ? Colors.white60 : Colors.black45),
                    const SizedBox(width: 6),
                    Text(
                      "Cost: ${request.finalCost != null ? 'Rs ${request.finalCost!.toStringAsFixed(2)}' : 'N/A'}",
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black45,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Status and Review Button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("Status: ${request.status.toUpperCase()}",
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: request.status == "completed"
                              ? AppColors.success
                              : AppColors.accent,
                        )),

                    // Show review button for completed jobs that haven't been reviewed
                    if (request.status == "completed" && !request.reviewed)
                      ElevatedButton.icon(
                        onPressed: () async {
                          final reviewed = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ClientReviewScreen(
                                serviceRequest: request,
                              ),
                            ),
                          );

                          // Reload history if review was submitted
                          if (reviewed == true && mounted) {
                            _loadHistory();
                          }
                        },
                        icon: const Icon(Icons.star, size: 16),
                        label: const Text('Review',
                            style: TextStyle(fontSize: 12)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      )
                    else if (request.status == "completed" && request.reviewed)
                      Row(
                        children: [
                          Icon(Icons.check_circle,
                              size: 16, color: AppColors.success),
                          const SizedBox(width: 4),
                          Text('Reviewed',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.success,
                                fontWeight: FontWeight.w500,
                              )),
                        ],
                      ),
                  ],
                )
              ],
            ),
          ),
        );
      },
    );
  }
}
