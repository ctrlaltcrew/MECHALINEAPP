import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/services/payment_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:intl/intl.dart';

class ClientPaymentHistoryScreen extends StatefulWidget {
  const ClientPaymentHistoryScreen({super.key});

  @override
  State<ClientPaymentHistoryScreen> createState() =>
      _ClientPaymentHistoryScreenState();
}

class _ClientPaymentHistoryScreenState
    extends State<ClientPaymentHistoryScreen> {
  final PaymentService _paymentService = PaymentService();

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;
    final clientId = authProvider.firebaseUser?.uid;

    if (clientId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Payment History')),
        body: const Center(child: Text('Not logged in')),
      );
    }

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : Colors.white,
      appBar: AppBar(
        title: const Text('Payment History'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Total Spent Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary,
                  AppColors.secondary,
                ],
              ),
            ),
            child: FutureBuilder<double>(
              future: _paymentService.getClientTotalSpent(clientId),
              builder: (context, snapshot) {
                final totalSpent = snapshot.data ?? 0.0;
                return Column(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet,
                      color: Colors.white,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Total Spent',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rs ${totalSpent.toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // Payment History List
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _paymentService.getClientPaymentHistory(clientId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline,
                            size: 48, color: AppColors.error),
                        const SizedBox(height: 16),
                        Text('Error: ${snapshot.error}'),
                      ],
                    ),
                  );
                }

                final payments = snapshot.data ?? [];

                if (payments.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.receipt_long,
                          size: 64,
                          color: isDarkMode ? Colors.grey[600] : Colors.grey,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No payment history yet',
                          style: TextStyle(
                            fontSize: 16,
                            color: isDarkMode ? Colors.grey[400] : Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Payments will appear here after service completion',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDarkMode ? Colors.grey[600] : Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: payments.length,
                  itemBuilder: (context, index) {
                    final payment = payments[index];
                    return _buildPaymentCard(payment, isDarkMode);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentCard(Map<String, dynamic> payment, bool isDarkMode) {
    final amount = double.tryParse(payment['amount']?.toString() ?? '0') ?? 0.0;
    final method = payment['payment_method']?.toString() ?? 'cash';
    final status = payment['status']?.toString() ?? 'completed';
    final transactionId = payment['transaction_id']?.toString();

    // Parse timestamp
    DateTime? createdAt;
    final createdAtValue = payment['created_at'];
    if (createdAtValue != null) {
      if (createdAtValue is DateTime) {
        createdAt = createdAtValue;
      } else {
        try {
          createdAt = createdAtValue.toDate();
        } catch (e) {
          createdAt = DateTime.now();
        }
      }
    }

    final dateStr = createdAt != null
        ? DateFormat('MMM dd, yyyy • hh:mm a').format(createdAt)
        : 'Date unavailable';

    // Status color
    Color statusColor;
    IconData statusIcon;
    switch (status) {
      case 'completed':
        statusColor = AppColors.success;
        statusIcon = Icons.check_circle;
        break;
      case 'pending':
        statusColor = AppColors.accent;
        statusIcon = Icons.pending;
        break;
      case 'failed':
        statusColor = AppColors.error;
        statusIcon = Icons.error;
        break;
      case 'refunded':
        statusColor = AppColors.accentOrange;
        statusIcon = Icons.refresh;
        break;
      default:
        statusColor = Colors.grey;
        statusIcon = Icons.help;
    }

    // Payment method icon
    IconData methodIcon;
    switch (method.toLowerCase()) {
      case 'easypaisa':
        methodIcon = Icons.mobile_friendly;
        break;
      case 'jazzcash':
        methodIcon = Icons.phone_android;
        break;
      case 'bank_transfer':
        methodIcon = Icons.account_balance;
        break;
      case 'credit_card':
      case 'debit_card':
        methodIcon = Icons.credit_card;
        break;
      default:
        methodIcon = Icons.money;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.lightBackground,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(methodIcon, color: AppColors.primary, size: 28),
        ),
        title: Row(
          children: [
            Text(
              'Rs ${amount.toStringAsFixed(0)}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDarkMode ? Colors.white : Colors.black87,
              ),
            ),
            const Spacer(),
            Icon(statusIcon, color: statusColor, size: 20),
            const SizedBox(width: 4),
            Text(
              status.toUpperCase(),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Text(
              _formatPaymentMethod(method),
              style: TextStyle(
                fontSize: 14,
                color: isDarkMode ? Colors.grey[400] : Colors.grey[700],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              dateStr,
              style: TextStyle(
                fontSize: 12,
                color: isDarkMode ? Colors.grey[500] : Colors.grey,
              ),
            ),
            if (transactionId != null) ...[
              const SizedBox(height: 4),
              Text(
                'ID: $transactionId',
                style: TextStyle(
                  fontSize: 10,
                  color: isDarkMode ? Colors.grey[600] : Colors.grey,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ],
        ),
        onTap: () => _showPaymentDetails(payment, isDarkMode),
      ),
    );
  }

  String _formatPaymentMethod(String method) {
    switch (method.toLowerCase()) {
      case 'easypaisa':
        return 'EasyPaisa';
      case 'jazzcash':
        return 'JazzCash';
      case 'bank_transfer':
        return 'Bank Transfer';
      case 'credit_card':
        return 'Credit Card';
      case 'debit_card':
        return 'Debit Card';
      case 'cash':
        return 'Cash';
      default:
        return method;
    }
  }

  void _showPaymentDetails(Map<String, dynamic> payment, bool isDarkMode) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Payment Details',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              _buildDetailRow('Amount', 'Rs ${payment['amount']}'),
              _buildDetailRow('Payment Method',
                  _formatPaymentMethod(payment['payment_method'] ?? 'cash')),
              _buildDetailRow('Status', payment['status'] ?? 'completed'),
              if (payment['transaction_id'] != null)
                _buildDetailRow('Transaction ID', payment['transaction_id']),
              if (payment['service_request_id'] != null)
                _buildDetailRow(
                    'Service Request', payment['service_request_id']),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Close',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[600],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
