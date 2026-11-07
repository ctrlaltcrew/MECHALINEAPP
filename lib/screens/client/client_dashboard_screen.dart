import 'dart:async';
import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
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
import 'package:mechaline/screens/client/workshop_details_screen.dart';
import 'package:mechaline/screens/client/client_bookings_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_profile_screen.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/client_bottom_nav.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/services/location_service.dart';

class _RouteInfo {
  final List<LatLng> points;
  final double distanceKm;
  final int durationMinutes;

  _RouteInfo({
    required this.points,
    required this.distanceKm,
    required this.durationMinutes,
  });
}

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

  // Persistent user location
  LatLng? _userLocation;
  bool _isLoadingLocation = true;

  // Mechanic discovery & street routing
  List<app_models.User> _nearbyMechanics = [];
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  BitmapDescriptor? _wrenchIcon;
  bool _isRoutingLoading = false;
  bool _isLoadingMechanics = false;
  app_models.User? _selectedMechanic;
  double? _routeDistanceKm;
  int? _routeDurationMin;
  final ScrollController _horizontalExploreScrollController = ScrollController();
  Timer? _mechanicsRefreshTimer;

  @override
  void dispose() {
    _mechanicsRefreshTimer?.cancel();
    _horizontalExploreScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;
    final userType = await authProvider.getUserType();

    try {
      final loc = await LocationService().getCurrentLocation();
      if (loc.latitude != null && loc.longitude != null) {
        _userLocation = LatLng(loc.latitude!, loc.longitude!);
      }
    } catch (e) {
      debugPrint('Error getting initial location: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }

    if (uid != null && userType != null) {
      final activeRequests = await ServiceRequestService().getActiveRequests();
      setState(() {
        _hasActiveRequest = activeRequests.isNotEmpty;
        // ✅ Just assign the first ServiceRequest object
        _activeRequest =
            activeRequests.isNotEmpty ? activeRequests.first : null;
      });

      // Load mechanics on map, then keep positions/online status fresh
      _loadNearbyMechanics();
      _mechanicsRefreshTimer ??= Timer.periodic(
          const Duration(seconds: 30), (_) => _loadNearbyMechanics());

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
        appBar: (_currentIndex == 0 ||
                _currentIndex == 1 ||
                _currentIndex == 2 ||
                _currentIndex == 3 ||
                _currentIndex == 4)
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                title: Text(
                  _getAppBarTitle(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                actions: [
                  IconButton(
                    icon: Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode),
                    onPressed: () => themeProvider.toggleTheme(),
                  ),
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
        return 'Home';
      case 1:
        return 'Explore Mechanics';
      case 2:
        return 'My Bookings';
      case 3:
        return 'My Chats';
      case 4:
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
                            'Back to Dashboard',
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
            : _buildDashboardHomeView();
      case 1:
        return _buildMapView();
      case 2:
        return const ClientBookingsScreen();
      case 3:
        return const ClientChatsListScreen();
      case 4:
        return const ClientProfileScreen();
      default:
        return const Center(child: Text('Page not found'));
    }
  }

  Widget _buildDashboardHomeView() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bgColor =
        isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7);

    return Container(
      color: bgColor,
      child: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadNearbyMechanics,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header Row: Avatar, Greeting, Dollar Sign Corner, Bell Corner
                _buildTopHeader(context, isDarkMode),

                const SizedBox(height: 24),

                // 2. Large Bold Headline Hero Section
                Text(
                  'Find Trusted\nMechanics\nNear You',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                    letterSpacing: -0.8,
                    color: isDarkMode ? Colors.white : const Color(0xFF181818),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Get fast, reliable car repair and maintenance services from verified mechanics in your area.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color:
                        isDarkMode ? Colors.white70 : const Color(0xFF666666),
                  ),
                ),

                const SizedBox(height: 20),

                // 3. Search Bar
                Container(
                  decoration: BoxDecoration(
                    color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black
                            .withValues(alpha: isDarkMode ? 0.2 : 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _searchNearbyMechanics,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.only(
                            left: 16, right: 6, top: 6, bottom: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Find mechanics near me',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: isDarkMode
                                      ? Colors.white60
                                      : const Color(0xFF9E9E9E),
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? Colors.white12
                                    : const Color(0xFF1E1E1E),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.search,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // 4. Service Category Cards Horizontal Scroll
                SizedBox(
                  height: 160,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    children: [
                      _buildServiceCard(
                        icon: Icons.battery_charging_full,
                        title: 'Battery\nReplacement',
                        subtitle: 'Replace battery with top mechanics',
                        isDarkMode: isDarkMode,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const ClientRequestServiceScreen(),
                            ),
                          );
                        },
                      ),
                      _buildServiceCard(
                        icon: Icons.minor_crash,
                        title: 'Engine\nReplacement',
                        subtitle: 'Repair your engine with senior mechanics',
                        isDarkMode: isDarkMode,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const ClientRequestServiceScreen(),
                            ),
                          );
                        },
                      ),
                      _buildServiceCard(
                        icon: Icons.build,
                        title: 'Full Car\nService',
                        subtitle: 'Replace battery with top mechanics',
                        isDarkMode: isDarkMode,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const ClientRequestServiceScreen(),
                            ),
                          );
                        },
                      ),
                      _buildServiceCard(
                        icon: Icons.local_shipping,
                        title: 'Cargo &\nTowing',
                        subtitle: 'Reliable towing & heavy assistance',
                        isDarkMode: isDarkMode,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  const ClientRequestServiceScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // 5. Big Red "Request a Mechanic" CTA Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ClientRequestServiceScreen(),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Request a Mechanic',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // 6. "Near by mechanics" Header Row & Map Preview
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Near by mechanics',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode
                                ? Colors.white
                                : const Color(0xFF1E1E1E),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_nearbyMechanics.isNotEmpty ? _nearbyMechanics.length : 8} mechanics found near you',
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                isDarkMode ? Colors.white60 : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.tune,
                        color: isDarkMode
                            ? Colors.white70
                            : const Color(0xFF1E1E1E),
                      ),
                      onPressed: _searchNearbyMechanics,
                      tooltip: 'Filter mechanics',
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Map Card Container
                Container(
                  height: 240,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Stack(
                      children: [
                        _buildInteractiveMapWidget(isDarkMode),
                        Positioned(
                          bottom: 12,
                          right: 12,
                          child: FloatingActionButton.small(
                            heroTag: 'map_refresh_btn',
                            onPressed: _loadNearbyMechanics,
                            backgroundColor: AppColors.primary,
                            child: _isLoadingMechanics
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.refresh,
                                    color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader(BuildContext context, bool isDarkMode) {
    final themeProvider = Provider.of<ThemeProvider>(context, listen: false);

    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        final uid = authProvider.firebaseUser?.uid;

        return FutureBuilder<Map<String, dynamic>?>(
          future: authProvider.getUserProfile().catchError((e) {
            debugPrint('Error getting user profile: $e');
            return null;
          }),
          builder: (context, snapshot) {
            final fullName = snapshot.data?['name'] ??
                authProvider.firebaseUser?.displayName ??
                'John';
            final firstName = fullName.trim().isNotEmpty
                ? fullName.trim().split(' ').first
                : 'User';
            final profileImg = snapshot.data?['profileImage'] ??
                snapshot.data?['avatar'] as String?;

            return Row(
              children: [
                // Avatar
                GestureDetector(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const ClientProfileScreen(),
                      ),
                    );
                  },
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        isDarkMode ? Colors.grey[800] : const Color(0xFF1E1E1E),
                    backgroundImage:
                        profileImg != null && profileImg.isNotEmpty
                            ? NetworkImage(profileImg)
                            : null,
                    child: profileImg == null || profileImg.isEmpty
                        ? Text(
                            firstName.isNotEmpty
                                ? firstName[0].toUpperCase()
                                : 'U',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                // Greeting text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Hey! $firstName',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDarkMode
                              ? Colors.white
                              : const Color(0xFF1A1A1A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ready to book a mechanic',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDarkMode
                              ? Colors.white60
                              : const Color(0xFF757575),
                        ),
                      ),
                    ],
                  ),
                ),
                // Top Right Action Buttons: Dollar Sign Corner & Bell Corner
                if (uid != null)
                  StreamBuilder<QuerySnapshot>(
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
                          int activeRequestCount = 0;

                          if (requestSnapshot.hasData) {
                            final docs = requestSnapshot.data!.docs;
                            final clientRequestIds =
                                docs.map((d) => d.id).toSet();

                            activeRequestCount = docs.where((d) {
                              final st =
                                  (d.data() as Map<String, dynamic>)['status'];
                              return st == 'pending' ||
                                  st == 'accepted' ||
                                  st == 'in_progress';
                            }).length;

                            if (fareSnapshot.hasData) {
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
                          }

                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Dollar Sign Corner Button (Active Requests & Fares)
                              _buildCircularHeaderButton(
                                icon: Icons.attach_money,
                                badgeText: hasPendingFareReview
                                    ? '!'
                                    : (activeRequestCount > 0
                                        ? '$activeRequestCount'
                                        : null),
                                badgeColor: hasPendingFareReview
                                    ? Colors.red
                                    : Colors.green,
                                isDarkMode: isDarkMode,
                                tooltip: 'Active Requests & Fares',
                                onTap: () => _showServiceRequestsSelector(
                                    context, uid),
                              ),
                              const SizedBox(width: 8),
                              // Bell Icon Corner Button (Notifications / Active Request Alert)
                              _buildCircularHeaderButton(
                                icon: Icons.notifications_none_outlined,
                                badgeText: _hasActiveRequest ? '1' : null,
                                badgeColor: AppColors.primary,
                                isDarkMode: isDarkMode,
                                tooltip: 'Notifications',
                                onTap: () {
                                  if (_hasActiveRequest) {
                                    setState(() {
                                      _currentIndex = 0;
                                    });
                                  } else {
                                    _showServiceRequestsSelector(context, uid);
                                  }
                                },
                              ),
                              const SizedBox(width: 4),
                              // Theme Toggle Button
                              IconButton(
                                icon: Icon(
                                  isDarkMode
                                      ? Icons.light_mode
                                      : Icons.dark_mode,
                                  size: 20,
                                  color: isDarkMode
                                      ? Colors.white70
                                      : Colors.black87,
                                ),
                                onPressed: () => themeProvider.toggleTheme(),
                                tooltip: 'Toggle theme',
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCircularHeaderButton({
    required IconData icon,
    required bool isDarkMode,
    required VoidCallback onTap,
    String? badgeText,
    Color badgeColor = Colors.red,
    String? tooltip,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isDarkMode
                ? const Color(0xFF2C2C2E)
                : const Color(0xFFEFEFEF),
            shape: BoxShape.circle,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                icon,
                size: 22,
                color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
              ),
              if (badgeText != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    constraints:
                        const BoxConstraints(minWidth: 14, minHeight: 14),
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      badgeText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildServiceCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    required bool isDarkMode,
  }) {
    return Container(
      width: 170,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        isDarkMode ? Colors.white10 : const Color(0xFFF4F4F4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    size: 28,
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        height: 1.15,
                        color: isDarkMode ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDarkMode ? Colors.white60 : Colors.grey[600],
                        height: 1.25,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInteractiveMapWidget(bool isDarkMode) {
    if (_isLoadingLocation && _userLocation == null) {
      return Container(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.grey[100],
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    final target = _userLocation ??
        const LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude);

    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: target,
        zoom: 13,
      ),
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapType: MapType.normal,
      markers: _markers,
      onMapCreated: (controller) {
        _mapController = controller;
        if (isDarkMode) {
          controller.setMapStyle(_darkMapStyle);
        }
      },
    );
  }

  Future<BitmapDescriptor> _createWrenchMarkerIcon() async {
    final pictureRecorder = ui.PictureRecorder();
    final canvas = Canvas(pictureRecorder);
    const size = 64.0;
    const center = Offset(32.0, 32.0);
    const radius = 24.0;

    // Dark circle background matching mockup (#1E1E1E)
    final bgPaint = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    // Crisp white border stroke around circle
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(center, radius, borderPaint);

    // White Wrench Icon inside canvas
    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr);
    textPainter.text = TextSpan(
      text: String.fromCharCode(Icons.build_rounded.codePoint),
      style: TextStyle(
        fontSize: 26,
        fontFamily: Icons.build_rounded.fontFamily,
        package: Icons.build_rounded.fontPackage,
        color: Colors.white,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2, center.dy - textPainter.height / 2),
    );

    final img = await pictureRecorder.endRecording().toImage(64, 64);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  List<app_models.User> _getFallbackDemoMechanics(double lat, double lng) {
    return [
      app_models.User(
        id: 'demo_shop_1',
        name: 'Auto Mach shop',
        email: 'automach@example.com',
        userType: 'mechanic',
        shopName: 'Auto Mach shop',
        address: 'Johar Town, Lahore',
        rating: 4.7,
        phone: '+923001234567',
        isOnline: true,
        profileImage:
            'https://images.unsplash.com/photo-1486006920555-c77dce18193b?q=80&w=600&auto=format&fit=crop',
        location: {'lat': lat + 0.0120, 'lng': lng - 0.0100},
        skills: ['General Repair', 'Diagnostics', 'Engine Repair'],
      ),
      app_models.User(
        id: 'demo_shop_2',
        name: 'Al Makkah Autos',
        email: 'almakkah@example.com',
        userType: 'mechanic',
        shopName: 'Al Makkah Autos',
        address: 'Gulberg H-3, Lahore',
        rating: 4.8,
        phone: '+923007654321',
        isOnline: true,
        profileImage:
            'https://images.unsplash.com/photo-1617814076367-b759c7d7e738?q=80&w=600&auto=format&fit=crop',
        location: {'lat': lat - 0.0110, 'lng': lng + 0.0140},
        skills: ['Auto Electrician', 'Battery Replacement', 'AC Repair'],
      ),
      app_models.User(
        id: 'demo_shop_3',
        name: 'Auto Spot',
        email: 'autospot@example.com',
        userType: 'mechanic',
        shopName: 'Auto Spot',
        address: 'Johar Town, Lahore',
        rating: 4.7,
        phone: '+923009876543',
        isOnline: true,
        profileImage:
            'https://images.unsplash.com/photo-1517524008697-84bbe3c3fd98?q=80&w=600&auto=format&fit=crop',
        location: {'lat': lat + 0.0180, 'lng': lng + 0.0120},
        skills: ['Oil Change', 'Tune-up', 'Wheel Alignment'],
      ),
      app_models.User(
        id: 'demo_shop_4',
        name: 'Lahore Auto Care',
        email: 'lahoreautocare@example.com',
        userType: 'mechanic',
        shopName: 'Lahore Auto Care',
        address: 'Anarkali, Lahore',
        rating: 4.9,
        phone: '+923005551212',
        isOnline: true,
        profileImage:
            'https://images.unsplash.com/photo-1503376780353-7e6692767b70?q=80&w=600&auto=format&fit=crop',
        location: {'lat': lat - 0.0150, 'lng': lng - 0.0130},
        skills: ['Suspension', 'Brake Repair', 'Car Wash'],
      ),
      app_models.User(
        id: 'demo_shop_5',
        name: 'Pak Mechanic Workshop',
        email: 'pakmechanic@example.com',
        userType: 'mechanic',
        shopName: 'Pak Mechanic Workshop',
        address: 'Mall Rd, Lahore',
        rating: 4.6,
        phone: '+923004443322',
        isOnline: true,
        profileImage:
            'https://images.unsplash.com/photo-1580273916550-e323be2ae537?q=80&w=600&auto=format&fit=crop',
        location: {'lat': lat + 0.0070, 'lng': lng - 0.0220},
        skills: ['Engine Overhaul', 'Transmission', 'Car Inspection'],
      ),
    ];
  }

  Future<_RouteInfo> _fetchStreetRoute(LatLng start, LatLng dest) async {
    try {
      final url = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${start.longitude},${start.latitude};'
        '${dest.longitude},${dest.latitude}'
        '?overview=full&geometries=geojson',
      );
      final response = await http.get(
        url,
        headers: {'User-Agent': 'MechalineApp/1.0 (Mobile App)'},
      ).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final route = routes[0] as Map<String, dynamic>;
          final double distanceMeters =
              (route['distance'] as num?)?.toDouble() ?? 0.0;
          final double durationSeconds =
              (route['duration'] as num?)?.toDouble() ?? 0.0;

          final geometry = route['geometry'] as Map<String, dynamic>?;
          final coords = geometry?['coordinates'] as List?;
          if (coords != null && coords.isNotEmpty) {
            final points = coords.map((c) {
              final lng = (c[0] as num).toDouble();
              final lat = (c[1] as num).toDouble();
              return LatLng(lat, lng);
            }).toList();

            return _RouteInfo(
              points: points,
              distanceKm: distanceMeters / 1000.0,
              durationMinutes: (durationSeconds / 60.0).round(),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('OSRM Routing error: $e');
    }

    // Fallback if offline / rate limited
    final distMeters = LocationService().calculateDistance(start, dest);
    final distKm = distMeters / 1000.0;
    final durationMins = math.max(1, (distKm / 30.0 * 60.0).round());

    return _RouteInfo(
      points: [start, dest],
      distanceKm: distKm,
      durationMinutes: durationMins,
    );
  }

  Future<void> _selectShopMechanic(app_models.User mechanic) async {
    setState(() {
      _selectedMechanic = mechanic;
      _isRoutingLoading = true;
      _routeDistanceKm = null;
      _routeDurationMin = null;
    });

    final cardIndex = _nearbyMechanics.indexWhere((m) => m.id == mechanic.id);
    if (cardIndex != -1 && _horizontalExploreScrollController.hasClients) {
      _horizontalExploreScrollController.animateTo(
        cardIndex * 284.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }

    LatLng userPos = _userLocation ??
        const LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude);
    try {
      final loc = await LocationService().getCurrentLocation();
      if (loc.latitude != null && loc.longitude != null) {
        userPos = LatLng(loc.latitude!, loc.longitude!);
        _userLocation = userPos;
      }
    } catch (_) {}

    final latRaw = mechanic.location?['lat'] ?? mechanic.location?['latitude'];
    final lngRaw = mechanic.location?['lng'] ?? mechanic.location?['longitude'];
    final mechanicLat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
    final mechanicLng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

    if (mechanicLat != null && mechanicLng != null) {
      final shopPos = LatLng(mechanicLat, mechanicLng);
      final routeInfo = await _fetchStreetRoute(userPos, shopPos);

      // Dual-layer Google Maps driving polylines (contrast border + vibrant driving blue)
      final borderPolyline = Polyline(
        polylineId: PolylineId('route_border_${mechanic.id}'),
        points: routeInfo.points,
        color: const Color(0xFF0D47A1),
        width: 8,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );

      final mainPolyline = Polyline(
        polylineId: PolylineId('route_main_${mechanic.id}'),
        points: routeInfo.points,
        color: const Color(0xFF1A73E8),
        width: 5,
        jointType: JointType.round,
        startCap: Cap.roundCap,
        endCap: Cap.roundCap,
      );

      if (mounted) {
        setState(() {
          _polylines = {borderPolyline, mainPolyline};
          _routeDistanceKm = routeInfo.distanceKm;
          _routeDurationMin = routeInfo.durationMinutes;
          _isRoutingLoading = false;
        });

        if (_mapController != null && routeInfo.points.isNotEmpty) {
          final minLat = math.min(userPos.latitude, shopPos.latitude);
          final maxLat = math.max(userPos.latitude, shopPos.latitude);
          final minLng = math.min(userPos.longitude, shopPos.longitude);
          final maxLng = math.max(userPos.longitude, shopPos.longitude);

          final bounds = LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          );
          _mapController!.animateCamera(
            CameraUpdate.newLatLngBounds(bounds, 80.0),
          );
        }
      }
    } else {
      if (mounted) {
        setState(() => _isRoutingLoading = false);
      }
    }
  }

  void _handleBookNowForSelectedShop() {
    if (_selectedMechanic == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WorkshopDetailsScreen(workshop: _selectedMechanic),
      ),
    );
  }

  Widget _buildMapView() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    if (_isLoadingLocation && _userLocation == null) {
      return Container(
        color: isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7),
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    final target = _userLocation ??
        const LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude);

    return Stack(
      children: [
        // Full Screen Persistent Map View
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: target,
            zoom: 13,
          ),
          myLocationEnabled: true,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapType: MapType.normal,
          markers: _markers,
          polylines: _polylines,
          padding: const EdgeInsets.only(top: 100, bottom: 270),
          onMapCreated: (controller) {
            _mapController = controller;
            if (isDarkMode) {
              controller.setMapStyle(_darkMapStyle);
            }
          },
        ),

            // Top Search Bar Overlay
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 16,
              right: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.08),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _searchNearbyMechanics,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.only(
                          left: 16, right: 6, top: 6, bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Find mechanics near me',
                              style: TextStyle(
                                fontSize: 14,
                                color: isDarkMode
                                    ? Colors.white60
                                    : const Color(0xFF9E9E9E),
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDarkMode
                                  ? Colors.white12
                                  : const Color(0xFF1E1E1E),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.search,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Floating refresh button (top right under search)
            Positioned(
              top: MediaQuery.of(context).padding.top + 76,
              right: 16,
              child: FloatingActionButton.small(
                heroTag: 'explore_refresh_btn',
                onPressed: _loadNearbyMechanics,
                backgroundColor: AppColors.primary,
                child: _isLoadingMechanics
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.refresh, color: Colors.white, size: 18),
              ),
            ),

            // Floating Route & Shop Summary Overlay when a mechanic shop is selected
            if (_selectedMechanic != null)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isRoutingLoading)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Finding shortest street route...',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),

                    // Shop Short Summary Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color:
                            isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDarkMode ? 0.3 : 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Row 1: Back/Cancel Button + Shop Name + Location + Online Tag
                          Row(
                            children: [
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _selectedMechanic = null;
                                    _polylines.clear();
                                    _routeDistanceKm = null;
                                    _routeDurationMin = null;
                                  });
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: isDarkMode
                                        ? Colors.white12
                                        : const Color(0xFFF2F2F7),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.arrow_back,
                                    size: 18,
                                    color: isDarkMode
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedMechanic!.shopName?.isNotEmpty ==
                                              true
                                          ? _selectedMechanic!.shopName!
                                          : (_selectedMechanic!.name.isNotEmpty
                                              ? _selectedMechanic!.name
                                              : 'Auto Mech shop'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: isDarkMode
                                            ? Colors.white
                                            : const Color(0xFF1E1E1E),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        const Icon(Icons.location_on,
                                            size: 12, color: Colors.redAccent),
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: Text(
                                            _selectedMechanic!
                                                        .address?.isNotEmpty ==
                                                    true
                                                ? _selectedMechanic!.address!
                                                : 'Johar Town, Lahore',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDarkMode
                                                  ? Colors.white70
                                                  : const Color(0xFF666666),
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isDarkMode
                                      ? Colors.white12
                                      : const Color(0xFF1E1E1E),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  'Online',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          // Row 2: Shortest Route Summary Info (ETA, Rating, Street Route)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: isDarkMode
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF8F9FA),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDarkMode
                                    ? Colors.white12
                                    : const Color(0xFFEEEEEE),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.alt_route_rounded,
                                        size: 16, color: AppColors.primary),
                                    const SizedBox(width: 6),
                                    Text(
                                      _routeDistanceKm != null
                                          ? '${_routeDistanceKm!.toStringAsFixed(1)} km'
                                          : 'Shortest Route',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isDarkMode
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                    width: 1,
                                    height: 14,
                                    color: isDarkMode
                                        ? Colors.white24
                                        : Colors.grey[300]),
                                Row(
                                  children: [
                                    Icon(Icons.access_time,
                                        size: 15,
                                        color: isDarkMode
                                            ? Colors.white70
                                            : Colors.black54),
                                    const SizedBox(width: 4),
                                    Text(
                                      _routeDurationMin != null
                                          ? '$_routeDurationMin min'
                                          : 'Calculating...',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isDarkMode
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                    width: 1,
                                    height: 14,
                                    color: isDarkMode
                                        ? Colors.white24
                                        : Colors.grey[300]),
                                Row(
                                  children: [
                                    const Icon(Icons.star,
                                        size: 14, color: Colors.amber),
                                    const SizedBox(width: 4),
                                    Text(
                                      _selectedMechanic!.rating != null &&
                                              _selectedMechanic!.rating! > 0
                                          ? _selectedMechanic!.rating!
                                              .toStringAsFixed(1)
                                          : '4.7',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isDarkMode
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),

                          // Row 3: Action Buttons: [Cancel Search] & [View Profile] & [Book Now]
                          Row(
                            children: [
                              // Cancel Search Button
                              Expanded(
                                flex: 2,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _selectedMechanic = null;
                                      _polylines.clear();
                                      _routeDistanceKm = null;
                                      _routeDurationMin = null;
                                    });
                                  },
                                  icon: const Icon(Icons.close, size: 16),
                                  label: const Text(
                                    'Cancel Search',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: isDarkMode
                                        ? Colors.white70
                                        : Colors.black87,
                                    side: BorderSide(
                                      color: isDarkMode
                                          ? Colors.white24
                                          : Colors.grey[400]!,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.buttonPill),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // View Profile Button
                              Expanded(
                                flex: 2,
                                child: OutlinedButton(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => WorkshopDetailsScreen(
                                            workshop: _selectedMechanic),
                                      ),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: isDarkMode
                                        ? Colors.white
                                        : Colors.black87,
                                    side: BorderSide(
                                      color: isDarkMode
                                          ? Colors.white38
                                          : Colors.black45,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.buttonPill),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                  ),
                                  child: const Text(
                                    'View Profile',
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Book Now Dark Button
                              Expanded(
                                flex: 2,
                                child: ElevatedButton(
                                  onPressed: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => WorkshopDetailsScreen(
                                            workshop: _selectedMechanic),
                                      ),
                                    );
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF1E1E1E),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          AppRadius.buttonPill),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                  ),
                                  child: const Text(
                                    'Book Now',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else
              // Bottom Left-to-Right Scrollable Shops Listing
              Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: SizedBox(
                  height: 255,
                  child: ListView.separated(
                    controller: _horizontalExploreScrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    physics: const BouncingScrollPhysics(),
                    itemCount: _nearbyMechanics.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final mechanic = _nearbyMechanics[index];
                      final shopName = mechanic.shopName?.isNotEmpty == true
                          ? mechanic.shopName!
                          : (mechanic.name.isNotEmpty
                              ? mechanic.name
                              : 'Auto Mech shop');
                      final locationStr = mechanic.address?.isNotEmpty == true
                          ? mechanic.address!
                          : 'Johar Town, Lahore';

                      return _buildHorizontalExploreShopCard(
                        context: context,
                        isDarkMode: isDarkMode,
                        mechanic: mechanic,
                        shopName: shopName,
                        location: locationStr,
                        rating: mechanic.rating != null && mechanic.rating! > 0
                            ? mechanic.rating!.toStringAsFixed(1)
                            : '4.7',
                        eta: '${(index + 1) * 5 + 15} min',
                        distance: '${(index + 1) * 0.8} km',
                        services: (mechanic.skills != null &&
                                mechanic.skills!.isNotEmpty)
                            ? mechanic.skills!.take(2).join(', ')
                            : 'General Repair, Diagnostics',
                        phone: mechanic.phone,
                        coverImageUrl: mechanic.profileImage,
                        isOnline: mechanic.isOnline,
                      );
                    },
                  ),
                ),
              ),
          ],
        );
  }

  Widget _buildHorizontalExploreShopCard({
    required BuildContext context,
    required bool isDarkMode,
    app_models.User? mechanic,
    required String shopName,
    required String location,
    required String rating,
    required String eta,
    required String distance,
    required String services,
    String? phone,
    String? coverImageUrl,
    bool isOnline = true,
  }) {
    return Container(
      width: 265,
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkMode ? 0.25 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            if (mechanic != null) {
              _selectShopMechanic(mechanic);
            }
          },
          borderRadius: BorderRadius.circular(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Cover Banner Image
              ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                child: Container(
                  height: 90,
                  width: double.infinity,
                  color: const Color(0xFF1C2833),
                  child: coverImageUrl != null && coverImageUrl.isNotEmpty
                      ? Image.network(
                          coverImageUrl,
                          height: 90,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _buildExplorePlaceholderCover(),
                        )
                      : _buildExplorePlaceholderCover(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Online Tag & Call Icon Button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDarkMode
                                ? Colors.white12
                                : const Color(0xFF1E1E1E),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isOnline ? 'Online' : 'Offline',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (phone != null && phone.isNotEmpty)
                          InkWell(
                            onTap: () => _callMechanic(phone),
                            borderRadius: BorderRadius.circular(15),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: isDarkMode
                                    ? Colors.white12
                                    : const Color(0xFFF2F2F7),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.phone,
                                size: 13,
                                color: isDarkMode
                                    ? Colors.white70
                                    : const Color(0xFF1E1E1E),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    // Row 2: Shop Name
                    Text(
                      shopName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: isDarkMode ? Colors.white : const Color(0xFF1A1A1A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    // Row 3: Location Pin + Address
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on,
                          size: 11,
                          color: Colors.red,
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Text(
                            location,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isDarkMode
                                  ? Colors.white70
                                  : const Color(0xFF666666),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    // Row 4: Stats Row (Time & Rating)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: isDarkMode
                                ? Colors.white12
                                : const Color(0xFFEEEEEE),
                            width: 0.8,
                          ),
                          bottom: BorderSide(
                            color: isDarkMode
                                ? Colors.white12
                                : const Color(0xFFEEEEEE),
                            width: 0.8,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.access_time_outlined,
                                  size: 13,
                                  color: isDarkMode
                                      ? Colors.white70
                                      : const Color(0xFF1E1E1E),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  eta,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDarkMode
                                        ? Colors.white
                                        : const Color(0xFF1E1E1E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 12,
                            color: isDarkMode
                                ? Colors.white12
                                : const Color(0xFFDDDDDD),
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.star,
                                  size: 13,
                                  color: Colors.amber,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  rating,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: isDarkMode
                                        ? Colors.white
                                        : const Color(0xFF1E1E1E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    // Row 5: View Profile Button
                    SizedBox(
                      width: double.infinity,
                      height: 32,
                      child: ElevatedButton(
                        onPressed: () {
                          if (mechanic != null) {
                            _selectShopMechanic(mechanic);
                          } else {
                            _searchNearbyMechanics();
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDarkMode
                              ? const Color(0xFF3A3A3C)
                              : const Color(0xFF1E1E1E),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.buttonPill),
                          ),
                        ),
                        child: const Text(
                          'View Profile',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExplorePlaceholderCover() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF2C3E50), Color(0xFF1A252F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        const Center(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.build_rounded, color: Colors.white70, size: 28),
              SizedBox(width: 8),
              Icon(Icons.car_repair_rounded, color: Colors.white70, size: 36),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _searchNearbyMechanics() async {
    try {
      final location = await LocationService().getCurrentLocation();
      final lat = location.latitude ?? AppConstants.defaultLatitude;
      final lng = location.longitude ?? AppConstants.defaultLongitude;

      final mechanicsData = await ServiceRequestService().getNearbyMechanics(
        latitude: lat,
        longitude: lng,
        radiusKm: 30.0,
      );

      if (!mounted) return;

      List<app_models.User> mechanics =
          mechanicsData.map((data) => data['user'] as app_models.User).toList();

      if (mechanics.isEmpty) {
        mechanics = _getFallbackDemoMechanics(lat, lng);
      }

      // Convert to User objects and generate map markers
      final Set<Marker> markers = {};

      if (_wrenchIcon == null) {
        try {
          _wrenchIcon = await _createWrenchMarkerIcon();
        } catch (_) {}
      }

      for (var mechanic in mechanics) {
        if (mechanic.location != null) {
          final latRaw =
              mechanic.location!['lat'] ?? mechanic.location!['latitude'];
          final lngRaw =
              mechanic.location!['lng'] ?? mechanic.location!['longitude'];
          final mLat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
          final mLng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

          if (mLat != null && mLng != null && (mLat != 0.0 || mLng != 0.0)) {
            markers.add(
              Marker(
                markerId: MarkerId('mechanic_${mechanic.id}'),
                position: LatLng(mLat, mLng),
                icon: _wrenchIcon ??
                    BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueOrange,
                    ),
                infoWindow: InfoWindow(
                  title: mechanic.shopName?.isNotEmpty == true
                      ? mechanic.shopName!
                      : (mechanic.name.isNotEmpty ? mechanic.name : 'Mechanic'),
                  snippet: 'Tap to view route & details',
                  onTap: () => _selectShopMechanic(mechanic),
                ),
                onTap: () => _selectShopMechanic(mechanic),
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
                                          Navigator.of(context).push(
                                            MaterialPageRoute(
                                              builder: (_) => WorkshopDetailsScreen(workshop: m),
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.store_rounded, size: 16),
                                        label: const Text('View Shop',
                                            style: TextStyle(fontSize: 12)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primaryButton,
                                          foregroundColor: Colors.white,
                                          padding:
                                              const EdgeInsets.symmetric(vertical: 8),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(AppRadius.buttonPill),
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
    if (!mounted) return;
    // Only show the spinner on first load, not on background refreshes
    if (_nearbyMechanics.isEmpty) setState(() => _isLoadingMechanics = true);

    try {
      final location = await LocationService().getCurrentLocation();
      final lat = location.latitude ?? AppConstants.defaultLatitude;
      final lng = location.longitude ?? AppConstants.defaultLongitude;
      if (location.latitude != null && location.longitude != null) {
        _userLocation = LatLng(lat, lng);
        _isLoadingLocation = false;
      }

      final mechanicsData = await ServiceRequestService().getNearbyMechanics(
        latitude: lat,
        longitude: lng,
        radiusKm: 30.0,
      );

      List<app_models.User> mechanics =
          mechanicsData.map((data) => data['user'] as app_models.User).toList();

      if (mechanics.isEmpty) {
        mechanics = _getFallbackDemoMechanics(lat, lng);
      }

      // Create markers for mechanics
      final Set<Marker> markers = {};

      if (_wrenchIcon == null) {
        try {
          _wrenchIcon = await _createWrenchMarkerIcon();
        } catch (_) {}
      }

      for (var mechanic in mechanics) {
        if (mechanic.location != null) {
          final latRaw = mechanic.location!['lat'] ?? mechanic.location!['latitude'];
          final lngRaw = mechanic.location!['lng'] ?? mechanic.location!['longitude'];
          final mLat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
          final mLng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

          if (mLat != null && mLng != null && (mLat != 0.0 || mLng != 0.0)) {
            markers.add(
              Marker(
                markerId: MarkerId('mechanic_${mechanic.id}'),
                position: LatLng(mLat, mLng),
                icon: _wrenchIcon ??
                    BitmapDescriptor.defaultMarkerWithHue(
                      BitmapDescriptor.hueOrange,
                    ),
                infoWindow: InfoWindow(
                  title: mechanic.shopName?.isNotEmpty == true
                      ? mechanic.shopName!
                      : (mechanic.name.isNotEmpty ? mechanic.name : 'Mechanic'),
                  snippet: 'Tap to view route & details',
                  onTap: () => _selectShopMechanic(mechanic),
                ),
                onTap: () => _selectShopMechanic(mechanic),
              ),
            );
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _nearbyMechanics = mechanics;
        _markers = markers;
        _isLoadingMechanics = false;
      });
    } catch (e) {
      debugPrint('Error loading mechanics: $e');
      if (mounted) setState(() => _isLoadingMechanics = false);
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
