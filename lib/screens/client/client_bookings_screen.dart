import 'package:flutter/material.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/screens/client/workshop_details_screen.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/utils/constants.dart';

class ClientBookingsScreen extends StatefulWidget {
  const ClientBookingsScreen({super.key});

  @override
  State<ClientBookingsScreen> createState() => _ClientBookingsScreenState();
}

class _ClientBookingsScreenState extends State<ClientBookingsScreen> {
  List<Map<String, dynamic>> _nearbyMechanics = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadMechanics();
  }

  Future<void> _loadMechanics() async {
    setState(() => _isLoading = true);
    try {
      final loc = await LocationService().getCurrentLocation();
      if (loc.latitude != null && loc.longitude != null) {
        final data = await ServiceRequestService().getNearbyMechanics(
          latitude: loc.latitude!,
          longitude: loc.longitude!,
          radiusKm: 30.0,
        );
        if (mounted) {
          setState(() {
            _nearbyMechanics = data;
          });
        }
      }
    } catch (e) {
      debugPrint('Bookings mechanics load error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadMechanics,
          color: AppColors.primary,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),

                // 1. Centered Hero Header Text
                Center(
                  child: Column(
                    children: [
                      Text(
                        'Book mechanic in just\none click',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: isDarkMode ? Colors.white : const Color(0xFF181818),
                          height: 1.2,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mechanic is one click far from you lets connect\nwith professional mechanics',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: isDarkMode ? Colors.white60 : const Color(0xFF666666),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // 2. Section Header: "Near by mechanics" + Filter Icon
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Near by mechanics',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.tune,
                        color: isDarkMode ? Colors.white70 : const Color(0xFF1E1E1E),
                      ),
                      onPressed: _loadMechanics,
                      tooltip: 'Filter mechanics',
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 3. Mechanics List
                if (_isLoading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  )
                else if (_nearbyMechanics.isEmpty)
                  _buildDefaultMechanicsList(isDarkMode)
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _nearbyMechanics.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final entry = _nearbyMechanics[index];
                      final mechanic = entry['user'] as app_models.User;
                      final distanceMeters = entry['distanceMeters'] as double?;
                      final distanceKm = distanceMeters != null
                          ? (distanceMeters / 1000.0).toStringAsFixed(1)
                          : '1.0';

                      final rawRating = entry['rating'] as double? ?? mechanic.rating ?? 4.7;
                      final ratingStr = rawRating > 0 ? rawRating.toStringAsFixed(1) : '4.7';

                      return _buildMechanicCard(
                        context: context,
                        isDarkMode: isDarkMode,
                        mechanic: mechanic,
                        shopName: mechanic.shopName?.isNotEmpty == true
                            ? mechanic.shopName!
                            : (mechanic.name.isNotEmpty ? mechanic.name : 'Auto Spot'),
                        location: mechanic.address?.isNotEmpty == true
                            ? mechanic.address!
                            : 'Johar Town, Lahore',
                        rating: ratingStr,
                        eta: '${(double.tryParse(distanceKm) ?? 1.0 * 10).round() + 10} min',
                        distance: '$distanceKm km away',
                        services: (mechanic.skills != null && mechanic.skills!.isNotEmpty)
                            ? mechanic.skills!.take(3).join(', ')
                            : 'General Repair, Diagnostics, Oil Change',
                        imageUrl: mechanic.profileImage,
                        isOnline: mechanic.isOnline,
                      );
                    },
                  ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDefaultMechanicsList(bool isDarkMode) {
    return Column(
      children: [
        _buildMechanicCard(
          context: context,
          isDarkMode: isDarkMode,
          shopName: 'Auto Spot',
          location: 'Johar Town, Lahore',
          rating: '4.7',
          eta: '20 min',
          distance: '1 km away',
          services: 'General Repair, Diagnostics, Oil Change',
          isOnline: true,
        ),
        const SizedBox(height: 16),
        _buildMechanicCard(
          context: context,
          isDarkMode: isDarkMode,
          shopName: 'Auto Spot',
          location: 'Johar Town, Lahore',
          rating: '4.7',
          eta: '20 min',
          distance: '1.5 km away',
          services: 'General Repair, Diagnostics, Oil Change',
          isOnline: true,
        ),
        const SizedBox(height: 16),
        _buildMechanicCard(
          context: context,
          isDarkMode: isDarkMode,
          shopName: 'Auto Spot',
          location: 'Johar Town, Lahore',
          rating: '4.7',
          eta: '20 min',
          distance: '2.5 km away',
          services: 'General Repair, Diagnostics, Oil Change',
          isOnline: true,
        ),
      ],
    );
  }

  Widget _buildMechanicCard({
    required BuildContext context,
    required bool isDarkMode,
    app_models.User? mechanic,
    required String shopName,
    required String location,
    required String rating,
    required String eta,
    required String distance,
    required String services,
    String? imageUrl,
    bool isOnline = true,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Image Thumbnail + Details + Online Tag
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 65,
                    height: 65,
                    color: isDarkMode ? Colors.grey[800] : const Color(0xFF1C2833),
                    child: imageUrl != null && imageUrl.isNotEmpty
                        ? Image.network(
                            imageUrl,
                            width: 65,
                            height: 65,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _buildPlaceholderImage(),
                          )
                        : _buildPlaceholderImage(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        services,
                        style: TextStyle(
                          fontSize: 10,
                          color: isDarkMode ? Colors.white60 : Colors.grey[500],
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        shopName,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: isDarkMode ? Colors.white : const Color(0xFF1A1A1A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            size: 14,
                            color: Colors.red,
                          ),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(
                              location,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDarkMode ? Colors.white70 : const Color(0xFF555555),
                                fontWeight: FontWeight.w500,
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
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDarkMode ? Colors.white12 : const Color(0xFF1E1E1E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isOnline ? 'online' : 'offline',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 14),

            // Middle Stats Row
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isDarkMode ? Colors.white12 : const Color(0xFFEEEEEE),
                    width: 1,
                  ),
                  bottom: BorderSide(
                    color: isDarkMode ? Colors.white12 : const Color(0xFFEEEEEE),
                    width: 1,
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
                          size: 20,
                          color: isDarkMode ? Colors.white70 : const Color(0xFF1E1E1E),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          eta,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 20,
                    color: isDarkMode ? Colors.white12 : const Color(0xFFDDDDDD),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.star,
                          size: 20,
                          color: Colors.amber,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          rating,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            // Bottom CTA Button ("See Details")
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  if (mechanic != null) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WorkshopDetailsScreen(workshop: mechanic),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Viewing workshop details...')),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDarkMode ? const Color(0xFF3A3A3C) : const Color(0xFF1E1E1E),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                  ),
                ),
                child: const Text(
                  'See Details',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholderImage() {
    return Container(
      color: const Color(0xFF1C2833),
      child: const Center(
        child: Icon(
          Icons.car_repair_rounded,
          color: Colors.white70,
          size: 34,
        ),
      ),
    );
  }
}
