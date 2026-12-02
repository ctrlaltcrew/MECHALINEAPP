import 'package:flutter/material.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/screens/client/workshop_details_screen.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/location_off_banner.dart';

class ClientBookingsScreen extends StatefulWidget {
  const ClientBookingsScreen({super.key});

  @override
  State<ClientBookingsScreen> createState() => _ClientBookingsScreenState();
}

class _ClientBookingsScreenState extends State<ClientBookingsScreen> {
  List<Map<String, dynamic>> _nearbyMechanics = [];
  bool _isLoading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadMechanics();
  }

  Future<void> _loadMechanics() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final loc = await LocationService().getCurrentLocation(orSaved: true);
      final data = await ServiceRequestService()
          .getNearbyMechanics(latitude: loc.latitude!, longitude: loc.longitude!)
          .timeout(const Duration(seconds: 15));
      if (mounted) setState(() => _nearbyMechanics = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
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
                        Icons.refresh,
                        color: isDarkMode ? Colors.white70 : const Color(0xFF1E1E1E),
                      ),
                      onPressed: _loadMechanics,
                      tooltip: 'Refresh',
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 3. Mechanics List
                const LocationOffBanner(),
                if (_isLoading && _nearbyMechanics.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: CircularProgressIndicator(color: AppColors.primary),
                    ),
                  )
                else if (_error != null && _nearbyMechanics.isEmpty)
                  LoadError(_error, onRetry: _loadMechanics)
                else if (_nearbyMechanics.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Text('No mechanics near you yet'),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _nearbyMechanics.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 16),
                    itemBuilder: (context, index) {
                      final entry = _nearbyMechanics[index];
                      final mechanic = entry['user'] as app_models.User;
                      final meters = entry['distanceMeters'] as double;

                      return _buildMechanicCard(
                        context: context,
                        isDarkMode: isDarkMode,
                        mechanic: mechanic,
                        shopName: mechanic.shopName?.isNotEmpty == true
                            ? mechanic.shopName!
                            : (mechanic.name.isNotEmpty ? mechanic.name : 'Workshop'),
                        location: mechanic.address?.isNotEmpty == true
                            ? mechanic.address!
                            : 'No address given',
                        rating: ratingLabel(entry['rating'] as double),
                        travel: '${distanceLabel(meters)} · ${etaLabel(meters)}',
                        services: (mechanic.skills != null && mechanic.skills!.isNotEmpty)
                            ? mechanic.skills!.take(3).join(', ')
                            : '',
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

  Widget _buildMechanicCard({
    required BuildContext context,
    required bool isDarkMode,
    required app_models.User mechanic,
    required String shopName,
    required String location,
    required String rating,
    required String travel,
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
                        ? Image(
                            image: photo(imageUrl),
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
                    flex: 2,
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
                          travel,
                          style: TextStyle(
                            fontSize: 14,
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
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => WorkshopDetailsScreen(workshop: mechanic),
                    ),
                  );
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
