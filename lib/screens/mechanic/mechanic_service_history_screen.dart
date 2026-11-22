import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/services/review_service.dart';
import 'package:mechaline/services/service_request_service.dart';

import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/providers/auth_provider.dart';

class MechanicServiceHistoryScreen extends StatefulWidget {
  const MechanicServiceHistoryScreen({super.key});

  @override
  State<MechanicServiceHistoryScreen> createState() =>
      _MechanicServiceHistoryScreenState();
}

class _MechanicServiceHistoryScreenState
    extends State<MechanicServiceHistoryScreen> {
  final Map<String, Map<String, dynamic>?> _reviewsCache = {};

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.uid;

    if (uid == null) {
      return const Center(child: Text('Please log in'));
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: ServiceRequestService()
          .watchRequests(mechanicId: uid, statuses: ['completed']),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: AppColors.primary));
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.history,
                    size: 64,
                    color: isDarkMode ? Colors.white30 : Colors.black12),
                const SizedBox(height: 16),
                Text('No service history yet',
                    style: TextStyle(
                        fontSize: 16,
                        color: isDarkMode ? Colors.white70 : Colors.black54)),
                const SizedBox(height: 8),
                Text('Completed services will appear here',
                    style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.white60 : Colors.black45)),
              ],
            ),
          );
        }

        // Sort documents by updated_at in the app
        final docs = snapshot.data!.toList();
        docs.sort((a, b) {
          final aTime = a['updated_at'] as DateTime?;
          final bTime = b['updated_at'] as DateTime?;
          if (aTime == null || bTime == null) return 0;
          return bTime.compareTo(aTime); // descending order
        });

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            final request = ServiceRequest.fromMap(doc, doc['id']);

            return _buildHistoryCard(
              key: ValueKey(request.id),
              request: request,
              isDarkMode: isDarkMode,
            );
          },
        );
      },
    );
  }

  Widget _buildHistoryCard({
    Key? key,
    required ServiceRequest request,
    required bool isDarkMode,
  }) {
    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: isDarkMode ? Colors.grey[850] : Colors.white,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title and Date
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    request.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : Colors.black,
                    ),
                  ),
                ),
                Text(
                  DateFormat('MMM dd, yyyy').format(request.updatedAt),
                  style: TextStyle(
                    fontSize: 12,
                    color: isDarkMode ? Colors.white60 : Colors.black45,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Description
            Text(
              request.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                color: isDarkMode ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 10),

            // Client Info
            Row(
              children: [
                Icon(Icons.person,
                    size: 16,
                    color: isDarkMode ? Colors.white60 : Colors.black45),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Client: ${request.clientName ?? 'Unknown'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDarkMode ? Colors.white60 : Colors.black45,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Cost
            Row(
              children: [
                Icon(Icons.attach_money,
                    size: 16,
                    color: isDarkMode ? Colors.white60 : Colors.black45),
                const SizedBox(width: 6),
                Text(
                  'Earned: ${request.finalCost != null ? 'Rs ${request.finalCost!.toStringAsFixed(0)}' : 'N/A'}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Reviews section - simplified
            _buildReviewSection(request.id, isDarkMode),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewSection(String requestId, bool isDarkMode) {
    // Check if we already have cached data for this request
    if (_reviewsCache.containsKey(requestId)) {
      final reviewData = _reviewsCache[requestId];
      return _buildReviewWidget(reviewData, isDarkMode);
    }

    // Load review data once and cache it
    return FutureBuilder<Map<String, dynamic>?>(
      future: ReviewService().getReviewForRequest(requestId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDarkMode ? Colors.grey[800] : Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDarkMode ? Colors.white54 : Colors.black45,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Loading...',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDarkMode ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          );
        }

        // Cache the result
        final reviewData = snapshot.data;
        _reviewsCache[requestId] = reviewData;

        return _buildReviewWidget(reviewData, isDarkMode);
      },
    );
  }

  Widget _buildReviewWidget(Map<String, dynamic>? reviewData, bool isDarkMode) {
    if (reviewData == null) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isDarkMode ? Colors.grey[800] : Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.star_outline,
                size: 16, color: isDarkMode ? Colors.white54 : Colors.black45),
            const SizedBox(width: 6),
            Text(
              'No review yet',
              style: TextStyle(
                fontSize: 12,
                color: isDarkMode ? Colors.white54 : Colors.black45,
              ),
            ),
          ],
        ),
      );
    }

    final rating = reviewData['rating'] ?? 0.0;
    final comment = reviewData['comment'] ?? '';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.amber[50],
        border: Border.all(color: Colors.amber, width: 1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.star, size: 18, color: Colors.amber[700]),
              const SizedBox(width: 6),
              Text(
                '$rating / 5.0',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.amber[900],
                ),
              ),
              const Spacer(),
              Icon(Icons.verified, size: 16, color: Colors.green[700]),
              const SizedBox(width: 4),
              Text(
                'Reviewed',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.green[700],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (comment.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              comment,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[800],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
