import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/client/client_chat_screen.dart';
import 'package:mechaline/screens/client/client_request_service_screen.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/services/review_service.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/models/review.dart';
import 'package:mechaline/utils/constants.dart';

class WorkshopDetailsScreen extends StatefulWidget {
  final app_models.User? workshop;

  const WorkshopDetailsScreen({super.key, this.workshop});

  @override
  State<WorkshopDetailsScreen> createState() => _WorkshopDetailsScreenState();
}

class _WorkshopDetailsScreenState extends State<WorkshopDetailsScreen> {
  int _selectedTabIndex = 0; // 0: About, 1: Services, 2: Gallery, 3: Reviews
  final Set<String> _selectedServices = {};

  final List<String> _regularServices = [
    'Engine Diagnostics',
    'Oil Change & Filter Replacement',
    'Car Wash & Detailing',
    'AC Repair & Service',
    'Battery Replacement',
    'Tyre Repair & Replacement',
    'Wheel Alignment & Balancing',
  ];

  final List<String> _mechanicalServices = [
    'Suspension Repair',
    'Electrical System Repair',
    'Car Inspection',
    'Towing Service',
    'Jump Start Service',
  ];

  late final Future<List<Review>> _reviews = widget.workshop == null
      ? Future.value(const [])
      : ReviewService().getMechanicReviews(widget.workshop!.id);

  late final Future<List<Map<String, dynamic>>> _prices = widget.workshop == null
      ? Future.value(const [])
      : db
          .from('profiles')
          .select('price_list')
          .eq('id', widget.workshop!.id)
          .maybeSingle()
          .then((r) => [
                for (final e in (r?['price_list'] as List?) ?? const [])
                  Map<String, dynamic>.from(e as Map)
              ]);

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inDays >= 30) return '${d.inDays ~/ 30}mo ago';
    if (d.inDays > 0) return '${d.inDays}d ago';
    if (d.inHours > 0) return '${d.inHours}h ago';
    return '${d.inMinutes}m ago';
  }

  final List<String> _galleryImages = [
    'https://images.unsplash.com/photo-1617814076367-b759c7d7e738?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1486006920555-c77dce18193b?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1517524008697-84bbe3c3fd98?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1503376780353-7e6692767b70?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1580273916550-e323be2ae537?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1619642751034-765dfdf7c58e?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1530046339160-ce3e530c7d2f?q=80&w=600&auto=format&fit=crop',
    'https://images.unsplash.com/photo-1625047509168-a7026f36de04?q=80&w=600&auto=format&fit=crop',
  ];

  Future<void> _handleChatNow() async {
    if (widget.workshop == null) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.uid;

    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to chat with workshop')),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    try {
      final chatId = await ChatService().createChat(
        clientId: uid,
        mechanicId: widget.workshop!.id,
      );

      if (mounted) {
        Navigator.of(context).pop();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ClientChatScreen(chatId: chatId),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _handleCall() async {
    final phone = widget.workshop?.phone;
    if (phone != null && phone.isNotEmpty) {
      final url = Uri.parse('tel:$phone');
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Phone number not available')),
      );
    }
  }

  Future<void> _handleDirections() async {
    final loc = widget.workshop?.location;
    final latRaw = loc?['lat'] ?? loc?['latitude'];
    final lngRaw = loc?['lng'] ?? loc?['longitude'];
    final lat = latRaw != null ? double.tryParse(latRaw.toString()) : null;
    final lng = lngRaw != null ? double.tryParse(lngRaw.toString()) : null;

    if (lat != null && lng != null) {
      final url = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
      );
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
        return;
      }
    }

    final addr = widget.workshop?.address;
    if (addr != null && addr.isNotEmpty) {
      final query = Uri.encodeComponent(addr);
      final url =
          Uri.parse('https://www.google.com/maps/search/?api=1&query=$query');
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
        return;
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Workshop location is not available')),
      );
    }
  }

  void _navigateToBooking() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClientRequestServiceScreen(
          targetMechanic: widget.workshop,
          preselectedServices: _selectedServices.toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    final shopName = widget.workshop?.shopName?.isNotEmpty == true
        ? widget.workshop!.shopName!
        : (widget.workshop?.name.isNotEmpty == true
            ? widget.workshop!.name
            : 'Auto Spot');
    final shopAddress = widget.workshop?.address?.isNotEmpty == true
        ? widget.workshop!.address!
        : 'Johar Town, Lahore';
    final coverImage = widget.workshop?.profileImage;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text('Workshop Details'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.more_vert),
            onPressed: () {},
          ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Workshop Hero Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Cover image banner (Jumper cable image matching mockup)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          height: 180,
                          width: double.infinity,
                          child: coverImage != null && coverImage.isNotEmpty
                              ? Image.network(
                                  coverImage,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _buildDefaultBanner(),
                                )
                              : _buildDefaultBanner(),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Title row with Chat Now & Phone icon
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shopName,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: isDarkMode ? Colors.white : Colors.black87,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: _handleDirections,
                                  borderRadius: BorderRadius.circular(4),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.location_on,
                                          size: 14, color: Colors.redAccent),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          shopAddress,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: isDarkMode
                                                ? Colors.white70
                                                : Colors.grey[700],
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Chat Now Dark Pill Button
                          InkWell(
                            onTap: _handleChatNow,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E1E1E),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.chat_bubble_outline,
                                      color: Colors.white, size: 14),
                                  SizedBox(width: 6),
                                  Text(
                                    'Chat Now',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),

                          // Directions Navigation Circle Button
                          InkWell(
                            onTap: _handleDirections,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.primary.withValues(alpha: 0.1),
                                border: Border.all(color: AppColors.primary),
                              ),
                              child: const Icon(Icons.navigation_rounded,
                                  size: 18, color: AppColors.primary),
                            ),
                          ),
                          const SizedBox(width: 6),

                          // Phone Call Circle Button
                          InkWell(
                            onTap: _handleCall,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.grey[400]!),
                              ),
                              child: const Icon(Icons.phone_outlined,
                                  size: 18, color: Colors.black87),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Rating & Distance Row
                      Row(
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            widget.workshop?.rating != null && widget.workshop!.rating! > 0
                                ? widget.workshop!.rating!.toStringAsFixed(1)
                                : '4.7',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '|  1 km away',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDarkMode ? Colors.white70 : Colors.grey[700],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'open  9:00 AM - 8:00PM (Mon-Fri)',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDarkMode ? Colors.white60 : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),

                // 4 Sub-Tabs Bar: [About] [Services] [Gallery] [Reviews]
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildPillTab('About', 0, isDarkMode),
                      _buildPillTab('Services', 1, isDarkMode),
                      _buildPillTab('Gallery', 2, isDarkMode),
                      _buildPillTab('Reviews', 3, isDarkMode),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Tab View Body
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _buildActiveTabBody(isDarkMode, shopName),
                ),
              ],
            ),
          ),

          // Floating Bottom Sticky "Book Service" Pill Button (Shown on Services, Gallery, Reviews, About)
          Positioned(
            bottom: 16,
            left: 20,
            right: 20,
            child: Container(
              height: 54,
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF1E1E1E),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _navigateToBooking,
                  borderRadius: BorderRadius.circular(28),
                  child: Center(
                    child: Text(
                      _selectedServices.isNotEmpty
                          ? 'Book Service (${_selectedServices.length} Selected)'
                          : 'Book Service',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultBanner() {
    return Container(
      color: const Color(0xFF2C3E50),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(
            'https://images.unsplash.com/photo-1617814076367-b759c7d7e738?q=80&w=800&auto=format&fit=crop',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const Center(
              child: Icon(Icons.build_circle_rounded, color: Colors.white70, size: 64),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillTab(String label, int index, bool isDarkMode) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedTabIndex = index),
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF1E1E1E)
              : (isDarkMode ? Colors.white12 : const Color(0xFFEFEFEF)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected
                ? Colors.white
                : (isDarkMode ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildActiveTabBody(bool isDarkMode, String shopName) {
    switch (_selectedTabIndex) {
      case 0:
        return _buildAboutContent(isDarkMode, shopName);
      case 1:
        return _buildServicesContent(isDarkMode);
      case 2:
        return _buildGalleryContent(isDarkMode);
      case 3:
        return _buildReviewsContent(isDarkMode);
      default:
        return _buildAboutContent(isDarkMode, shopName);
    }
  }

  // 1. Workshop About Content (Matching Mockup 1:1)
  Widget _buildAboutContent(bool isDarkMode, String shopName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'About $shopName',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$shopName is a trusted car service platform that connects vehicle owners with skilled mechanics and reliable automotive services in one place. Whether it\'s routine maintenance, emergency roadside assistance, oil changes, battery replacement, tyre services, or vehicle inspections, $shopName makes it easy to find and book the right service.',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: isDarkMode ? Colors.white70 : const Color(0xFF666666),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Our goal is to provide a fast, transparent, and convenient experience by helping customers compare services, view ratings and reviews, track bookings, and receive quality support from verified professionals. With a focus on reliability, affordability, and customer satisfaction, $shopName helps keep your vehicle in excellent condition while saving you time and effort.',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: isDarkMode ? Colors.white70 : const Color(0xFF666666),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Opening Hours',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '9:00 AM - 8:00PM (Mon-Fri)',
          style: TextStyle(
            fontSize: 13,
            color: isDarkMode ? Colors.white70 : const Color(0xFF666666),
          ),
        ),
      ],
    );
  }

  // 2. Workshop Services Content (Matching Mockup 1:1)
  Widget _buildServicesContent(bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _prices,
          builder: (context, snap) {
            final prices = snap.data ?? const [];
            if (prices.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Prices',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : Colors.black87,
                    )),
                const SizedBox(height: 8),
                for (final p in prices)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(
                        child: Text('${p['service']}',
                            style: TextStyle(
                                fontSize: 13,
                                color: isDarkMode
                                    ? Colors.white
                                    : const Color(0xFF444444))),
                      ),
                      Text('from Rs ${(p['price'] as num).round()}',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDarkMode ? Colors.white : Colors.black87)),
                    ]),
                  ),
                const SizedBox(height: 20),
              ],
            );
          },
        ),
        Text(
          'Regular Maintenance',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        ..._regularServices.map((service) => _buildServiceCheckboxTile(service, isDarkMode)),
        const SizedBox(height: 20),
        Text(
          'Mechanical Repair',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        ..._mechanicalServices.map((service) => _buildServiceCheckboxTile(service, isDarkMode)),
      ],
    );
  }

  Widget _buildServiceCheckboxTile(String serviceName, bool isDarkMode) {
    final isSelected = _selectedServices.contains(serviceName);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: () {
          setState(() {
            if (isSelected) {
              _selectedServices.remove(serviceName);
            } else {
              _selectedServices.add(serviceName);
            }
          });
        },
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: isSelected,
                activeColor: const Color(0xFF1E1E1E),
                checkColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                onChanged: (val) {
                  setState(() {
                    if (val == true) {
                      _selectedServices.add(serviceName);
                    } else {
                      _selectedServices.remove(serviceName);
                    }
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                serviceName,
                style: TextStyle(
                  fontSize: 13,
                  color: isDarkMode ? Colors.white : const Color(0xFF444444),
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 3. Workshop Gallery Content (Matching Mockup 1:1)
  Widget _buildGalleryContent(bool isDarkMode) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.0,
      ),
      itemCount: _galleryImages.length,
      itemBuilder: (context, index) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            _galleryImages[index],
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: isDarkMode ? Colors.white12 : Colors.grey[300],
              child: const Icon(Icons.build, color: Colors.grey),
            ),
          ),
        );
      },
    );
  }

  // 4. Workshop Reviews Content (Matching Mockup 1:1)
  Widget _buildReviewsContent(bool isDarkMode) {
    return FutureBuilder<List<Review>>(
      future: _reviews,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          );
        }
        final reviews = snap.data ?? const <Review>[];
        if (reviews.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(snap.hasError ? 'Could not load reviews' : 'No reviews yet',
                  style: TextStyle(color: isDarkMode ? Colors.white60 : Colors.black45)),
            ),
          );
        }
        return _reviewList(reviews, isDarkMode);
      },
    );
  }

  Widget _reviewList(List<Review> reviews, bool isDarkMode) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: reviews.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final r = reviews[index];
        final name = r.clientName.isNotEmpty ? r.clientName : 'Customer';
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDarkMode ? AppColors.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDarkMode ? AppColors.darkBorder : const Color(0xFFEEEEEE),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: const Color(0xFF1E1E1E),
                        child: Text(
                          name[0].toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: isDarkMode ? Colors.white : Colors.black87,
                            ),
                          ),
                          Text(
                            _ago(r.createdAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDarkMode ? Colors.white54 : Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber, size: 15),
                      const SizedBox(width: 3),
                      Text(
                        r.rating.toStringAsFixed(1),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isDarkMode ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                r.comment.isNotEmpty ? r.comment : 'No comment',
                style: TextStyle(
                  fontSize: 13,
                  color: isDarkMode ? Colors.white70 : const Color(0xFF555555),
                  height: 1.4,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
