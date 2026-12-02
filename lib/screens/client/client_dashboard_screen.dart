import 'dart:async';
import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/services/fare_service.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/screens/client/client_profile_screen.dart';
import 'package:mechaline/screens/client/client_request_service_screen.dart';
import 'package:mechaline/screens/client/client_service_history_screen.dart';
import 'package:mechaline/screens/client/client_active_request_screen.dart';
import 'package:mechaline/screens/common/chats_list_screen.dart';
import 'package:mechaline/screens/common/chat_screen.dart';
import 'package:mechaline/screens/client/workshop_details_screen.dart';
import 'package:mechaline/screens/client/client_bookings_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_profile_screen.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/client_bottom_nav.dart';
import 'package:mechaline/widgets/location_off_banner.dart';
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

  // Persistent user location
  LatLng? _userLocation;
  bool _isLoadingLocation = true;

  // Mechanic discovery & street routing
  List<app_models.User> _nearbyMechanics = [];
  Map<String, double> _distances = {}; // mechanic id → metres
  Object? _mechanicsError;
  late final Stream<List<Map<String, dynamic>>> _requests =
      ServiceRequestService().watchRequests(clientId: currentUid ?? '');
  late final Stream<List<Map<String, dynamic>>> _fares =
      FareService().watchClientFares(currentUid ?? '');
  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};
  BitmapDescriptor? _wrenchIcon;
  bool _isRoutingLoading = false;
  bool _isLoadingMechanics = true;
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
    _loadNearbyMechanics(); // also finds the location
    _mechanicsRefreshTimer =
        Timer.periodic(const Duration(seconds: 30), (_) => _loadNearbyMechanics());
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkProfileRequirements());
    try {
      final active = await ServiceRequestService().getActiveRequests();
      if (mounted) setState(() => _hasActiveRequest = active.isNotEmpty);
    } catch (e) {
      debugPrint('Active requests not loaded: $e');
    }
  }

  void _openScreen(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _openRequestForm({String? service, bool cargo = false}) =>
      _openScreen(ClientRequestServiceScreen(
          preselectedServices: service == null ? null : [service], needsCargo: cargo));

  String get _mechanicsText {
    if (_nearbyMechanics.isNotEmpty) {
      final n = _nearbyMechanics.length;
      return '$n ${n == 1 ? 'mechanic' : 'mechanics'} found near you';
    }
    if (_isLoadingMechanics) return 'Looking for mechanics…';
    if (_mechanicsError != null) return friendlyError(_mechanicsError);
    return 'No mechanics near you yet';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) confirmExit(context);
      },
      child: Scaffold(
        body: _buildBody(),
        floatingActionButton: _currentIndex == 0 && !_hasActiveRequest
            ? FloatingActionButton.extended(
                onPressed: _openRequestForm,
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

  Widget _buildBody() {
    switch (_currentIndex) {
      case 0:
        return _hasActiveRequest
            ? Column(
                children: [
                  Container(
                    width: double.infinity,
                    color: AppColors.primary,
                    child: SafeArea(
                      bottom: false,
                      child: Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () =>
                                  setState(() => _hasActiveRequest = false),
                              icon: const Icon(Icons.arrow_back,
                                  color: Colors.white, size: 20),
                              label: const Text(
                                'Back to Dashboard',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () =>
                                  _openScreen(const ClientServiceHistoryScreen()),
                              icon: const Icon(Icons.list_alt,
                                  color: Colors.white, size: 18),
                              label: const Text(
                                'All Requests',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Colors.white, fontSize: 13),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // The bar above already leaves room for the status bar.
                  Expanded(
                      child: MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          child: const ClientActiveRequestScreen())),
                ],
              )
            : _buildDashboardHomeView();
      case 1:
        return _buildMapView();
      case 2:
        return const ClientBookingsScreen();
      case 3:
        return const ChatsListScreen();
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
            // room at the end for the floating button
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Header Row: Avatar, Greeting, Dollar Sign Corner, Bell Corner
                _buildTopHeader(context, isDarkMode),

                const SizedBox(height: 24),
                const LocationOffBanner(),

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
                        onTap: () => _openRequestForm(service: 'Battery Replacement'),
                      ),
                      _buildServiceCard(
                        icon: Icons.minor_crash,
                        title: 'Engine\nReplacement',
                        subtitle: 'Repair your engine with senior mechanics',
                        isDarkMode: isDarkMode,
                        onTap: () => _openRequestForm(service: 'Engine Replacement'),
                      ),
                      _buildServiceCard(
                        icon: Icons.build,
                        title: 'Full Car\nService',
                        subtitle: 'Complete check and tune-up',
                        isDarkMode: isDarkMode,
                        onTap: () => _openRequestForm(service: 'Full Car Service'),
                      ),
                      _buildServiceCard(
                        icon: Icons.local_shipping,
                        title: 'Cargo &\nTowing',
                        subtitle: 'Reliable towing & heavy assistance',
                        isDarkMode: isDarkMode,
                        onTap: () => _openRequestForm(service: 'Cargo & Towing', cargo: true),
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
                    onPressed: _openRequestForm,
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
                  children: [
                    Expanded(child: Column(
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
                          _mechanicsText,
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                isDarkMode ? Colors.white60 : Colors.grey[600],
                          ),
                        ),
                      ],
                    )),
                    IconButton(
                      icon: Icon(
                        Icons.tune,
                        color: isDarkMode
                            ? Colors.white70
                            : const Color(0xFF1E1E1E),
                      ),
                      onPressed: _searchNearbyMechanics,
                      tooltip: 'List mechanics',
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
        final uid = authProvider.uid;

        final profile = authProvider.userProfile;
        final fullName = '${profile?['name'] ?? authProvider.displayName ?? ''}'.trim();
        final firstName = fullName.split(' ').first;

            return Row(
              children: [
                // Avatar
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _openScreen(const ClientProfileScreen()),
                  child: Semantics(
                    label: 'My profile',
                    child: Avatar(
                        image: profile?['profile_image'], name: fullName, radius: 24),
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
                        firstName.isEmpty ? 'Hey!' : 'Hey! $firstName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _requests,
                    builder: (context, requestSnapshot) {
                      return StreamBuilder<List<Map<String, dynamic>>>(
                        stream: _fares,
                        builder: (context, fareSnapshot) {
                          bool hasPendingFareReview = false;
                          int activeRequestCount = 0;

                          if (requestSnapshot.hasData) {
                            final docs = requestSnapshot.data!;
                            final clientRequestIds =
                                docs.map((d) => d['id']).toSet();

                            activeRequestCount = docs.where((d) {
                              final st = d['status'];
                              return st == 'pending' ||
                                  activeJobStatuses.contains(st);
                            }).length;

                            if (fareSnapshot.hasData) {
                              for (final data in fareSnapshot.data!) {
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
                                onTap: () =>
                                    _openScreen(const ClientServiceHistoryScreen()),
                              ),
                              // Bell Icon Corner Button (Notifications / Active Request Alert)
                              _buildCircularHeaderButton(
                                icon: Icons.notifications_none_outlined,
                                badgeText: _hasActiveRequest ? '1' : null,
                                badgeColor: AppColors.primary,
                                isDarkMode: isDarkMode,
                                tooltip: 'Notifications',
                                onTap: () =>
                                    _openScreen(const ClientServiceHistoryScreen()),
                              ),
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
          margin: const EdgeInsets.all(4),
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
      style: isDarkMode ? _darkMapStyle : null,
      onMapCreated: (controller) => _mapController = controller,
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
      final loc = await LocationService().getCurrentLocation(orSaved: true);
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
          style: isDarkMode ? _darkMapStyle : null,
          onMapCreated: (controller) => _mapController = controller,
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
                                              : 'Workshop'),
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
                                                : 'No address given',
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
                                child: Text(
                                  _selectedMechanic!.isOnline ? 'Online' : 'Offline',
                                  style: const TextStyle(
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
                                      ratingLabel(_selectedMechanic!.rating),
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
            else if (_nearbyMechanics.isEmpty)
              Positioned(
                bottom: 24,
                left: 16,
                right: 16,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(_mechanicsText, textAlign: TextAlign.center),
                  ),
                ),
              )
            else
              // Bottom Left-to-Right Scrollable Shops Listing
              Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: SizedBox(
                  height: 235,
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
                              : 'Workshop');
                      final locationStr = mechanic.address?.isNotEmpty == true
                          ? mechanic.address!
                          : 'No address given';
                      final meters = _distances[mechanic.id];

                      return _buildHorizontalExploreShopCard(
                        context: context,
                        isDarkMode: isDarkMode,
                        mechanic: mechanic,
                        shopName: shopName,
                        location: locationStr,
                        rating: ratingLabel(mechanic.rating),
                        travel: meters == null
                            ? '-'
                            : '${distanceLabel(meters)} · ${etaLabel(meters)}',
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
    required String travel,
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
              Stack(children: [ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                child: Container(
                  height: 90,
                  width: double.infinity,
                  color: const Color(0xFF1C2833),
                  child: coverImageUrl != null && coverImageUrl.isNotEmpty
                      ? Image(
                          image: photo(coverImageUrl),
                          height: 90,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              _buildExplorePlaceholderCover(),
                        )
                      : _buildExplorePlaceholderCover(),
                ),
              ),
                if (phone != null && phone.isNotEmpty)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: IconButton(
                      tooltip: 'Call $shopName',
                      onPressed: () => callNumber(context, phone),
                      style: IconButton.styleFrom(backgroundColor: Colors.black54),
                      icon: const Icon(Icons.phone, size: 20, color: Colors.white),
                    ),
                  ),
              ]),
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
                            flex: 2,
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
                                  travel,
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
      await _loadNearbyMechanics();
      if (!mounted) return;
      if (_mechanicsError != null) {
        showError(context, _mechanicsError);
        return;
      }
      final mechanics = _nearbyMechanics;
      final markers = _markers;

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
                  if (mechanics.isEmpty) Text(_mechanicsText),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: mechanics.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final m = mechanics[index];
                        final meters = _distances[m.id];
                        final reviewCount = m.totalReviews ?? 0;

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
                                    Avatar(
                                        image: m.profileImage, name: m.name, radius: 26),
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
                                                reviewCount > 0
                                                    ? '${ratingLabel(m.rating)} ($reviewCount reviews)'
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
                                    if (meters != null)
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
                                              distanceLabel(meters),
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
                                        'Shop: ${m.shopName?.isNotEmpty == true ? m.shopName! : m.name}',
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
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: isDarkMode
                                                      ? Colors.white
                                                      : AppColors.primary,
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
                                              callNumber(context, m.phone),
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
      if (mounted) showError(context, e);
    }
  }

  // Load nearby mechanics and show on map
  Future<void> _loadNearbyMechanics() async {
    if (!mounted) return;
    try {
      final location = await LocationService().getCurrentLocation(orSaved: true);
      final lat = location.latitude!;
      final lng = location.longitude!;
      if (!mounted) return;
      if (_userLocation == null) {
        setState(() => _userLocation = LatLng(lat, lng)); // the map can show already
      } else {
        _userLocation = LatLng(lat, lng);
      }

      final mechanicsData = await ServiceRequestService().getNearbyMechanics(
        latitude: lat,
        longitude: lng,
        radiusKm: 30.0,
      );

      final mechanics =
          mechanicsData.map((data) => data['user'] as app_models.User).toList();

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
        _distances = {
          for (final d in mechanicsData)
            (d['user'] as app_models.User).id: d['distanceMeters'] as double
        };
        _mechanicsError = null;
        _markers = markers;
      });
    } catch (e) {
      debugPrint('Error loading mechanics: $e');
      _mechanicsError = e; // mechanics loaded earlier stay on screen
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingLocation = false;
          _isLoadingMechanics = false;
        });
      }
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
                  Avatar(image: mechanic.profileImage, name: mechanic.name, radius: 40),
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
                              '${ratingLabel(mechanic.rating)} (${mechanic.totalReviews ?? 0} reviews)',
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
                      onPressed: () => callNumber(context, mechanic.phone),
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

  Future<void> _chatWithMechanic(app_models.User mechanic) async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final clientId = authProvider.uid;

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
            builder: (context) => ChatScreen(chatId: chatId),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        showError(context, e);
      }
    }
  }

  Future<void> _checkProfileRequirements() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    Map<String, dynamic>? profile;
    try {
      profile = authProvider.userProfile ?? await authProvider.fetchUserProfile();
    } catch (e) {
      debugPrint('Profile not loaded: $e');
    }
    if (profile == null) return;

    if ('${profile['phone'] ?? ''}'.trim().isEmpty && mounted) {
      requirePhone(context, (phone) => authProvider.updateProfile({'phone': phone}));
    }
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
