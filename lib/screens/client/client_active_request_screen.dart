import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:math' as math;
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/fare.dart';
import 'package:mechaline/screens/client/client_chat_screen.dart';
import 'package:mechaline/screens/client/client_review_screen.dart';
import 'package:mechaline/screens/common/fare_agreement_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class ClientActiveRequestScreen extends StatefulWidget {
  const ClientActiveRequestScreen({super.key});

  @override
  State<ClientActiveRequestScreen> createState() =>
      _ClientActiveRequestScreenState();
}

class _ClientActiveRequestScreenState extends State<ClientActiveRequestScreen> {
  GoogleMapController? _mapController;

  Future<void> _openMaps(double latitude, double longitude) async {
    final googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude',
    );
    try {
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      } else {
        final geoUrl =
            Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude');
        if (await canLaunchUrl(geoUrl)) {
          await launchUrl(geoUrl);
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not open map application')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error launching navigation: $e')),
        );
      }
    }
  }

  Future<void> _openMapsWithAddress(String address) async {
    final encoded = Uri.encodeComponent(address);
    final url =
        Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open map application')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error launching navigation: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;

    if (uid == null) {
      return const Center(child: Text('Please log in'));
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('serviceRequests')
          .where('client_id', isEqualTo: uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: AppColors.primary));
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.build_outlined,
                    size: 64,
                    color: isDarkMode ? Colors.white54 : Colors.black38),
                const SizedBox(height: 16),
                Text('No Active Requests',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : Colors.black,
                    )),
                const SizedBox(height: 8),
                Text('You don\'t have any active service requests',
                    style: TextStyle(
                      color: isDarkMode ? Colors.white70 : Colors.black54,
                    )),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    // Navigate to request creation screen
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Request Service'),
                ),
              ],
            ),
          );
        }

        // Filter and sort active requests client-side
        final activeRequests = snapshot.data!.docs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final status = data['status'] ?? '';
          final archived = data['archived'] ?? false;

          // Exclude archived requests
          if (archived == true) return false;

          // Include all statuses except cancelled and completed (unless just completed)
          return ['pending', 'accepted', 'in_progress'].contains(status) ||
              (status == 'completed' && data['reviewed'] != true);
        }).toList();

        if (activeRequests.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.build_outlined,
                    size: 64,
                    color: isDarkMode ? Colors.white54 : Colors.black38),
                const SizedBox(height: 16),
                Text('No Active Requests',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : Colors.black,
                    )),
                const SizedBox(height: 8),
                Text('You don\'t have any active service requests',
                    style: TextStyle(
                      color: isDarkMode ? Colors.white70 : Colors.black54,
                    )),
              ],
            ),
          );
        }

        // Sort by created_at and get the most recent
        activeRequests.sort((a, b) {
          final aData = a.data() as Map<String, dynamic>;
          final bData = b.data() as Map<String, dynamic>;
          final aTime = aData['created_at'] as Timestamp?;
          final bTime = bData['created_at'] as Timestamp?;
          if (aTime == null && bTime == null) return 0;
          if (aTime == null) return 1;
          if (bTime == null) return -1;
          return bTime.compareTo(aTime);
        });

        final requestDoc = activeRequests.first;
        final request = ServiceRequest.fromMap(
          requestDoc.data() as Map<String, dynamic>,
          requestDoc.id,
        );

        return _buildRequestView(request, isDarkMode);
      },
    );
  }

  Widget _buildRequestView(ServiceRequest request, bool isDarkMode) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('fares')
          .where('service_request_id', isEqualTo: request.id)
          .limit(1)
          .snapshots(),
      builder: (context, fareSnap) {
        Fare? fare;
        if (fareSnap.hasData && fareSnap.data!.docs.isNotEmpty) {
          fare = Fare.fromMap(
            fareSnap.data!.docs.first.data() as Map<String, dynamic>,
            fareSnap.data!.docs.first.id,
          );
        }

        final mechanicId =
            request.mechanicId ?? fare?.mechanicId ?? request.targetMechanicId;
        final bool isFareConfirmed =
            (fare != null && fare.isBothConfirmed) ||
                request.status == 'in_progress';

        if (mechanicId != null && mechanicId.isNotEmpty) {
          return StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(mechanicId)
                .snapshots(),
            builder: (context, mechSnap) {
              final mData =
                  mechSnap.data?.data() as Map<String, dynamic>?;
              return _buildRequestScaffold(
                request: request,
                fare: fare,
                isDarkMode: isDarkMode,
                isFareConfirmed: isFareConfirmed,
                mechanicData: mData,
              );
            },
          );
        }

        return _buildRequestScaffold(
          request: request,
          fare: fare,
          isDarkMode: isDarkMode,
          isFareConfirmed: isFareConfirmed,
          mechanicData: null,
        );
      },
    );
  }

  Widget _buildRequestScaffold({
    required ServiceRequest request,
    required Fare? fare,
    required bool isDarkMode,
    required bool isFareConfirmed,
    required Map<String, dynamic>? mechanicData,
  }) {
    String mechanicName = 'Mechanic';
    String shopName = 'Mechanic Workshop';
    String shopAddress = '';
    double? shopLat;
    double? shopLng;

    if (mechanicData != null) {
      mechanicName =
          mechanicData['name'] ?? mechanicData['shop_name'] ?? 'Mechanic';
      shopName = (mechanicData['shop_name'] != null &&
              mechanicData['shop_name'].toString().isNotEmpty)
          ? mechanicData['shop_name'].toString()
          : mechanicName;
      shopAddress = mechanicData['address']?.toString() ?? '';
      final loc = mechanicData['location'] as Map<String, dynamic>?;
      final latVal =
          mechanicData['latitude'] ?? loc?['lat'] ?? loc?['latitude'];
      final lngVal =
          mechanicData['longitude'] ?? loc?['lng'] ?? loc?['longitude'];
      if (latVal != null) shopLat = double.tryParse(latVal.toString());
      if (lngVal != null) shopLng = double.tryParse(lngVal.toString());
    }

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('request_location'),
        position: LatLng(request.latitude, request.longitude),
        infoWindow: InfoWindow(
          title: 'Your Breakdown Location',
          snippet: request.address,
        ),
      ),
    };

    if (shopLat != null && shopLng != null) {
      markers.add(
        Marker(
          markerId: const MarkerId('workshop_location'),
          position: LatLng(shopLat, shopLng),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: InfoWindow(
            title: shopName,
            snippet: shopAddress.isNotEmpty ? shopAddress : 'Workshop Location',
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Active Request")),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Map view with shop pin & floating Directions button
            Container(
              height: 200,
              width: double.infinity,
              margin: const EdgeInsets.all(16),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDarkMode ? 0.3 : 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: LatLng(request.latitude, request.longitude),
                      zoom: 14,
                    ),
                    markers: markers,
                    zoomControlsEnabled: false,
                    myLocationButtonEnabled: false,
                    onMapCreated: (controller) {
                      _mapController = controller;
                      if (isDarkMode) {
                        controller.setMapStyle(_darkMapStyle);
                      }
                      if (shopLat != null && shopLng != null) {
                        final minLat = math.min(request.latitude, shopLat);
                        final maxLat = math.max(request.latitude, shopLat);
                        final minLng = math.min(request.longitude, shopLng);
                        final maxLng = math.max(request.longitude, shopLng);
                        controller.animateCamera(
                          CameraUpdate.newLatLngBounds(
                            LatLngBounds(
                              southwest: LatLng(minLat, minLng),
                              northeast: LatLng(maxLat, maxLng),
                            ),
                            45,
                          ),
                        );
                      }
                    },
                  ),
                  if (isFareConfirmed &&
                      (shopLat != null || shopAddress.isNotEmpty))
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.navigation_rounded,
                            color: Colors.white, size: 16),
                        label: const Text(
                          'Get Directions',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          elevation: 4,
                        ),
                        onPressed: () {
                          if (shopLat != null && shopLng != null) {
                            _openMaps(shopLat, shopLng);
                          } else {
                            _openMapsWithAddress(shopAddress);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),

            // Progress Stepper
            _buildProgressStepper(request, isDarkMode),
            const SizedBox(height: 16),

            // Request details
            Padding(
              padding: const EdgeInsets.all(16),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                color: isDarkMode ? AppColors.darkCard : Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request.title,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : Colors.black,
                          )),
                      const SizedBox(height: 8),
                      Text(request.description,
                          style: TextStyle(
                            color: isDarkMode ? Colors.white70 : Colors.black54,
                          )),
                      const SizedBox(height: 8),
                      Text(
                          "Created: ${DateFormat('MMM dd, yyyy').format(request.createdAt)}"),

                      // Show cargo info if needed
                      if (request.needsCargo) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.accentOrange.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: AppColors.accentOrange, width: 1),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.local_shipping,
                                  color: Colors.orange, size: 24),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Cargo Service Required',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange,
                                        fontSize: 14,
                                      ),
                                    ),
                                    if (request.cargoDistance != null)
                                      Text(
                                        'Estimated: ${CargoPricing.formatPrice(CargoPricing.calculateCargoPrice(request.cargoDistance!))}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.accentOrange,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      // Fare section with workshop details & directions button
                      _buildFareSection(
                        request: request,
                        fare: fare,
                        mechanicName: mechanicName,
                        shopName: shopName,
                        shopAddress: shopAddress,
                        shopLat: shopLat,
                        shopLng: shopLng,
                        isFareConfirmed: isFareConfirmed,
                      ),
                      const SizedBox(height: 16),

                      // Show Rate Mechanic button if completed and not reviewed
                      if (request.status == AppConstants.statusCompleted)
                        Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.star),
                                label: const Text("Rate Mechanic"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: () async {
                                  final reviewed =
                                      await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ClientReviewScreen(
                                          serviceRequest: request),
                                    ),
                                  );
                                  if (reviewed == true) {
                                    setState(() {});
                                  }
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.check_circle),
                                label: const Text(
                                    "Close & Request Another Service"),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                onPressed: () => _closeRequestAndShowOptions(
                                    context, request),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),

                      // Action buttons: Get Directions (if fare confirmed) + Chat
                      Row(
                        children: [
                          if (isFareConfirmed &&
                              (shopLat != null || shopAddress.isNotEmpty)) ...[
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.navigation_rounded,
                                    size: 18, color: Colors.white),
                                label: const Text(
                                  "Get Directions",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: () {
                                  if (shopLat != null && shopLng != null) {
                                    _openMaps(shopLat, shopLng);
                                  } else {
                                    _openMapsWithAddress(shopAddress);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: isFareConfirmed &&
                                    (shopLat != null || shopAddress.isNotEmpty)
                                ? OutlinedButton.icon(
                                    icon: const Icon(Icons.chat, size: 18),
                                    label: const Text(
                                      "Chat with Mechanic",
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ClientChatScreen(
                                              serviceRequest: request),
                                        ),
                                      );
                                    },
                                  )
                                : ElevatedButton.icon(
                                    icon: const Icon(Icons.chat),
                                    label: const Text("Chat with Mechanic"),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ClientChatScreen(
                                              serviceRequest: request),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFareSection({
    required ServiceRequest request,
    required Fare? fare,
    required String mechanicName,
    required String shopName,
    required String shopAddress,
    required double? shopLat,
    required double? shopLng,
    required bool isFareConfirmed,
  }) {
    if (fare == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          border: Border.all(color: Colors.grey[300]!, width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.hourglass_empty,
                    color: Colors.grey[600], size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Waiting for fare proposal',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'The mechanic will propose a fare based on the work needed',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fare.isBothConfirmed
            ? Colors.green[50]
            : (fare.clientConfirmed ? Colors.blue[50] : Colors.orange[50]),
        border: Border.all(
          color: fare.isBothConfirmed
              ? Colors.green
              : (fare.clientConfirmed ? Colors.blue : Colors.orange),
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
                    : (fare.clientConfirmed
                        ? Icons.schedule
                        : Icons.notification_important),
                color: fare.isBothConfirmed
                    ? Colors.green
                    : (fare.clientConfirmed
                        ? Colors.blue
                        : Colors.orange[900]),
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  fare.isBothConfirmed
                      ? 'Fare Agreed!'
                      : (fare.clientConfirmed
                          ? 'Waiting for Mechanic'
                          : '⚡ New Fare Proposal'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: fare.isBothConfirmed
                        ? AppColors.success
                        : (fare.clientConfirmed
                            ? AppColors.accent
                            : Colors.orange[900]),
                  ),
                ),
              ),
              Text(
                'Rs ${fare.amount.toStringAsFixed(0)}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E1E1E),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            fare.description,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E1E1E),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                fare.mechanicConfirmed ? Icons.check : Icons.close,
                size: 16,
                color: fare.mechanicConfirmed
                    ? AppColors.success
                    : AppColors.error,
              ),
              Text(
                ' $mechanicName  ',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E1E1E),
                ),
              ),
              Icon(
                fare.clientConfirmed ? Icons.check : Icons.close,
                size: 16,
                color: fare.clientConfirmed
                    ? AppColors.success
                    : AppColors.error,
              ),
              const Text(
                ' You',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E1E1E),
                ),
              ),
            ],
          ),

          // Workshop details & Get Directions button after mechanic accepts / fare confirmed
          if (isFareConfirmed) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.green.shade300, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(Icons.storefront_rounded,
                            color: AppColors.primary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shopName,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E1E1E),
                              ),
                            ),
                            if (shopAddress.isNotEmpty)
                              Text(
                                shopAddress,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[700],
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.navigation_rounded,
                          color: Colors.white, size: 18),
                      label: const Text(
                        'Get Directions to Workshop',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 1,
                      ),
                      onPressed: () {
                        if (shopLat != null && shopLng != null) {
                          _openMaps(shopLat, shopLng);
                        } else if (shopAddress.isNotEmpty) {
                          _openMapsWithAddress(shopAddress);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content:
                                  Text('Workshop location is not available'),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (!fare.clientConfirmed) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accentOrange.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.priority_high,
                      color: Colors.orange[900], size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Action required: Review and confirm the fare',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange[900],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _showCounterOfferDialog(context, request, fare);
                    },
                    icon: const Icon(Icons.edit, size: 18),
                    label: const Text(
                      'Counter Offer',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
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
                            serviceRequest: request,
                            isMechanic: false,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.check_circle, size: 18),
                    label: const Text(
                      'Accept',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressStepper(ServiceRequest request, bool isDarkMode) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('fares')
          .where('service_request_id', isEqualTo: request.id)
          .limit(1)
          .snapshots(),
      builder: (context, fareSnapshot) {
        Fare? fare;
        if (fareSnapshot.hasData && fareSnapshot.data!.docs.isNotEmpty) {
          fare = Fare.fromMap(
            fareSnapshot.data!.docs.first.data() as Map<String, dynamic>,
            fareSnapshot.data!.docs.first.id,
          );
        }

        // Determine current stage
        int currentStage = 0;
        String stageMessage = '';
        Color stageColor = Colors.orange;

        if (request.status == 'pending') {
          currentStage = 0;
          stageMessage = '🔍 Waiting for a mechanic to accept';
          stageColor = Colors.orange;
        } else if (request.status == 'accepted' && fare == null) {
          currentStage = 1;
          stageMessage = '⏳ Mechanic accepted - Preparing fare proposal';
          stageColor = Colors.blue;
        } else if (fare != null && !fare.isBothConfirmed) {
          currentStage = 2;
          if (fare.clientConfirmed) {
            stageMessage = '⏳ Waiting for mechanic confirmation';
            stageColor = Colors.blue;
          } else {
            stageMessage = '💰 Fare proposed - Review and confirm';
            stageColor = Colors.orange;
          }
        } else if (fare != null && fare.isBothConfirmed) {
          currentStage = 3;
          if (request.status == 'in_progress') {
            stageMessage = '🔧 Work in progress';
            stageColor = Colors.green;
          } else {
            stageMessage = '✅ Fare agreed - Ready to start';
            stageColor = Colors.green;
          }
        } else if (request.status == 'completed') {
          currentStage = 4;
          stageMessage = '✅ Service completed - Ready to close';
          stageColor = Colors.green;
        }

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                stageColor.withOpacity(0.1),
                stageColor.withOpacity(0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: stageColor, width: 2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Current stage message
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: stageColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _getStageIcon(currentStage),
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Service Status',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDarkMode ? Colors.white70 : Colors.black54,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          stageMessage,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : Colors.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Progress bar
              Row(
                children: List.generate(5, (index) {
                  bool isCompleted = index <= currentStage;
                  bool isCurrent = index == currentStage;

                  return Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: isCompleted
                                  ? stageColor
                                  : (isDarkMode
                                      ? Colors.grey[700]
                                      : Colors.grey[300]),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        if (index < 4)
                          Container(
                            width: 12,
                            height: 12,
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                              color: isCompleted
                                  ? stageColor
                                  : (isDarkMode
                                      ? Colors.grey[700]
                                      : Colors.grey[300]),
                              shape: BoxShape.circle,
                              border: isCurrent
                                  ? Border.all(color: stageColor, width: 3)
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),

              // Stage labels
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStageLabel('Pending', 0, currentStage, isDarkMode),
                  _buildStageLabel('Accepted', 1, currentStage, isDarkMode),
                  _buildStageLabel('Fare', 2, currentStage, isDarkMode),
                  _buildStageLabel('In Progress', 3, currentStage, isDarkMode),
                  _buildStageLabel('Done', 4, currentStage, isDarkMode),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  void _showCounterOfferDialog(
      BuildContext context, ServiceRequest request, Fare currentFare) {
    final TextEditingController amountController = TextEditingController();
    final TextEditingController reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          'Counter Offer',
          style: TextStyle(
            color: Color(0xFF1E1E1E),
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade300),
                ),
                child: Text(
                  'Current Fare: Rs ${currentFare.amount.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade900,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Your Counter Offer:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E1E1E),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                style: const TextStyle(
                  color: Color(0xFF1E1E1E),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (Rs)',
                  labelStyle: const TextStyle(color: Colors.black87),
                  hintText: 'Enter your offer',
                  hintStyle: TextStyle(color: Colors.grey.shade500),
                  prefixText: 'Rs ',
                  prefixStyle: const TextStyle(
                    color: Color(0xFF1E1E1E),
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade400),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: AppColors.primary, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                maxLines: 3,
                style: const TextStyle(
                  color: Color(0xFF1E1E1E),
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  labelText: 'Reason (Optional)',
                  labelStyle: const TextStyle(color: Colors.black87),
                  hintText: 'Why this amount?',
                  hintStyle: TextStyle(color: Colors.grey.shade500),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade400),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide:
                        const BorderSide(color: AppColors.primary, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'The mechanic will be notified of your counter offer.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(amountController.text);
              if (amount == null || amount <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a valid amount'),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }

              try {
                // Update the fare with client's counter offer
                await FirebaseFirestore.instance
                    .collection('fares')
                    .doc(currentFare.id)
                    .update({
                  'amount': amount,
                  'description': reasonController.text.isNotEmpty
                      ? '${currentFare.description} - Client counter: ${reasonController.text}'
                      : currentFare.description,
                  'client_confirmed': false,
                  'mechanic_confirmed': false,
                  'updated_at': FieldValue.serverTimestamp(),
                });

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Counter offer sent to mechanic'),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Send Counter Offer',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageLabel(
      String label, int stage, int currentStage, bool isDarkMode) {
    bool isActive = stage <= currentStage;
    return Expanded(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 10,
          fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
          color: isActive
              ? (isDarkMode ? Colors.white : Colors.black87)
              : (isDarkMode ? Colors.white38 : Colors.black38),
        ),
      ),
    );
  }

  IconData _getStageIcon(int stage) {
    switch (stage) {
      case 0:
        return Icons.schedule;
      case 1:
        return Icons.check_circle_outline;
      case 2:
        return Icons.attach_money;
      case 3:
        return Icons.build;
      case 4:
        return Icons.done_all;
      default:
        return Icons.info;
    }
  }

  Future<void> _closeRequestAndShowOptions(
      BuildContext context, ServiceRequest request) async {
    try {
      // Mark the request as archived/closed
      await FirebaseFirestore.instance
          .collection('serviceRequests')
          .doc(request.id)
          .update({
        'archived': true,
        'archived_at': FieldValue.serverTimestamp(),
      });

      if (!context.mounted) return;

      // Show success dialog with options
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green, size: 28),
              const SizedBox(width: 12),
              const Text('Service Completed!'),
            ],
          ),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Your service request has been completed and closed.'),
              SizedBox(height: 16),
              Text(
                'What would you like to do next?',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                // Return to dashboard
                Navigator.pushNamedAndRemoveUntil(
                  context,
                  AppRoutes.clientDashboard,
                  (route) => false,
                );
              },
              child: const Text('Return to Dashboard'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                // Navigate to request service screen
                Navigator.pushNamed(context, AppRoutes.clientRequestService);
              },
              icon: const Icon(Icons.add_circle),
              label: const Text('Request Another Service'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error closing request: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Dark mode map style
  static const String _darkMapStyle = '''
  [
    {"elementType": "geometry","stylers": [{"color": "#212121"}]},
    {"elementType": "labels.icon","stylers": [{"visibility": "off"}]}
  ]
  ''';
}
