import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'dart:math' as math;
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/fare.dart';
import 'package:mechaline/screens/common/chat_screen.dart';
import 'package:mechaline/screens/client/client_review_screen.dart';
import 'package:mechaline/screens/client/client_service_history_screen.dart';
import 'package:mechaline/screens/common/fare_agreement_screen.dart';
import 'package:mechaline/screens/client/client_request_service_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/services/fare_service.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/service_request_service.dart';

/// Step (0-4), message and colour shown for a request.
(int, String, Color) requestProgress(String status, Fare? fare) {
  switch (status) {
    case 'cancelled':
      return (0, 'This request was cancelled', Colors.red);
    case 'completed':
      return (4, '✅ Service completed', Colors.green);
    case 'in_progress':
      return (3, '🔧 Work in progress', Colors.green);
    case 'arrived':
      return (3, '📍 Mechanic has arrived', Colors.green);
    case 'on_the_way':
      return (3, '🚗 Mechanic is on the way', Colors.blue);
    case 'accepted':
      if (fare == null) {
        return (1, '⏳ Mechanic accepted - Preparing fare proposal', Colors.blue);
      }
      if (fare.isBothConfirmed) return (3, '✅ Fare agreed - Ready to start', Colors.green);
      return fare.clientConfirmed
          ? (2, '⏳ Waiting for mechanic confirmation', Colors.blue)
          : (2, '💰 Fare proposed - Review and confirm', Colors.orange);
    default:
      return (0, '🔍 Waiting for a mechanic to accept', Colors.orange);
  }
}

/// The client's newest open request, or the one with [requestId].
class ClientActiveRequestScreen extends StatefulWidget {
  final String? requestId;
  const ClientActiveRequestScreen({super.key, this.requestId});

  @override
  State<ClientActiveRequestScreen> createState() =>
      _ClientActiveRequestScreenState();
}

class _ClientActiveRequestScreenState extends State<ClientActiveRequestScreen> {
  Stream<List<Map<String, dynamic>>>? _requests;
  // Kept between builds, so a rebuild doesn't reload them.
  String? _fareOf, _mechanicOf;
  Stream<Fare?>? _fare;
  Stream<Map<String, dynamic>?>? _mechanic;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final uid = Provider.of<AuthProvider>(context, listen: false).uid;
    _fareOf = _mechanicOf = null;
    _requests =
        uid == null ? null : ServiceRequestService().watchRequests(clientId: uid);
  }

  void _openDirections(double? lat, double? lng, String address) {
    final uri = lat != null && lng != null
        ? Uri.https('www.google.com', '/maps/dir/',
            {'api': '1', 'destination': '$lat,$lng'})
        : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address});
    openUri(context, uri, failed: 'Could not open the map');
  }

  Future<void> _openChat(ServiceRequest request, String mechanicId) async {
    try {
      final chatId = await ChatService().createChat(
          clientId: request.clientId,
          mechanicId: mechanicId,
          serviceRequestId: request.id);
      if (!mounted) return;
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ChatScreen(chatId: chatId)));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(widget.requestId == null ? 'Active Request' : 'Service Request')),
        body: _buildBody(context),
      );

  Widget _none(String title, String text, bool isDarkMode) => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.build_outlined,
                size: 64, color: isDarkMode ? Colors.white54 : Colors.black38),
            const SizedBox(height: 16),
            Text(title,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black,
                )),
            const SizedBox(height: 8),
            Text(text,
                style: TextStyle(color: isDarkMode ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ClientRequestServiceScreen())),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Request Service'),
            ),
          ],
        ),
      );

  Widget _buildBody(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    if (_requests == null) return const Center(child: Text('Please log in'));

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError && !snapshot.hasData) {
          return LoadError(snapshot.error, onRetry: () => setState(_load));
        }
        if (!snapshot.hasData) {
          return const Center(
              child: CircularProgressIndicator(color: AppColors.primary));
        }

        // Newest first. Finished ones stay until they are closed or rated.
        final data = snapshot.data!.where((r) {
          if (widget.requestId != null) return r['id'] == widget.requestId;
          if (r['archived'] == true) return false;
          return ['pending', ...activeJobStatuses].contains(r['status']) ||
              (r['status'] == 'completed' && r['reviewed'] != true);
        }).firstOrNull;
        if (data == null) {
          return widget.requestId == null
              ? _none('No Active Requests', 'You don\'t have any active service requests',
                  isDarkMode)
              : _none('Request not found', 'It may have been removed', isDarkMode);
        }
        return _buildRequestView(ServiceRequest.fromMap(data, data['id']), isDarkMode);
      },
    );
  }

  Widget _buildRequestView(ServiceRequest request, bool isDarkMode) {
    if (_fareOf != request.id) {
      _fareOf = request.id;
      _fare = FareService().watchFareForRequest(request.id);
    }
    return StreamBuilder<Fare?>(
      stream: _fare,
      builder: (context, fareSnap) {
        final Fare? fare = fareSnap.data;

        final mechanicId =
            request.mechanicId ?? fare?.mechanicId ?? request.targetMechanicId;
        final bool isFareConfirmed =
            (fare != null && fare.isBothConfirmed) ||
                ['on_the_way', 'arrived', 'in_progress', 'completed']
                    .contains(request.status);

        if (mechanicId != null && mechanicId.isNotEmpty) {
          if (_mechanicOf != mechanicId) {
            _mechanicOf = mechanicId;
            _mechanic = Provider.of<AuthProvider>(context, listen: false)
                .watchUser(mechanicId);
          }
          return StreamBuilder<Map<String, dynamic>?>(
            stream: _mechanic,
            builder: (context, mechSnap) {
              final mData = mechSnap.data;
              return _buildRequestScaffold(
                request: request,
                fare: fare,
                isDarkMode: isDarkMode,
                isFareConfirmed: isFareConfirmed,
                mechanicData: mData,
                mechanicId: mechanicId,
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
    String? mechanicId,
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

    return SingleChildScrollView(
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
                    style: isDarkMode ? _darkMapStyle : null,
                    onMapCreated: (controller) {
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
                        onPressed: () => _openDirections(shopLat, shopLng, shopAddress),
                      ),
                    ),
                ],
              ),
            ),

            // Progress Stepper
            _buildProgressStepper(request, fare, isDarkMode),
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

                      if (request.images?.isNotEmpty == true) ...[
                        const SizedBox(height: 12),
                        PhotoStrip(request.images!),
                      ],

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
                      if (request.status == AppConstants.statusCompleted &&
                          !request.reviewed)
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
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ClientReviewScreen(
                                          serviceRequest: request,
                                          mechanicName: mechanicName),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (widget.requestId == null) SizedBox(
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
                                onPressed: () => _closeRequestAndShowOptions(request),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),

                      if (canCancel(request.status))
                        SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed: () => cancelRequest(context, request),
                            child: const Text('Cancel Request'),
                          ),
                        ),

                      // Action buttons: Get Directions (if fare confirmed) + Chat
                      if (mechanicId != null && request.status != 'cancelled') Row(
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
                                onPressed: () => _openDirections(shopLat, shopLng, shopAddress),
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
                                      "Chat",
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    onPressed: () => _openChat(request, mechanicId),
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
                                    onPressed: () => _openChat(request, mechanicId),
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
                    color: Colors.grey[700], size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Waiting for fare proposal',
                    style: TextStyle(
                      color: Color(0xFF1E1E1E),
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
                color: Colors.grey[700],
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
                rs(fare.amount),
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
                      onPressed: shopLat == null && shopAddress.isEmpty
                          ? null
                          : () => _openDirections(shopLat, shopLng, shopAddress),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (!fare.clientConfirmed && request.status == 'accepted') ...[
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

  Widget _buildProgressStepper(ServiceRequest request, Fare? fare, bool isDarkMode) {
    final (currentStage, stageMessage, stageColor) =
        requestProgress(request.status, fare);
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
  }

  void _showCounterOfferDialog(
      BuildContext context, ServiceRequest request, Fare currentFare) {
    final TextEditingController amountController = TextEditingController();
    final TextEditingController reasonController = TextEditingController();

    String? error;
    var saving = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setDialog) => AlertDialog(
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
                  'Current Fare: ${rs(currentFare.amount)}',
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
                inputFormatters: moneyInput,
                style: const TextStyle(
                  color: Color(0xFF1E1E1E),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  labelText: 'Amount (Rs)',
                  labelStyle: const TextStyle(color: Colors.black87),
                  errorText: error,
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
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: saving
                ? null
                : () async {
                    final amount = parseAmount(amountController.text);
                    if (amount == null) {
                      setDialog(() => error = amountError);
                      return;
                    }
                    setDialog(() => saving = true);
                    try {
                      final reason = reasonController.text.trim();
                      await FareService().updateFare(currentFare.id, {
                        'amount': amount,
                        'description': reason.isNotEmpty
                            ? '${currentFare.description} - Client counter: $reason'
                            : currentFare.description,
                        // My own offer; only the mechanic still has to agree.
                        'client_confirmed': true,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        showMessage(this.context, 'Counter offer sent to the mechanic');
                      }
                    } catch (e) {
                      if (!ctx.mounted) return;
                      setDialog(() {
                        saving = false;
                        error = friendlyError(e);
                      });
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
      )),
    );
  }

  Widget _buildStageLabel(
      String label, int stage, int currentStage, bool isDarkMode) {
    bool isActive = stage <= currentStage;
    return Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            color: isActive
                ? (isDarkMode ? Colors.white : Colors.black87)
                : (isDarkMode ? Colors.white38 : Colors.black38),
          ),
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

  Future<void> _closeRequestAndShowOptions(ServiceRequest request) async {
    // Closing removes this request, and the part of the screen that shows it.
    final nav = Navigator.of(context);
    try {
      await ServiceRequestService().updateRequestFields(
          request.id, {'archived': true},
          stampField: 'archived_at');
    } catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    if (!nav.mounted) return;
    final again = await showDialog<bool>(
      context: nav.context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Service Completed!'),
        content: const Text(
            'Your request is closed. You can still rate the mechanic from '
            'My Bookings in your profile.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Return to Dashboard'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Request Another Service'),
          ),
        ],
      ),
    );
    if (!nav.mounted) return;
    nav.pushNamedAndRemoveUntil(AppRoutes.clientDashboard, (route) => false);
    if (again == true) {
      nav.push(MaterialPageRoute(builder: (_) => const ClientRequestServiceScreen()));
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
