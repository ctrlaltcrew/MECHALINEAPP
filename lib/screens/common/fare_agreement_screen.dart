import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/fare.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/fare_calculator.dart';

class FareAgreementScreen extends StatefulWidget {
  final ServiceRequest serviceRequest;
  final bool isMechanic;

  const FareAgreementScreen({
    super.key,
    required this.serviceRequest,
    required this.isMechanic,
  });

  @override
  State<FareAgreementScreen> createState() => _FareAgreementScreenState();
}

class _FareAgreementScreenState extends State<FareAgreementScreen> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  bool _isSubmitting = false;
  Fare? _currentFare;
  double? _suggestedFare;
  double? _distanceInKm;
  Map<String, double>? _fareBreakdown;

  bool get _isAmountEditable =>
      _currentFare == null ||
      (widget.isMechanic && !_currentFare!.mechanicConfirmed) ||
      (!widget.isMechanic && !_currentFare!.clientConfirmed);

  @override
  void initState() {
    super.initState();
    _loadFare();
    _calculateSuggestedFare();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadFare() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('fares')
          .where('service_request_id', isEqualTo: widget.serviceRequest.id)
          .limit(1)
          .get();

      if (snap.docs.isNotEmpty) {
        final fare = Fare.fromMap(snap.docs.first.data(), snap.docs.first.id);
        setState(() {
          _currentFare = fare;
          _amountController.text = fare.amount.toString();
          _descriptionController.text = fare.description;
        });
      }
    } catch (e) {
      debugPrint('Error loading fare: $e');
    }
  }

  Future<void> _calculateSuggestedFare() async {
    try {
      final mechanicId = widget.serviceRequest.mechanicId;
      if (mechanicId == null) return;

      final mechanicDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(mechanicId)
          .get();

      if (!mechanicDoc.exists) return;

      final mechanicData = mechanicDoc.data();
      final mechanicLat = mechanicData?['location']?['latitude'] as double?;
      final mechanicLon = mechanicData?['location']?['longitude'] as double?;

      if (mechanicLat != null && mechanicLon != null) {
        _distanceInKm = FareCalculator.calculateDistance(
          lat1: mechanicLat,
          lon1: mechanicLon,
          lat2: widget.serviceRequest.latitude,
          lon2: widget.serviceRequest.longitude,
        );

        final breakdown = FareCalculator.getFareBreakdown(
          serviceType: widget.serviceRequest.title,
          distanceInKm: _distanceInKm!,
        );

        if (mounted) {
          setState(() {
            _suggestedFare = breakdown['total'];
            _fareBreakdown = breakdown;
          });
        }
      }
    } catch (e) {
      debugPrint('Error calculating suggested fare: $e');
    }
  }

  void _increaseFare(int amount) {
    if (!_isAmountEditable) return;
    final current = int.tryParse(_amountController.text) ?? 0;
    setState(() {
      _amountController.text = (current + amount).toString();
    });
  }

  Future<void> _submitFare() async {
    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid fare amount')),
      );
      return;
    }

    final description = _descriptionController.text.trim();
    if (description.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please describe the work')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final uid = authProvider.firebaseUser?.uid;
      if (uid == null) throw Exception('User not authenticated');

      // Determine IDs based on role
      final mechanicId = widget.isMechanic
          ? uid
          : (widget.serviceRequest.mechanicId ?? _currentFare?.mechanicId);
      final clientId = widget.isMechanic
          ? (widget.serviceRequest.clientId ?? _currentFare?.clientId)
          : uid;

      if (mechanicId == null || clientId == null) {
        throw Exception('Missing mechanic or client ID');
      }

      final fareData = {
        'service_request_id': widget.serviceRequest.id,
        'amount': amount,
        'description': description,
        'mechanic_id': mechanicId,
        'client_id': clientId,
        'mechanic_confirmed': widget.isMechanic,
        'client_confirmed': !widget.isMechanic,
        'timestamp': FieldValue.serverTimestamp(),
      };

      if (_currentFare == null) {
        // Create new fare
        await FirebaseFirestore.instance.collection('fares').add(fareData);
      } else {
        // Update existing fare - only update confirmation fields and amount/description
        await FirebaseFirestore.instance
            .collection('fares')
            .doc(_currentFare!.id)
            .update({
          'amount': amount,
          'description': description,
          'mechanic_confirmed':
              widget.isMechanic || _currentFare!.mechanicConfirmed,
          'client_confirmed':
              !widget.isMechanic || _currentFare!.clientConfirmed,
          'timestamp': FieldValue.serverTimestamp(),
        });
      }

      await _loadFare();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _currentFare!.isBothConfirmed
                  ? '✅ Fare confirmed! Both parties agreed.'
                  : '✅ Your confirmation recorded!',
            ),
            backgroundColor: AppColors.primary,
            duration: const Duration(seconds: 3),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text(
          widget.isMechanic ? 'Propose Fare' : 'Confirm Fare',
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(color: Colors.white),
      ),
      body: Column(
        children: [
          // Hero header with floating white card
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Container(
                height: 220,
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.primary, Color(0xFFB0000C)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(40),
                    bottomRight: Radius.circular(40),
                  ),
                ),
              ),
              // Floating white card
              Positioned(
                bottom: -50,
                child: Container(
                  width: MediaQuery.of(context).size.width * 0.88,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(25),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.12),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.settings_suggest,
                          color: AppColors.primary,
                          size: 32,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.serviceRequest.title,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.serviceRequest.description,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey[600],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 80),

          // Scrollable main content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Fare status
                  if (_currentFare != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _currentFare!.isBothConfirmed
                            ? Colors.green[50]
                            : Colors.orange[50],
                        border: Border.all(
                          color: _currentFare!.isBothConfirmed
                              ? Colors.green
                              : Colors.orange,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _currentFare!.isBothConfirmed
                                ? '✅ Fare Agreed'
                                : '⏳ Waiting for Confirmation',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _currentFare!.isBothConfirmed
                                  ? Colors.green
                                  : Colors.orange,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Mechanic: ${_currentFare!.mechanicConfirmed ? '✓' : '✗'} | Client: ${_currentFare!.clientConfirmed ? '✓' : '✗'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Suggested Fare
                  if (widget.isMechanic &&
                      _suggestedFare != null &&
                      _currentFare == null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withOpacity(0.08),
                        border: Border.all(color: AppColors.accent, width: 1.5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: const [
                              Icon(Icons.lightbulb_outline,
                                  color: AppColors.accent),
                              SizedBox(width: 8),
                              Text(
                                'Suggested Fare',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.accent,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Rs ${_suggestedFare!.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: Colors.blue,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () {
                                _amountController.text =
                                    _suggestedFare!.toStringAsFixed(0);
                              },
                              icon: const Icon(Icons.check),
                              label: const Text('Use Suggested Fare'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Your Fare Offer
                  const Text(
                    'Your Fare Offer',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.center,
                    enabled: _isAmountEditable,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                    decoration: InputDecoration(
                      prefixText: 'Rs ',
                      prefixStyle: const TextStyle(
                        color: Colors.grey,
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(20),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: const BorderSide(
                            color: AppColors.primary, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide:
                            BorderSide(color: Colors.grey[200]!, width: 1),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide:
                            BorderSide(color: Colors.grey[200]!, width: 1),
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Quick fare chips
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: const [50, 100, 200, 500, 1000]
                        .map((v) => _buildFareChip(v))
                        .toList(),
                  ),

                  const SizedBox(height: 32),

                  const Text(
                    'Work Description',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descriptionController,
                    maxLines: 4,
                    maxLength: 200,
                    enabled: _isAmountEditable,
                    decoration: InputDecoration(
                      hintText: 'Describe the work to be done...',
                      hintStyle: TextStyle(color: Colors.grey[400]),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.all(20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(
                            color: AppColors.primary, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide:
                            BorderSide(color: Colors.grey[200]!, width: 1),
                      ),
                      counterText: '',
                    ),
                  ),

                  const SizedBox(height: 40),

                  // Submit button
                  SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: ElevatedButton(
                      onPressed: (_currentFare?.isBothConfirmed ?? false) ||
                              _isSubmitting
                          ? null
                          : _submitFare,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        elevation: 6,
                        shadowColor: AppColors.primary.withOpacity(0.4),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              _currentFare == null
                                  ? 'PROPOSE FARE'
                                  : _currentFare!.isBothConfirmed
                                      ? 'FARE CONFIRMED'
                                      : 'CONFIRM FARE',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFareChip(int value) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withOpacity(0.3)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _increaseFare(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Text(
              '+$value',
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBreakdownRow(String label, double amount,
      {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isBold ? Colors.black : Colors.grey[700],
            ),
          ),
          Text(
            'Rs ${amount.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isBold ? Colors.blue : Colors.grey[700],
            ),
          ),
        ],
      ),
    );
  }
}
