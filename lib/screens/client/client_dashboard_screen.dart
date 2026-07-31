import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:mechaline/models/service_request.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/screens/client/client_profile_screen.dart';
import 'package:mechaline/screens/client/client_request_service_screen.dart';
import 'package:mechaline/screens/client/client_service_history_screen.dart';
import 'package:mechaline/screens/client/client_active_request_screen.dart';
import 'package:mechaline/screens/client/client_chats_list_screen.dart';
import 'package:mechaline/screens/client/client_chat_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_profile_screen.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/client_bottom_nav.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/services/location_service.dart';

class ClientDashboardScreen extends StatefulWidget {
  const ClientDashboardScreen({super.key});

  @override
  State<ClientDashboardScreen> createState() => _ClientDashboardScreenState();
}

class _ClientDashboardScreenState extends State<ClientDashboardScreen> {
  GoogleMapController? _mapController;
  int _currentIndex = 0;

  bool _hasActiveRequest = false;
  ServiceRequest? _activeRequest;

  // Mechanic discovery
  List<app_models.User> _nearbyMechanics = [];
  Set<Marker> _markers = {};
  bool _isLoadingMechanics = false;
  app_models.User? _selectedMechanic;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;
    final userType = await authProvider.getUserType();

    if (uid != null && userType != null) {
      final activeRequests = await ServiceRequestService().getActiveRequests();
      setState(() {
        _hasActiveRequest = activeRequests.isNotEmpty;
        // ✅ Just assign the first ServiceRequest object
        _activeRequest =
            activeRequests.isNotEmpty ? activeRequests.first : null;
      });

      // Load mechanics on map
      _loadNearbyMechanics();

      // Check for mandatory profile fields
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkProfileRequirements();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        // Show confirmation dialog before exiting app
        final shouldExit = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Exit App'),
            content: const Text('Do you want to exit MechaLine?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Exit'),
              ),
            ],
          ),
        );
        if (shouldExit == true && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(
            _getAppBarTitle(),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          actions: [
            // Theme toggle
            IconButton(
              icon: Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => themeProvider.toggleTheme(),
            ),
            // Service Requests / Proposed Fares selector button
            Consumer<AuthProvider>(
              builder: (context, authProvider, _) {
                final uid = authProvider.firebaseUser?.uid;
                if (uid == null) return const SizedBox.shrink();

                return StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('serviceRequests')
                      .where('client_id', isEqualTo: uid)
                      .snapshots(),
                  builder: (context, requestSnapshot) {
                    return StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('fares')
                          .snapshots(),
                      builder: (context, fareSnapshot) {
                        bool hasPendingFareReview = false;

                        if (requestSnapshot.hasData &&
                            fareSnapshot.hasData &&
                            requestSnapshot.data!.docs.isNotEmpty) {
                          final clientRequestIds = requestSnapshot.data!.docs
                              .map((d) => d.id)
                              .toSet();

                          for (var doc in fareSnapshot.data!.docs) {
                            final data = doc.data() as Map<String, dynamic>;
                            final reqId = data['service_request_id'];
                            if (clientRequestIds.contains(reqId)) {
                              final clientConfirmed =
                                  data['client_confirmed'] ?? false;
                              final mechanicConfirmed =
                                  data['mechanic_confirmed'] ?? false;
                              if (mechanicConfirmed && !clientConfirmed) {
                                hasPendingFareReview = true;
                                break;
                              }
                            }
                          }
                        }

                        return IconButton(
                          icon: Stack(
                            children: [
                              const Icon(Icons.attach_money, size: 28),
                              if (hasPendingFareReview)
                                Positioned(
                                  right: 0,
                                  top: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Text(
                                      '!',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          onPressed: () {
                            if (authProvider.firebaseUser != null) {
                              _showServiceRequestsSelector(
                                  context, authProvider.firebaseUser!.uid);
                            }
                          },
                          tooltip: hasPendingFareReview
                              ? 'New Fare Proposal - Review Required'
                              : 'View Service Requests & Fares',
                        );
                      },
                    );
                  },
                );
              },
            ),
            // Profile button
            Consumer<AuthProvider>(
              builder: (context, authProvider, child) {
                return FutureBuilder<Map<String, dynamic>?>(
                  future: authProvider.getUserProfile().catchError((e) {
                    debugPrint('Error getting user profile: $e');
                    return null;
                  }),
                  builder: (context, snapshot) {
                    final name = snapshot.data?['name'] ?? 'User';
                    return IconButton(
                      icon: CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'U',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ClientProfileScreen(),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ],
        ),
        body: _buildBody(),
        floatingActionButton: _currentIndex == 0 && !_hasActiveRequest
            ? FloatingActionButton.extended(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ClientRequestServiceScreen(),
                    ),
                  );
                },
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.build),
                label: const Text('Request Service'),
              )
            : null,
        bottomNavigationBar: ClientBottomNav(
          currentIndex: _currentIndex,
          onTap: (index) {
            setState(() {
              if (index == 0) {
                _hasActiveRequest = false;
              }
              _currentIndex = index;
            });
          },
        ),
      ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 0:
        return 'Dashboard';
      case 1:
        return 'My Chats';
      case 2:
        return 'Service History';
      case 3:
        return 'Profile';
      default:
        return 'MechaLine';
    }
  }

  Widget _buildBody() {
    switch (_currentIndex) {
      case 0:
        return _hasActiveRequest
            ? Column(
                children: [
                  Container(
                    width: double.infinity,
                    color: AppColors.primary,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setState(() => _hasActiveRequest = false);
                          },
                          icon: const Icon(Icons.arrow_back,
                              color: Colors.white, size: 20),
                          label: const Text(
                            'Back to Dashboard Map',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            final authProvider = Provider.of<AuthProvider>(
                                context,
                                listen: false);
                            if (authProvider.firebaseUser != null) {
                              _showServiceRequestsSelector(
                                  context, authProvider.firebaseUser!.uid);
                            }
                          },
                          icon: const Icon(Icons.list_alt,
                              color: Colors.white, size: 18),
                          label: const Text(
                            'All Requests',
                            style: TextStyle(
                                color: Colors.white, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Expanded(child: ClientActiveRequestScreen()),
                ],
              )
            : _buildMapView();
      case 1:
        return const ClientChatsListScreen();
      case 2:
        return const ClientServiceHistoryScreen();
      case 3:
        return const ClientProfileScreen();
      default:
        return const Center(child: Text('Page not found'));
    }
  }

  Widget _buildMapView() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return FutureBuilder(
      future: LocationService().getCurrentLocation(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
              child: CircularProgressIndicator(color: AppColors.primary));
        }
        if (snapshot.hasError) {
          return Center(child: Text('Location Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: Text('Waiting for location...'));
        }

        final location = snapshot.data!;
        return Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: LatLng(location.latitude!, location.longitude!),
                zoom: 13,
              ),
              myLocationEnabled: true,
              myLocationButtonEnabled: true,
              mapType: MapType.normal,
              markers: _markers,
              padding: EdgeInsets.only(
                top: 100, // Space for search bar
                bottom: _nearbyMechanics.isNotEmpty
                    ? 140
                    : 80, // Space for refresh button and FAB
              ),
              onMapCreated: (controller) {
                _mapController = controller;
                if (isDarkMode) {
                  controller.setMapStyle(_darkMapStyle);
                }
              },
            ),
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: isDarkMode ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _searchNearbyMechanics,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.search,
                              color:
                                  isDarkMode ? Colors.white70 : Colors.black54),
                          const SizedBox(width: 12),
                          Text('Find mechanics near me',
                              style: TextStyle(
                                fontSize: 16,
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.black54,
                              )),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text('Search',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                )),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Floating refresh button
            if (_nearbyMechanics.isNotEmpty)
              Positioned(
                bottom: 80,
                right: 16,
                child: Column(
                  children: [
                    FloatingActionButton(
                      heroTag: 'refresh_mechanics',
                      onPressed: _loadNearbyMechanics,
                      backgroundColor: AppColors.primary,
                      child: _isLoadingMechanics
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.refresh, color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${_nearbyMechanics.length} mechanics',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _searchNearbyMechanics() async {
    try {
      final location = await LocationService().getCurrentLocation();
      if (location.latitude == null || location.longitude == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Unable to determine location')));
        }
        return;
      }

      final mechanicsData = await ServiceRequestService().getNearbyMechanics(
        latitude: location.latitude!,
        longitude: location.longitude!,
        radiusKm: 30.0,
      );

      if (!mounted) return;

      if (mechanicsData.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No mechanics found within 30km')));
        return;
      }

      // Convert to User objects and generate map markers
      final mechanics =
          mechanicsData.map((data) => data['user'] as app_models.User).toList();
      final Set<Marker> markers = {};

      for (var mechanic in mechanics) {
        if (mechanic.location != null) {
          final latRaw =
              mechanic.location!['lat'] ?? mechanic.location!['latitude'];
          final lngRaw =
              mechanic.location!['lng'] ?? mechanic.location!['longitude'];
          final lat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
          final lng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

          if (lat != null && lng != null && (lat != 0.0 || lng != 0.0)) {
            markers.add(
              Marker(
                markerId: MarkerId('mechanic_${mechanic.id}'),
                position: LatLng(lat, lng),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueOrange, // Distinctive Orange marker
                ),
                infoWindow: InfoWindow(
                  title: mechanic.shopName?.isNotEmpty == true
                      ? mechanic.shopName!
                      : (mechanic.name.isNotEmpty ? mechanic.name : 'Mechanic'),
                  snippet: mechanic.phone.isNotEmpty
                      ? 'Phone: ${mechanic.phone}'
                      : 'Mechanic Nearby',
                ),
                onTap: () => _showMechanicDetails(mechanic),
              ),
            );
          }
        }
      }

      setState(() {
        _nearbyMechanics = mechanics;
        _markers = markers;
      });

      // Animate map camera to center on first mechanic if available
      if (_mapController != null && markers.isNotEmpty) {
        final firstMarkerPos = markers.first.position;
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(firstMarkerPos, 14.0),
        );
      }

      final isDarkMode = Theme.of(context).brightness == Brightness.dark;

      // Show bottom sheet with rich mechanic details
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          return DraggableScrollableSheet(
            initialChildSize: 0.65,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            builder: (context, scrollController) => Container(
              decoration: BoxDecoration(
                color: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.grey[400],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Nearby Mechanics (${mechanics.length})',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkMode ? Colors.white : Colors.black,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close,
                            color: isDarkMode ? Colors.white70 : Colors.black87),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: mechanicsData.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final entry = mechanicsData[index];
                        final m = entry['user'] as app_models.User;
                        final distanceMeters = entry['distanceMeters'] as double?;
                        final distanceKm = distanceMeters != null
                            ? (distanceMeters / 1000.0)
                            : null;
                        final averageRating = entry['rating'] as double? ?? 0.0;
                        final reviewCount = entry['reviewCount'] as int? ?? 0;

                        final latRaw = m.location?['lat'] ?? m.location?['latitude'];
                        final lngRaw = m.location?['lng'] ?? m.location?['longitude'];
                        final lat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
                        final lng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

                        return Card(
                          elevation: 3,
                          color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.grey[50],
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: AppColors.primary.withOpacity(0.3),
                              width: 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header: Avatar, Name, Rating, Distance
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 26,
                                      backgroundColor: AppColors.primary,
                                      backgroundImage: m.profileImage != null
                                          ? NetworkImage(m.profileImage!)
                                          : null,
                                      child: m.profileImage == null
                                          ? Text(
                                              (m.name.isNotEmpty ? m.name[0] : 'M')
                                                  .toUpperCase(),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 18,
                                              ),
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.name.isNotEmpty ? m.name : 'Mechanic',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: isDarkMode
                                                  ? Colors.white
                                                  : Colors.black,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              const Icon(Icons.star,
                                                  color: Colors.amber, size: 16),
                                              const SizedBox(width: 4),
                                              Text(
                                                averageRating > 0
                                                    ? '${averageRating.toStringAsFixed(1)} ($reviewCount reviews)'
                                                    : 'No reviews yet',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isDarkMode
                                                      ? Colors.white70
                                                      : Colors.grey[700],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (distanceKm != null)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.navigation,
                                                size: 12, color: AppColors.primary),
                                            const SizedBox(width: 4),
                                            Text(
                                              '${distanceKm.toStringAsFixed(1)} km',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),

                                const SizedBox(height: 10),
                                const Divider(height: 1),
                                const SizedBox(height: 10),

                                // Shop Name
                                Row(
                                  children: [
                                    const Icon(Icons.store,
                                        size: 16, color: AppColors.primary),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Shop: ${m.shopName?.isNotEmpty == true ? m.shopName! : 'Auto Workshop'}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: isDarkMode
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Experience
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const Icon(Icons.work_history,
                                        size: 16, color: Colors.orange),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Experience: ${m.experience != null ? "${m.experience} Years" : "Not specified"}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDarkMode
                                            ? Colors.white70
                                            : Colors.grey[800],
                                      ),
                                    ),
                                  ],
                                ),

                                // Phone
                                if (m.phone.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.phone,
                                          size: 16, color: Colors.green),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Phone: ${m.phone}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: isDarkMode
                                              ? Colors.white70
                                              : Colors.grey[800],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],

                                // Bio / About
                                if (m.bio?.isNotEmpty == true) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.notes,
                                          size: 16, color: Colors.blue),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Bio: ${m.bio!}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            color: isDarkMode
                                                ? Colors.white70
                                                : Colors.grey[700],
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],

                                // Specialities / Skills
                                if (m.skills != null && m.skills!.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    'Specialities:',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isDarkMode
                                          ? Colors.white70
                                          : Colors.grey[800],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: m.skills!
                                        .map((skill) => Container(
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isDarkMode
                                                    ? Colors.grey[800]
                                                    : Colors.blue[50],
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                    color: Colors.blue
                                                        .withOpacity(0.3)),
                                              ),
                                              child: Text(
                                                skill,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            ))
                                        .toList(),
                                  ),
                                ],

                                const SizedBox(height: 12),

                                // Action Buttons
                                Row(
                                  children: [
                                    if (lat != null && lng != null) ...[
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () {
                                            Navigator.pop(ctx);
                                            if (_mapController != null) {
                                              _mapController!.animateCamera(
                                                CameraUpdate.newLatLngZoom(
                                                    LatLng(lat, lng), 16.0),
                                              );
                                            }
                                            _showMechanicDetails(m);
                                          },
                                          icon: const Icon(Icons.map, size: 16),
                                          label: const Text('View on Map',
                                              style: TextStyle(fontSize: 12)),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.primary,
                                            side: const BorderSide(
                                                color: AppColors.primary),
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    if (m.phone.isNotEmpty) ...[
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          onPressed: () =>
                                              _callMechanic(m.phone),
                                          icon: const Icon(Icons.phone,
                                              size: 16),
                                          label: const Text('Call',
                                              style: TextStyle(fontSize: 12)),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.green,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 8),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () {
                                          Navigator.pop(ctx);
                                          _chatWithMechanic(m);
                                        },
                                        icon: const Icon(Icons.chat, size: 16),
                                        label: const Text('Chat',
                                            style: TextStyle(fontSize: 12)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          foregroundColor: Colors.white,
                                          padding:
                                              const EdgeInsets.symmetric(vertical: 8),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } catch (e) {
      debugPrint('Error searching mechanics: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  // Load nearby mechanics and show on map
  Future<void> _loadNearbyMechanics() async {
    setState(() => _isLoadingMechanics = true);

    try {
      final location = await LocationService().getCurrentLocation();
      if (location.latitude == null || location.longitude == null) {
        setState(() => _isLoadingMechanics = false);
        return;
      }

      final mechanicsData = await ServiceRequestService().getNearbyMechanics(
        latitude: location.latitude!,
        longitude: location.longitude!,
        radiusKm: 30.0,
      );

      final mechanics =
          mechanicsData.map((data) => data['user'] as app_models.User).toList();

      // Create markers for mechanics
      final Set<Marker> markers = {};

      for (var mechanic in mechanics) {
        if (mechanic.location != null) {
          final latRaw = mechanic.location!['lat'] ?? mechanic.location!['latitude'];
          final lngRaw = mechanic.location!['lng'] ?? mechanic.location!['longitude'];
          final lat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
          final lng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

          if (lat != null && lng != null && (lat != 0.0 || lng != 0.0)) {
            markers.add(
              Marker(
                markerId: MarkerId('mechanic_${mechanic.id}'),
                position: LatLng(lat, lng),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  BitmapDescriptor.hueOrange, // Orange marker for mechanics
                ),
                infoWindow: InfoWindow(
                  title: mechanic.shopName?.isNotEmpty == true
                      ? mechanic.shopName!
                      : (mechanic.name.isNotEmpty ? mechanic.name : 'Mechanic'),
                  snippet: mechanic.phone.isNotEmpty ? 'Phone: ${mechanic.phone}' : 'Tap for details',
                ),
                onTap: () => _showMechanicDetails(mechanic),
              ),
            );
          }
        }
      }

      setState(() {
        _nearbyMechanics = mechanics;
        _markers = markers;
        _isLoadingMechanics = false;
      });
    } catch (e) {
      debugPrint('Error loading mechanics: $e');
      setState(() => _isLoadingMechanics = false);
    }
  }

  // Show mechanic details bottom sheet
  void _showMechanicDetails(app_models.User mechanic) {
    setState(() => _selectedMechanic = mechanic);

    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: isDarkMode ? AppColors.darkCard : Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(20),
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: Colors.grey[400],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Profile section
              Row(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      mechanic.name.isNotEmpty
                          ? mechanic.name[0].toUpperCase()
                          : 'M',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mechanic.name,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : Colors.black,
                          ),
                        ),
                        if (mechanic.shopName != null)
                          Text(
                            mechanic.shopName!,
                            style: TextStyle(
                              fontSize: 16,
                              color: isDarkMode
                                  ? Colors.white70
                                  : Colors.grey[600],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.star,
                                color: Colors.amber, size: 20),
                            const SizedBox(width: 4),
                            Text(
                              '${mechanic.rating?.toStringAsFixed(1) ?? '0.0'} (${mechanic.totalReviews ?? 0} reviews)',
                              style: TextStyle(
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Skills/Services
              if (mechanic.skills != null && mechanic.skills!.isNotEmpty) ...[
                Text(
                  'Services Offered',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...mechanic.skills!
                        .map((skill) => Chip(
                              label: Text(skill),
                              backgroundColor: AppColors.lightBackground,
                              labelStyle:
                                  const TextStyle(color: AppColors.primary),
                            ))
                        .toList(),
                    // Add cargo badge if offered
                    if (mechanic.offersCargo == true)
                      Chip(
                        avatar: const Icon(Icons.local_shipping,
                            size: 18, color: Colors.white),
                        label: const Text('Cargo Service'),
                        backgroundColor: Colors.orange,
                        labelStyle: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
              ],

              // Experience
              if (mechanic.experience != null) ...[
                _buildInfoRow(
                  Icons.work,
                  'Experience',
                  '${mechanic.experience} years',
                  isDarkMode,
                ),
                const SizedBox(height: 12),
              ],

              // Bio / About
              if (mechanic.bio != null && mechanic.bio!.isNotEmpty) ...[
                _buildInfoRow(
                  Icons.notes,
                  'About / Bio',
                  mechanic.bio!,
                  isDarkMode,
                ),
                const SizedBox(height: 12),
              ],

              // Address
              if (mechanic.address != null) ...[
                _buildInfoRow(
                  Icons.location_on,
                  'Address',
                  mechanic.address!,
                  isDarkMode,
                ),
                const SizedBox(height: 12),
              ],

              // Phone
              _buildInfoRow(
                Icons.phone,
                'Phone',
                mechanic.phone,
                isDarkMode,
              ),

              const SizedBox(height: 24),

              // Action Buttons
              Row(
                children: [
                  // Call Button
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _callMechanic(mechanic.phone),
                      icon: const Icon(Icons.phone),
                      label: const Text('Call'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Chat Button
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _chatWithMechanic(mechanic),
                      icon: const Icon(Icons.chat),
                      label: const Text('Chat'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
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

              const SizedBox(height: 12),

              // Request Service Button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            const ClientRequestServiceScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.build),
                  label: const Text('Request Service'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // View Full Profile
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          MechanicProfileScreen(mechanic: mechanic),
                    ),
                  );
                },
                child: const Text('View Full Profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(
      IconData icon, String label, String value, bool isDarkMode) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: isDarkMode ? Colors.white60 : Colors.grey[600],
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  color: isDarkMode ? Colors.white : Colors.black,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _callMechanic(String phoneNumber) async {
    final cleanNumber = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final url = Uri.parse('tel:$cleanNumber');

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Cannot make phone call')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _chatWithMechanic(app_models.User mechanic) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final clientId = authProvider.firebaseUser?.uid;

      if (clientId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please log in first')),
        );
        return;
      }

      // Create or get existing chat
      final chatService = ChatService();
      final chatId = await chatService.createChat(
        clientId: clientId,
        mechanicId: mechanic.id,
      );

      if (mounted) {
        Navigator.pop(context); // Close bottom sheet
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ClientChatScreen(chatId: chatId),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error starting chat: $e')),
        );
      }
    }
  }

  Future<void> _checkProfileRequirements() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    var profile = authProvider.userProfile;
    if (profile == null) {
      profile = await authProvider.fetchUserProfile();
    }
    if (profile == null) return;

    final phone = profile['phone'] as String?;
    if (phone == null || phone.trim().isEmpty) {
      _showMandatoryPhoneDialog();
    }
  }

  void _showMandatoryPhoneDialog() {
    final phoneController = TextEditingController();
    String? errorMessage;
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Phone Number Required'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'To continue using MechaLine, a valid phone number is required for your account.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone),
                ),
              ),
              if (isLoading) ...[
                const SizedBox(height: 12),
                const CircularProgressIndicator(),
              ] else if (errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  errorMessage!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ]
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: isLoading ? null : () async {
                final phoneVal = phoneController.text.trim();
                if (phoneVal.isEmpty) {
                  setState(() => errorMessage = 'Phone number is required');
                  return;
                }
                setState(() {
                  isLoading = true;
                  errorMessage = null;
                });
                final authProvider = context.read<AuthProvider>();
                try {
                  await authProvider.updateProfile({'phone': phoneVal});
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  setState(() {
                    isLoading = false;
                    errorMessage = e.toString();
                  });
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
  void _showServiceRequestsSelector(BuildContext context, String clientId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final isDarkMode = Theme.of(context).brightness == Brightness.dark;
        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Select Service Request',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : Colors.black,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close,
                        color: isDarkMode ? Colors.white70 : Colors.black87),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('serviceRequests')
                      .where('client_id', isEqualTo: clientId)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                      return const Center(
                        child: Text('No service requests found'),
                      );
                    }

                    // Sort from most recent to oldest
                    final docs = snapshot.data!.docs.toList();
                    docs.sort((a, b) {
                      final aData = a.data() as Map<String, dynamic>;
                      final bData = b.data() as Map<String, dynamic>;
                      final aTime = aData['created_at'] as Timestamp?;
                      final bTime = bData['created_at'] as Timestamp?;
                      if (aTime == null || bTime == null) return 0;
                      return bTime.compareTo(aTime);
                    });

                    return ListView.separated(
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        final data = doc.data() as Map<String, dynamic>;
                        final title = data['problem_description'] ??
                            'Service Request';
                        final status = data['status'] ?? 'pending';
                        final createdAt =
                            (data['created_at'] as Timestamp?)?.toDate();
                        final dateStr = createdAt != null
                            ? DateFormat('MMM dd, yyyy • hh:mm a')
                                .format(createdAt)
                            : '';

                        return Card(
                          elevation: 2,
                          color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            title: Text(
                              title,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDarkMode ? Colors.white : Colors.black,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text(
                                  dateStr,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDarkMode
                                        ? Colors.white70
                                        : Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: status == 'pending'
                                        ? Colors.orange[100]
                                        : (status == 'accepted' ||
                                                status == 'in_progress'
                                            ? Colors.blue[100]
                                            : Colors.green[100]),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    status.toUpperCase().replaceAll('_', ' '),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: status == 'pending'
                                          ? Colors.orange[900]
                                          : (status == 'accepted' ||
                                                  status == 'in_progress'
                                              ? Colors.blue[900]
                                              : Colors.green[900]),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            trailing: Icon(Icons.chevron_right,
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.black54),
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() {
                                _currentIndex = 0;
                                _hasActiveRequest = true;
                              });
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Dark mode map style
  static const String _darkMapStyle = '''
  [
    {"elementType": "geometry","stylers":[{"color":"#212121"}]},
    {"elementType": "labels.icon","stylers":[{"visibility":"off"}]},
    {"elementType": "labels.text.fill","stylers":[{"color":"#757575"}]},
    {"elementType": "labels.text.stroke","stylers":[{"color":"#212121"}]},
    {"featureType": "road","elementType": "geometry.fill","stylers":[{"color":"#2c2c2c"}]},
    {"featureType": "water","elementType": "geometry","stylers":[{"color":"#000000"}]}
  ]
  ''';
}
