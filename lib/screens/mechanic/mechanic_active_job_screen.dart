import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../providers/auth_provider.dart';
import '../../providers/theme_provider.dart';
import '../../services/service_request_service.dart';
import '../../services/chat_service.dart';
import '../../models/service_request.dart';
import '../../models/fare.dart';
import '../../screens/client/client_chat_screen.dart';
import '../../screens/common/fare_agreement_screen.dart';
import '../../utils/constants.dart';
import '../../utils/fare_calculator.dart';

class MechanicActiveJobScreen extends StatefulWidget {
  const MechanicActiveJobScreen({Key? key}) : super(key: key);

  @override
  State<MechanicActiveJobScreen> createState() =>
      _MechanicActiveJobScreenState();
}

class _MechanicActiveJobScreenState extends State<MechanicActiveJobScreen> {
  final ServiceRequestService _serviceRequestService = ServiceRequestService();
  ServiceRequest? _currentRequest;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadActiveJob();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reload whenever screen becomes visible again
    _loadActiveJob();
  }

  Future<void> _loadActiveJob() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      // Add a small delay to ensure Firestore is updated
      await Future.delayed(const Duration(milliseconds: 500));

      final activeJobs = await _serviceRequestService.getMechanicActiveJobs();
      if (mounted) {
        setState(() {
          _currentRequest = activeJobs.isNotEmpty ? activeJobs.first : null;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading active job: $e');
      if (mounted) {
        setState(() {
          _currentRequest = null;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _refreshActiveJob() async {
    await _loadActiveJob();
  }


  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final authProvider = Provider.of<AuthProvider>(context);
    final isDark = themeProvider.isDarkMode;

    return Container(
      color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      child: RefreshIndicator(
        onRefresh: _refreshActiveJob,
        color: AppColors.primary,
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _currentRequest == null
                ? _buildNoActiveJob(themeProvider)
                : _buildActiveJobDetails(
                    _currentRequest!, themeProvider, authProvider),
      ),
    );
  }

  Widget _buildNoActiveJob(ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.work_off,
              size: 80, color: isDark ? Colors.grey[600] : Colors.grey[400]),
          const SizedBox(height: 16),
          Text('No Active Job',
              style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87)),
          const SizedBox(height: 8),
          Text('You don\'t have any active jobs at the moment.',
              style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.grey[400] : Colors.grey[600]),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildActiveJobDetails(ServiceRequest job, ThemeProvider themeProvider,
      AuthProvider authProvider) {
    // Use finalCost if available, otherwise calculate base price from service type
    final price =
        job.finalCost ?? FareCalculator.getServiceBaseRate(job.title) ?? 0.0;
    final clientName = job.client?.name ?? job.clientName ?? 'Client';
    final clientPhone = job.clientPhone ?? job.client?.phone ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _buildJobCard(job, themeProvider, price),
        const SizedBox(height: 16),
        _buildClientInfo(clientName, clientPhone, themeProvider),
        const SizedBox(height: 16),
        _buildLocationInfo(job, themeProvider),
        const SizedBox(height: 16),
        _buildFareSection(job, themeProvider),
        const SizedBox(height: 16),
        _buildJobActions(job, themeProvider, authProvider),
      ]),
    );
  }

  Widget _buildJobCard(
      ServiceRequest job, ThemeProvider themeProvider, double price) {
    final isDark = themeProvider.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2D2D2D) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.build, color: AppColors.primary, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(job.title,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
                color: _getStatusColor(job.status),
                borderRadius: BorderRadius.circular(12)),
            child: Text(job.status.toUpperCase(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ),
        ]),
        const SizedBox(height: 12),
        Text(job.description,
            style: TextStyle(
                fontSize: 16,
                color: isDark ? Colors.grey[300] : Colors.grey[700])),
        const SizedBox(height: 12),
        Row(children: [
          const SizedBox(width: 4),
          Text('Rs ${price.toStringAsFixed(0)}',
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black)),
        ]),
      ]),
    );
  }

  Widget _buildClientInfo(
      String clientName, String clientPhone, ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2D2D2D) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ]),
      child: Row(children: [
        CircleAvatar(
            radius: 25,
            backgroundColor: AppColors.primary.withOpacity(0.1),
            child: Text(clientName[0].toUpperCase(),
                style: const TextStyle(
                    color: AppColors.primary,
                    fontSize: 20,
                    fontWeight: FontWeight.bold))),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(clientName,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.phone,
                  size: 16,
                  color: isDark ? Colors.grey[400] : Colors.grey[600]),
              const SizedBox(width: 4),
              Text(clientPhone,
                  style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.grey[400] : Colors.grey[600])),
            ]),
          ]),
        ),
        IconButton(
            onPressed: () => _makePhoneCall(clientPhone),
            icon: const Icon(Icons.call, color: Color(0xFF2196F3))),
      ]),
    );
  }

  Widget _buildLocationInfo(ServiceRequest job, ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2D2D2D) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2)),
          ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Location',
            style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87)),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.location_on, color: Colors.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
              child: Text(job.address,
                  style: TextStyle(
                      fontSize: 16,
                      color: isDark ? Colors.grey[300] : Colors.grey[700]))),
        ]),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          onPressed: () =>
              _showLocationMap(job.latitude, job.longitude, job.address),
          icon: const Icon(Icons.directions),
          label: const Text('View Location'),
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white),
        ),
      ]),
    );
  }

  Widget _buildFareSection(ServiceRequest job, ThemeProvider themeProvider) {
    final isDark = themeProvider.isDarkMode;
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('fares')
          .where('service_request_id', isEqualTo: job.id)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.1),
              border: Border.all(color: AppColors.accent),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '💰 Propose Fare',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Propose a fare before starting work',
                  style: TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FareAgreementScreen(
                            serviceRequest: job,
                            isMechanic: true,
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Propose Fare'),
                  ),
                ),
              ],
            ),
          );
        }

        final fareDoc = snapshot.data!.docs.first;
        final fare =
            Fare.fromMap(fareDoc.data() as Map<String, dynamic>, fareDoc.id);

        // Check if client sent a counter offer (neither confirmed)
        final isCounterOffer = !fare.mechanicConfirmed && !fare.clientConfirmed;
        final statusColor = fare.isBothConfirmed
            ? Colors.green
            : (isCounterOffer ? Colors.blue : Colors.orange);
        final statusBgColor = fare.isBothConfirmed
            ? Colors.green[50]
            : (isCounterOffer ? Colors.blue[50] : Colors.orange[50]);

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: statusBgColor,
            border: Border.all(
              color: statusColor,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    fare.isBothConfirmed
                        ? Icons.check_circle
                        : (isCounterOffer
                            ? Icons.swap_horiz
                            : Icons.hourglass_empty),
                    color: statusColor,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fare.isBothConfirmed
                          ? '✅ Fare Agreed'
                          : (isCounterOffer
                              ? '🔄 Client Counter Offer'
                              : '⏳ Pending Client Approval'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Rs ${fare.amount.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Work: ${fare.description}',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Mechanic',
                          style: TextStyle(fontSize: 12),
                        ),
                        Text(
                          fare.mechanicConfirmed ? '✓ Confirmed' : '✗ Pending',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: fare.mechanicConfirmed
                                ? Colors.green
                                : Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Client',
                          style: TextStyle(fontSize: 12),
                        ),
                        Text(
                          fare.clientConfirmed ? '✓ Confirmed' : '✗ Pending',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: fare.clientConfirmed
                                ? Colors.green
                                : Colors.orange,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (isCounterOffer) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          color: Colors.blue[900], size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Client has sent a counter offer. Review and respond.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue[900],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    if (isCounterOffer) ...[
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            // Accept client's counter offer
                            try {
                              await FirebaseFirestore.instance
                                  .collection('fares')
                                  .doc(fare.id)
                                  .update({
                                'mechanic_confirmed': true,
                                'updated_at': FieldValue.serverTimestamp(),
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('✅ Counter offer accepted'),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            } catch (e) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Error: $e'),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.check, size: 18),
                          label: const Text('Accept'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FareAgreementScreen(
                                  serviceRequest: job,
                                  isMechanic: true,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit, size: 18),
                          label: const Text('Counter'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accentOrange,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FareAgreementScreen(
                                  serviceRequest: job,
                                  isMechanic: true,
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: fare.isBothConfirmed
                                ? Colors.grey
                                : Colors.blue,
                            foregroundColor: Colors.white,
                          ),
                          child: Text(fare.isBothConfirmed
                              ? 'Fare Agreed'
                              : 'Update Fare'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildJobActions(
    ServiceRequest job,
    ThemeProvider themeProvider,
    AuthProvider authProvider,
  ) {
    final isDark = themeProvider.isDarkMode;

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('fares')
          .where('service_request_id', isEqualTo: job.id)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        bool bothFareConfirmed = false;
        bool fareExists = false;

        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          final fareDoc = snapshot.data!.docs.first;
          final fareData = fareDoc.data() as Map<String, dynamic>;
          fareExists = true;
          final mechanicConfirmed = fareData['mechanic_confirmed'] ?? false;
          final clientConfirmed = fareData['client_confirmed'] ?? false;
          bothFareConfirmed = mechanicConfirmed && clientConfirmed;
        }

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF2D2D2D) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Job Actions',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 16),
              if (job.status == 'accepted') ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: bothFareConfirmed
                        ? () => _startJob(job, authProvider)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                          bothFareConfirmed ? AppColors.success : Colors.grey,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(
                      bothFareConfirmed
                          ? 'Start Job'
                          : fareExists
                              ? 'Waiting for Fare Confirmation'
                              : 'Propose Fare to Start',
                    ),
                  ),
                ),
              ] else if (job.status == 'in_progress') ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => _completeJob(job, authProvider),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('Complete Job'),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _openChat(job),
                  icon: const Icon(Icons.chat),
                  label: const Text('Chat with Client'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        isDark ? Colors.grey[700] : Colors.grey[300],
                    foregroundColor: isDark ? Colors.white : Colors.black87,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _startJob(ServiceRequest job, AuthProvider authProvider) async {
    final uid = authProvider.firebaseUser?.uid;
    if (uid == null) return;

    try {
      await _serviceRequestService.updateServiceRequestStatus(
        requestId: job.id,
        status: 'in_progress',
      );

      // Reload job data
      await _loadActiveJob();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job started successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _completeJob(
      ServiceRequest job, AuthProvider authProvider) async {
    final uid = authProvider.firebaseUser?.uid;
    if (uid == null) return;

    try {
      double finalCost = job.finalCost ?? job.estimatedCost ?? job.price ?? 0.0;

      // Try to use the confirmed fare amount if both sides agreed
      try {
        final fareSnap = await FirebaseFirestore.instance
            .collection('fares')
            .where('service_request_id', isEqualTo: job.id)
            .where('mechanic_confirmed', isEqualTo: true)
            .where('client_confirmed', isEqualTo: true)
            .orderBy('created_at', descending: true)
            .limit(1)
            .get();

        if (fareSnap.docs.isNotEmpty) {
          final fareData = fareSnap.docs.first.data();
          final fareAmount =
              double.tryParse(fareData['amount'].toString()) ?? 0.0;
          if (fareAmount > 0) finalCost = fareAmount;
        }
      } catch (e) {
        debugPrint('No confirmed fare found, using fallback cost. Error: $e');
      }

      await _serviceRequestService.updateServiceRequestStatus(
        requestId: job.id,
        status: 'completed',
        finalCost: finalCost,
      );

      // Reload job data
      await _loadActiveJob();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Job completed successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    // Remove any non-digit characters
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');

    if (cleanNumber.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Phone number not available')),
        );
      }
      return;
    }

    final url = Uri.parse('tel:$cleanNumber');

    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error making call: $e')),
        );
      }
    }
  }

  Future<void> _openMaps(double latitude, double longitude) async {
    final url = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude');

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open maps')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening maps: $e')),
        );
      }
    }
  }

  void _showLocationMap(double latitude, double longitude, String address) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.location_on, color: Colors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      address,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(latitude, longitude),
                  zoom: 15,
                ),
                markers: {
                  Marker(
                    markerId: const MarkerId('job_location'),
                    position: LatLng(latitude, longitude),
                    infoWindow: InfoWindow(title: 'Customer Location', snippet: address),
                  ),
                },
                zoomControlsEnabled: false,
                myLocationButtonEnabled: false,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.navigation_rounded, color: Colors.white),
                  label: const Text(
                    'Navigate with Google Maps',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _openMaps(latitude, longitude);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openChat(ServiceRequest job) async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final mechanicId = authProvider.firebaseUser?.uid;
    final clientId = job.clientId;

    if (mechanicId == null || clientId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to start chat')),
      );
      return;
    }

    try {
      // Show loading
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );

      // Create or find chat
      final chatId = await ChatService().createChat(
        clientId: clientId,
        mechanicId: mechanicId,
        serviceRequestId: job.id,
      );

      if (mounted) {
        Navigator.of(context).pop(); // Remove loading
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ClientChatScreen(chatId: chatId),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop(); // Remove loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start chat: $e')),
        );
      }
    }
  }

  // ✅ Helper for status colors
  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'accepted':
        return AppColors.success;
      case 'in_progress':
        return Colors.purple;
      case 'completed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}
