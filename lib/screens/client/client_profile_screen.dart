import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/screens/client/client_payment_history_screen.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

class ClientProfileScreen extends StatefulWidget {
  const ClientProfileScreen({super.key});

  @override
  State<ClientProfileScreen> createState() => _ClientProfileScreenState();
}

class _ClientProfileScreenState extends State<ClientProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _vehicleMakeController = TextEditingController();
  final _vehicleModelController = TextEditingController();
  final _vehicleYearController = TextEditingController();
  bool _notificationsEnabled = true;
  LatLng? _pickedLocation;
  final LocationService _locationService = LocationService();
  File? _profileImage;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _vehicleMakeController.dispose();
    _vehicleModelController.dispose();
    _vehicleYearController.dispose();
    super.dispose();
  }

  void _loadProfileData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Refresh profile from Firestore
    await authProvider.refreshUserProfile();

    if (authProvider.userProfile != null) {
      final profile = authProvider.userProfile!;
      setState(() {
        if (profile['name'] != null)
          _nameController.text = profile['name'].toString();
        if (profile['phone'] != null)
          _phoneController.text = profile['phone'].toString();
        if (profile['address'] != null)
          _addressController.text = profile['address'].toString();
        if (profile['vehicle_make'] != null)
          _vehicleMakeController.text = profile['vehicle_make'].toString();
        if (profile['vehicle_model'] != null)
          _vehicleModelController.text = profile['vehicle_model'].toString();
        if (profile['vehicle_year'] != null)
          _vehicleYearController.text = profile['vehicle_year'].toString();
        if (profile['notifications_enabled'] != null)
          _notificationsEnabled = profile['notifications_enabled'] == true;

        final locMap = profile['location'];
        if (locMap is Map<String, dynamic> &&
            locMap['lat'] != null &&
            locMap['lng'] != null) {
          final lat = double.tryParse(locMap['lat'].toString()) ?? 0.0;
          final lng = double.tryParse(locMap['lng'].toString()) ?? 0.0;
          if (lat != 0.0 || lng != 0.0) {
            _pickedLocation = LatLng(lat, lng);
          }
        }
      });
    }
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final pickedFile =
        await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (pickedFile != null) {
      setState(() {
        _profileImage = File(pickedFile.path);
      });
    }
  }

  Future<void> _useCurrentLocation() async {
    try {
      final locData = await _locationService.getCurrentLocation();
      final lat = locData.latitude!;
      final lng = locData.longitude!;
      final address = await _locationService.getAddressFromCoordinates(
          latitude: lat, longitude: lng);
      setState(() {
        _pickedLocation = LatLng(lat, lng);
        _addressController.text = address;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Unable to fetch location: $e')));
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    try {
      final updates = <String, dynamic>{
        if (_nameController.text.isNotEmpty)
          'name': _nameController.text.trim(),
        if (_phoneController.text.isNotEmpty)
          'phone': _phoneController.text.trim(),
        if (_addressController.text.isNotEmpty)
          'address': _addressController.text.trim(),
        if (_vehicleMakeController.text.isNotEmpty)
          'vehicle_make': _vehicleMakeController.text.trim(),
        if (_vehicleModelController.text.isNotEmpty)
          'vehicle_model': _vehicleModelController.text.trim(),
        if (_vehicleYearController.text.isNotEmpty)
          'vehicle_year': _vehicleYearController.text.trim(),
        if (_pickedLocation != null)
          'location': {
            'lat': _pickedLocation!.latitude,
            'lng': _pickedLocation!.longitude
          },
        'user_type': 'client',
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await authProvider.updateProfile(updates);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile updated successfully!'),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;

    final profile = authProvider.userProfile;
    final displayName = profile?['name']?.toString() ??
        authProvider.firebaseUser?.displayName ??
        'Client';
    final displayEmail = authProvider.firebaseUser?.email ?? '';
    final uid = authProvider.firebaseUser?.uid;

    return Scaffold(
      backgroundColor: isDarkMode ? const Color(0xFF1A1A1A) : Colors.grey[50],
      body: SingleChildScrollView(
        child: Column(
          children: [
            // 1. MODERN HEADER WITH GRADIENT
            Stack(
              children: [
                Container(
                  height: 250,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, Color(0xFF8B0000)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
                SafeArea(
                  child: Center(
                    child: Column(
                      children: [
                        const SizedBox(height: 10),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            _pickImage();
                          },
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 50,
                                backgroundColor: Colors.white24,
                                child: CircleAvatar(
                                  radius: 46,
                                  backgroundColor: Colors.white,
                                  backgroundImage: _profileImage != null
                                      ? FileImage(_profileImage!)
                                      : null,
                                  child: _profileImage == null
                                      ? Text(
                                          displayName.isNotEmpty
                                              ? displayName[0].toUpperCase()
                                              : 'C',
                                          style: TextStyle(
                                            fontSize: 40,
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          displayName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          displayEmail,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // 2. QUICK STATS CARD
            Transform.translate(
              offset: const Offset(0, -30),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 25),
                decoration: BoxDecoration(
                  color: isDarkMode ? const Color(0xFF2A2A2A) : Colors.white,
                  borderRadius: BorderRadius.circular(25),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: uid == null
                    ? const Center(child: Text('Not logged in'))
                    : StreamBuilder<Map<String, dynamic>>(
                        stream: _getClientStats(uid),
                        builder: (context, snapshot) {
                          final stats = snapshot.data ??
                              {
                                'completed': 0,
                                'active': 0,
                                'totalSpent': 0.0,
                              };

                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    _showActiveRequestsDialog(
                                        context, isDarkMode);
                                  },
                                  child: _buildStatItem(
                                    Icons.pending_actions,
                                    stats['active'].toString(),
                                    'Active',
                                    isDarkMode,
                                  ),
                                ),
                              ),
                              _buildDivider(isDarkMode),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    _showSpendingBreakdownDialog(
                                        context, isDarkMode);
                                  },
                                  child: _buildStatItem(
                                    Icons.account_balance_wallet_outlined,
                                    'Rs ${stats['totalSpent'].toStringAsFixed(0)}',
                                    'Total Spent',
                                    isDarkMode,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ),

            const SizedBox(height: 20),

            // 3. ACCOUNT SETTINGS SECTION
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Account Settings',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
            _buildActionCard(
              [
                _buildModernTile(
                  Icons.person_outline,
                  'Edit Profile',
                  'Name, Phone, Email',
                  isDarkMode,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _showEditDialog(context, isDarkMode);
                  },
                ),
                _buildModernTile(
                  Icons.location_on_outlined,
                  'My Addresses',
                  'Update your location',
                  isDarkMode,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _showLocationDialog(context, isDarkMode);
                  },
                ),
                _buildModernTile(
                  Icons.payment,
                  'Payment History',
                  'View your payments',
                  isDarkMode,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            const ClientPaymentHistoryScreen(),
                      ),
                    );
                  },
                ),
              ],
              isDarkMode,
            ),

            // 4. PREFERENCES SECTION
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Preferences',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
            _buildActionCard(
              [
                _buildModernTile(
                  Icons.notifications_none,
                  'Notifications',
                  _notificationsEnabled ? 'Enabled' : 'Disabled',
                  isDarkMode,
                  trailing: Switch(
                    value: _notificationsEnabled,
                    activeThumbColor: AppColors.success,
                    onChanged: (value) {
                      setState(() => _notificationsEnabled = value);
                      _saveProfile();
                    },
                  ),
                ),
                _buildModernTile(
                  Icons.dark_mode,
                  'Theme',
                  isDarkMode ? 'Dark mode' : 'Light mode',
                  isDarkMode,
                  trailing: Switch(
                    value: isDarkMode,
                    activeThumbColor: AppColors.success,
                    onChanged: (value) => themeProvider.toggleTheme(),
                  ),
                ),
                _buildModernTile(
                  Icons.help_outline,
                  'Help & Support',
                  'FAQs, Contact us',
                  isDarkMode,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _showHelpSupport();
                  },
                ),
              ],
              isDarkMode,
            ),

            const SizedBox(height: 20),

            // 5. LOGOUT BUTTON
            Padding(
              padding: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  onPressed: () async {
                    HapticFeedback.lightImpact();
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: Colors.white,
                        title: const Text('Logout'),
                        content: const Text('Are you sure you want to logout?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.error,
                            ),
                            child: const Text('Logout'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true && mounted) {
                      await authProvider.logout();
                      if (mounted) {
                        Navigator.of(context).pushNamedAndRemoveUntil(
                          AppRoutes.login,
                          (route) => false,
                        );
                      }
                    }
                  },
                  child: const Text(
                    'Logout',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // MODERN UI HELPER WIDGETS
  Widget _buildStatItem(
    IconData icon,
    String value,
    String label,
    bool isDarkMode,
  ) {
    return Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 28),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: isDarkMode ? Colors.white : Colors.black,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: isDarkMode ? Colors.grey[400] : Colors.grey,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildDivider(bool isDarkMode) =>
      Container(height: 30, width: 1, color: Colors.grey[300]);

  Widget _buildActionCard(List<Widget> children, bool isDarkMode) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2A2A2A) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDarkMode ? Colors.grey[700]! : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildModernTile(
    IconData icon,
    String title,
    String sub,
    bool isDarkMode, {
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.primary, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: isDarkMode ? Colors.white : Colors.black,
        ),
      ),
      subtitle: Text(
        sub,
        style: TextStyle(
          fontSize: 12,
          color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
        ),
      ),
      trailing: trailing ?? Icon(Icons.chevron_right, color: Colors.grey[400]),
      onTap: onTap,
    );
  }

  void _showEditDialog(BuildContext context, bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _phoneController,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  prefixIcon: const Icon(Icons.phone),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _saveProfile();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showLocationDialog(BuildContext context, bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Update Location'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _addressController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Address',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(Icons.location_on),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _useCurrentLocation();
              },
              icon: const Icon(Icons.my_location),
              label: const Text('Use Current Location'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _saveProfile();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Stream<Map<String, dynamic>> _getClientStats(String clientId) {
    return FirebaseFirestore.instance
        .collection('serviceRequests')
        .where('client_id', isEqualTo: clientId)
        .snapshots()
        .asyncMap((snapshot) async {
      int completed = 0;
      int active = 0;
      double calculatedSpent = 0.0;

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final status = data['status'];

        if (status == 'completed') {
          completed++;
          final finalCost = data['final_cost'];
          if (finalCost != null) {
            calculatedSpent += double.tryParse(finalCost.toString()) ?? 0.0;
          }
        } else if (status == 'pending' ||
            status == 'accepted' ||
            status == 'in_progress') {
          active++;
        }
      }

      // Get total spent from user profile (primary source)
      double totalSpent = 0.0;
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(clientId)
            .get();
        if (userDoc.exists) {
          totalSpent = double.tryParse(
                  userDoc.data()?['total_spent']?.toString() ?? '0') ??
              0.0;
        }

        // If total_spent is 0 or not set, use calculated value
        if (totalSpent == 0.0 && calculatedSpent > 0.0) {
          totalSpent = calculatedSpent;
        }
      } catch (e) {
        print('Error fetching user total spent: $e');
        totalSpent = calculatedSpent;
      }

      return {
        'completed': completed,
        'active': active,
        'totalSpent': totalSpent,
        'calculatedSpent': calculatedSpent,
      };
    });
  }

  void _showHelpSupport() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDarkMode ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Help & Support',
          style: TextStyle(
            color: isDarkMode ? Colors.white : Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Need Help?',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'We\'re here to assist you!',
                      style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _buildContactTile(
                icon: Icons.email_rounded,
                title: 'Email Support',
                subtitle: 'mechalineofficalal@gmail.com',
                isDarkMode: isDarkMode,
              ),
              const SizedBox(height: 12),
              _buildContactTile(
                icon: Icons.phone_rounded,
                title: 'Phone Support',
                subtitle: '+92 370 4062926',
                isDarkMode: isDarkMode,
              ),
              const SizedBox(height: 12),
              _buildContactTile(
                icon: Icons.access_time_rounded,
                title: 'Support Hours',
                subtitle: 'Mon-Fri: 9AM - 6PM EST',
                isDarkMode: isDarkMode,
              ),
              const SizedBox(height: 20),
              Text(
                'FAQs',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              _buildFAQItem('How do I request a service?', isDarkMode),
              _buildFAQItem('How do I cancel a request?', isDarkMode),
              _buildFAQItem('Payment and pricing information', isDarkMode),
              _buildFAQItem('How to rate a mechanic', isDarkMode),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  'Visit our website for more details.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.primary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
            child: Text(
              'Close',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isDarkMode,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2A2A2A) : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDarkMode ? Colors.white10 : Colors.grey[200]!,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFAQItem(String text, bool isDarkMode) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: isDarkMode ? Colors.white70 : Colors.black54,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSpendingBreakdownDialog(BuildContext context, bool isDarkMode) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;

    if (uid == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDarkMode ? const Color(0xFF2A2A2A) : Colors.white,
        title: Text(
          'Spending Breakdown',
          style: TextStyle(
            color: isDarkMode ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: StreamBuilder<Map<String, dynamic>>(
          stream: _getSpendingBreakdown(uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final breakdown = snapshot.data ??
                {
                  'today': 0.0,
                  'yesterday': 0.0,
                  'lastWeek': 0.0,
                  'lastMonth': 0.0,
                };

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildSpendingRow(
                    'Today',
                    'Rs ${breakdown['today'].toStringAsFixed(2)}',
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Yesterday',
                    'Rs ${breakdown['yesterday'].toStringAsFixed(2)}',
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Last 7 Days',
                    'Rs ${breakdown['lastWeek'].toStringAsFixed(2)}',
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Last 30 Days',
                    'Rs ${breakdown['lastMonth'].toStringAsFixed(2)}',
                    isDarkMode,
                  ),
                ],
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const ClientPaymentHistoryScreen(),
                ),
              );
            },
            icon: const Icon(Icons.receipt_long, size: 18),
            label: const Text('View Details'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  void _showActiveRequestsDialog(BuildContext context, bool isDarkMode) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.firebaseUser?.uid;

    if (uid == null) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDarkMode ? const Color(0xFF2A2A2A) : Colors.white,
        title: Text(
          'Active Requests',
          style: TextStyle(
            color: isDarkMode ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('serviceRequests')
              .where('client_id', isEqualTo: uid)
              .where('status',
                  whereIn: ['pending', 'accepted', 'in_progress']).snapshots(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.data?.docs.isEmpty ?? true) {
              return Text(
                'No active requests',
                style: TextStyle(
                  color: isDarkMode ? Colors.grey[400] : Colors.grey,
                ),
              );
            }

            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: snapshot.data!.docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final docId = doc.id;
                  final status = data['status'] ?? 'pending';
                  final serviceType = data['service_type'] ?? 'Service';
                  final mechanicName =
                      data['mechanic_name'] ?? 'Pending Assignment';

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDarkMode ? Colors.grey[800] : Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.primary.withOpacity(0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            serviceType,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isDarkMode ? Colors.white : Colors.black,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mechanic: $mechanicName',
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  isDarkMode ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      _getStatusColor(status).withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  status.replaceAll('_', ' ').toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: _getStatusColor(status),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (status != 'in_progress')
                                TextButton.icon(
                                  onPressed: () {
                                    Navigator.pop(context);
                                    _confirmCancelRequest(docId, serviceType);
                                  },
                                  icon: const Icon(Icons.close, size: 16),
                                  label: const Text('Cancel'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 30),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildSpendingRow(String label, String amount, bool isDarkMode) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDarkMode ? Colors.grey[400] : Colors.grey[700],
            fontSize: 14,
          ),
        ),
        Text(
          amount,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isDarkMode ? Colors.white : Colors.black,
          ),
        ),
      ],
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'accepted':
        return AppColors.primary;
      case 'in_progress':
        return Colors.blue;
      case 'completed':
        return AppColors.success;
      default:
        return Colors.grey;
    }
  }

  Stream<Map<String, dynamic>> _getSpendingBreakdown(String clientId) {
    return FirebaseFirestore.instance
        .collection('serviceRequests')
        .where('client_id', isEqualTo: clientId)
        .where('status', isEqualTo: 'completed')
        .snapshots()
        .asyncMap((snapshot) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final sevenDaysAgo = today.subtract(const Duration(days: 7));
      final thirtyDaysAgo = today.subtract(const Duration(days: 30));

      double todaySpent = 0;
      double yesterdaySpent = 0;
      double lastWeekSpent = 0;
      double lastMonthSpent = 0;

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final amount = data['total_cost'] is String
            ? double.tryParse(data['total_cost'] as String) ?? 0.0
            : (data['total_cost'] as num?)?.toDouble() ?? 0.0;

        final completedAt = data['completed_at'] as Timestamp?;
        if (completedAt != null) {
          final completedDate = DateTime(
            completedAt.toDate().year,
            completedAt.toDate().month,
            completedAt.toDate().day,
          );

          if (completedDate == today) {
            todaySpent += amount;
            lastWeekSpent += amount;
            lastMonthSpent += amount;
          } else if (completedDate == yesterday) {
            yesterdaySpent += amount;
            lastWeekSpent += amount;
            lastMonthSpent += amount;
          } else if (completedDate.isAfter(sevenDaysAgo) &&
              completedDate.isBefore(today)) {
            lastWeekSpent += amount;
            lastMonthSpent += amount;
          } else if (completedDate.isAfter(thirtyDaysAgo) &&
              completedDate.isBefore(today)) {
            lastMonthSpent += amount;
          }
        }
      }

      return {
        'today': todaySpent,
        'yesterday': yesterdaySpent,
        'lastWeek': lastWeekSpent,
        'lastMonth': lastMonthSpent,
      };
    });
  }

  void _confirmCancelRequest(String requestId, String serviceType) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel Request'),
        content: Text(
          'Are you sure you want to cancel this $serviceType request? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep Request'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _cancelServiceRequest(requestId);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Cancel Request'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelServiceRequest(String requestId) async {
    try {
      await FirebaseFirestore.instance
          .collection('serviceRequests')
          .doc(requestId)
          .update({
        'status': 'cancelled',
        'cancelled_at': FieldValue.serverTimestamp(),
        'cancelled_by': 'client',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Request cancelled successfully'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to cancel request: $e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}
