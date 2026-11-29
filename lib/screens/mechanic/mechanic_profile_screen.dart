import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/screens/client/client_chat_screen.dart';
import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/services/payment_service.dart';
import 'package:mechaline/screens/mechanic/mechanic_earnings_screen.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mechaline/services/review_service.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

class MechanicProfileScreen extends StatefulWidget {
  final app_models.User? mechanic;

  const MechanicProfileScreen({super.key, this.mechanic});

  @override
  State<MechanicProfileScreen> createState() => _MechanicProfileScreenState();
}

class _MechanicProfileScreenState extends State<MechanicProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopController = TextEditingController();
  final _addressController = TextEditingController();
  final _bioController = TextEditingController();
  final _experienceController = TextEditingController();
  bool _isSaving = false;
  bool _isAvailable = true;
  bool _notificationsEnabled = true;
  bool _offersCargo = false;
  LatLng? _pickedLocation;
  final LocationService _locationService = LocationService();
  final PaymentService _paymentService = PaymentService();
  File? _profileImage;

  final List<String> _selectedSkills = [];
  final List<String> _availableSkills = [
    'Engine Repair',
    'Brake System',
    'Transmission',
    'Electrical',
    'Air Conditioning',
    'Suspension',
    'Oil Change',
    'Tire Service',
    'Diagnostics',
    'Body Work',
  ];

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  @override
  void dispose() {
    _shopController.dispose();
    _addressController.dispose();
    _bioController.dispose();
    _experienceController.dispose();
    super.dispose();
  }

  void _loadProfileData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Refresh profile from Firestore
    await authProvider.refreshUserProfile();

    if (widget.mechanic == null && authProvider.userProfile != null) {
      final profile = authProvider.userProfile!;
      setState(() {
        if (profile['shop_name'] != null)
          _shopController.text = profile['shop_name'].toString();
        if (profile['address'] != null)
          _addressController.text = profile['address'].toString();
        if (profile['bio'] != null)
          _bioController.text = profile['bio'].toString();
        if (profile['experience_years'] !=
            null) if (profile['experience_years'] != null)
          _experienceController.text = profile['experience_years'].toString();
        if (profile['is_available'] != null)
          _isAvailable = profile['is_available'] == true;
        if (profile['notifications_enabled'] != null)
          _notificationsEnabled = profile['notifications_enabled'] == true;
        if (profile['offers_cargo'] != null)
          _offersCargo = profile['offers_cargo'] == true;

        final locMap = profile['location'];
        if (locMap is Map<String, dynamic>) {
          final latRaw = locMap['lat'] ?? locMap['latitude'];
          final lngRaw = locMap['lng'] ?? locMap['longitude'];
          if (latRaw != null && lngRaw != null) {
            final lat = double.tryParse(latRaw.toString()) ?? 0.0;
            final lng = double.tryParse(lngRaw.toString()) ?? 0.0;
            if (lat != 0.0 || lng != 0.0) {
              _pickedLocation = LatLng(lat, lng);
            }
          }
        }

        if (profile['skills'] is List) {
          _selectedSkills.clear();
          _selectedSkills
              .addAll((profile['skills'] as List).map((e) => e.toString()));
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
    if (_formKey.currentState != null && !_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _isSaving = true);
    try {
      final updates = <String, dynamic>{
        if (_shopController.text.isNotEmpty)
          'shop_name': _shopController.text.trim(),
        if (_addressController.text.isNotEmpty)
          'address': _addressController.text.trim(),
        if (_bioController.text.isNotEmpty) 'bio': _bioController.text.trim(),
        if (_experienceController.text.isNotEmpty)
          'experience_years':
              int.tryParse(_experienceController.text.trim()) ?? 0,
        if (_pickedLocation != null)
          'location': {
            'lat': _pickedLocation!.latitude,
            'lng': _pickedLocation!.longitude,
            'latitude': _pickedLocation!.latitude,
            'longitude': _pickedLocation!.longitude,
          },
        'is_available': _isAvailable,
        'is_online': _isAvailable,
        'skills': _selectedSkills,
        'offers_cargo': _offersCargo,
        'user_type': 'mechanic',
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
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _syncTotalEarnings(String mechanicId) async {
    try {
      setState(() => _isSaving = true);

      await _paymentService.syncMechanicTotalEarnings(mechanicId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Earnings history synced successfully!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to sync: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;

    final profile = authProvider.userProfile;
    final displayMechanic = widget.mechanic;
    final displayName = displayMechanic?.name ??
        profile?['name']?.toString() ??
        authProvider.displayName ??
        'Mechanic';
    final displayEmail = displayMechanic?.email ?? authProvider.email ?? '';
    final displayPhone =
        displayMechanic?.phone ?? authProvider.phone ?? 'Not provided';

    // For viewing other mechanic's profile
    if (displayMechanic != null) {
      return _buildViewOnlyProfile(context, displayMechanic, displayName,
          displayEmail, displayPhone, isDarkMode, authProvider);
    }

    final uid = authProvider.uid;

    // Own profile - clean drawer-style layout
    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : Colors.white,
      appBar: AppBar(
        backgroundColor: isDarkMode ? AppColors.darkCard : Colors.white,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        children: [
          // User Profile Header
          Row(
            children: [
              GestureDetector(
                onTap: _pickImage,
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 35,
                      backgroundColor: AppColors.primary.withOpacity(0.1),
                      backgroundImage: _profileImage != null
                          ? FileImage(_profileImage!)
                          : null,
                      child: _profileImage == null
                          ? Text(
                              displayName.isNotEmpty
                                  ? displayName[0].toUpperCase()
                                  : 'M',
                              style: TextStyle(
                                fontSize: 32,
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: isDarkMode ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (uid != null)
                      StreamBuilder<Map<String, dynamic>>(
                        stream: _getMechanicStats(uid),
                        builder: (context, snapshot) {
                          final rating = snapshot.data?['rating'] ?? 0.0;
                          return Text(
                            '★ ${rating.toStringAsFixed(2)}',
                            style: TextStyle(
                              color: Colors.amber,
                              fontSize: 14,
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
              // Availability toggle
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _isAvailable
                      ? AppColors.success.withOpacity(0.1)
                      : Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: _isAvailable ? AppColors.success : Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isAvailable ? 'Active' : 'Offline',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _isAvailable ? AppColors.success : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 25),

          // Shop Location
          Text(
            'Shop location',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: isDarkMode ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _addressController.text.isNotEmpty
                ? _addressController.text
                : 'No address provided',
            style: TextStyle(
              color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
              fontSize: 13,
            ),
          ),

          const SizedBox(height: 8),
          Divider(color: isDarkMode ? Colors.grey[800] : Colors.grey[200]),
          const SizedBox(height: 8),

          // Stats Summary
          if (uid != null)
            StreamBuilder<Map<String, dynamic>>(
              stream: _getMechanicStats(uid),
              builder: (context, snapshot) {
                final stats = snapshot.data ??
                    {
                      'completed': 0,
                      'rating': 0.0,
                      'activeJobs': 0,
                      'todayEarnings': 0.0,
                      'totalEarnings': 0.0,
                    };
                return Row(
                  children: [
                    Expanded(
                      child: _buildStatItem(
                        '${stats['completed']}',
                        'Jobs',
                        Icons.check_circle_outline,
                        isDarkMode,
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const MechanicEarningsScreen(),
                            ),
                          );
                        },
                        child: _buildStatItem(
                          'Rs ${stats['todayEarnings'].toStringAsFixed(0)}',
                          'Today',
                          Icons.attach_money,
                          isDarkMode,
                        ),
                      ),
                    ),
                    Expanded(
                      child: _buildStatItem(
                        '${stats['activeJobs']}',
                        'Active',
                        Icons.work_outline,
                        isDarkMode,
                      ),
                    ),
                  ],
                );
              },
            ),

          const SizedBox(height: 8),
          Divider(color: isDarkMode ? Colors.grey[800] : Colors.grey[200]),
          const SizedBox(height: 8),

          // Menu Items
          _buildMenuItem(
            context,
            'Edit Profile',
            subtitle: 'Shop name, bio, experience',
            onTap: () => _showEditProfileDialog(context, isDarkMode),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Skills & Specializations',
            subtitle: '${_selectedSkills.length} skills selected',
            onTap: () => _showSkillsDialog(context, isDarkMode),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Price List',
            subtitle: 'Typical prices shown on your workshop page',
            icon: Icons.sell_outlined,
            onTap: () => _showPriceListDialog(context),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Location & Address',
            subtitle: 'Update your shop location & custom coordinates',
            icon: Icons.location_on_outlined,
            onTap: () => _showLocationDialog(context, isDarkMode),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Account Approval Status',
            subtitle: (authProvider.userProfile?['approval_status'] == 'approved')
                ? '✅ Approved — You can accept jobs'
                : '⏳ Pending Admin Review',
            icon: Icons.verified_user_outlined,
            iconColor: (authProvider.userProfile?['approval_status'] == 'approved')
                ? AppColors.success
                : AppColors.warning,
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Earnings',
            subtitle: 'View your earnings history',
            icon: Icons.account_balance_wallet_outlined,
            iconColor: AppColors.success,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const MechanicEarningsScreen(),
                ),
              );
            },
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Availability',
            subtitle: _isAvailable ? 'Currently active' : 'Currently offline',
            trailing: Switch(
              value: _isAvailable,
              activeColor: AppColors.success,
              activeTrackColor: AppColors.success.withOpacity(0.5),
              onChanged: (value) {
                setState(() => _isAvailable = value);
                _saveProfile();
              },
            ),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Cargo service',
            subtitle: _offersCargo ? 'Enabled' : 'Disabled',
            trailing: Switch(
              value: _offersCargo,
              activeColor: AppColors.success,
              activeTrackColor: AppColors.success.withOpacity(0.5),
              onChanged: (value) {
                setState(() => _offersCargo = value);
                _saveProfile();
              },
            ),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Notifications',
            subtitle: _notificationsEnabled ? 'Enabled' : 'Disabled',
            trailing: Switch(
              value: _notificationsEnabled,
              activeColor: AppColors.success,
              activeTrackColor: AppColors.success.withOpacity(0.5),
              onChanged: (value) {
                setState(() => _notificationsEnabled = value);
                _saveProfile();
              },
            ),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Theme',
            subtitle: isDarkMode ? 'Dark mode' : 'Light mode',
            icon: isDarkMode ? Icons.dark_mode : Icons.light_mode,
            trailing: Switch(
              value: isDarkMode,
              activeColor: AppColors.success,
              activeTrackColor: AppColors.success.withOpacity(0.5),
              onChanged: (value) => themeProvider.toggleTheme(),
            ),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Support',
            icon: Icons.help_outline,
            onTap: () => _showHelpSupport(context),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'About',
            subtitle: 'App version & information',
            icon: Icons.info_outline,
            onTap: () => _showAbout(context),
            isDarkMode: isDarkMode,
          ),

          const SizedBox(height: 20),

          // Logout Button
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout, color: AppColors.error),
            title: Text(
              'Log out',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.w500,
              ),
            ),
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: Colors.white,
                  title: const Text('Logout'),
                  content: const Text('Are you sure you want to logout?'),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.error,
                      ),
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              );

              if (confirm == true && context.mounted) {
                await authProvider.logout();
                if (context.mounted) {
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    AppRoutes.login,
                    (route) => false,
                  );
                }
              }
            },
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildStatItem(
    String value,
    String label,
    IconData icon,
    bool isDarkMode,
  ) {
    return Column(
      children: [
        Icon(
          icon,
          size: 24,
          color: AppColors.primary,
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : Colors.black87,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDarkMode ? Colors.grey[500] : Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildMenuItem(
    BuildContext context,
    String title, {
    String? subtitle,
    IconData? icon,
    Color? iconColor,
    Widget? trailing,
    VoidCallback? onTap,
    required bool isDarkMode,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          color: isDarkMode ? Colors.white : Colors.black87,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                color: isDarkMode ? Colors.grey[500] : Colors.grey[600],
              ),
            )
          : null,
      trailing: trailing ??
          (icon != null
              ? Icon(icon,
                  color: iconColor ??
                      (isDarkMode ? Colors.grey[400] : Colors.grey[600]),
                  size: 20)
              : null),
      onTap: onTap ?? () {},
    );
  }

  // Dialog methods for clean UI
  void _showEditProfileDialog(BuildContext context, bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        backgroundColor: Colors.white,
        title: const Text('Edit Profile',
            style: TextStyle(color: Colors.black, fontSize: 24)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _shopController,
                decoration: const InputDecoration(
                  labelText: 'Shop Name',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _experienceController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Years of Experience',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _bioController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Bio',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.black)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _saveProfile();
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  /// Edits "service – from Rs X" lines (profiles.price_list).
  void _showPriceListDialog(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final current = (auth.userProfile?['price_list'] as List?) ?? const [];
    final rows = [
      for (final e in current)
        if (e is Map)
          (
            service: TextEditingController(text: '${e['service'] ?? ''}'),
            price: TextEditingController(
                text: e['price'] == null ? '' : '${(e['price'] as num).round()}'),
          )
    ];
    if (rows.isEmpty) {
      rows.add((service: TextEditingController(), price: TextEditingController()));
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Price List'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in rows)
                  Row(children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                          controller: r.service,
                          decoration: const InputDecoration(hintText: 'Service')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                          controller: r.price,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              hintText: 'From', prefixText: 'Rs ')),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.close),
                      onPressed: () => setDialogState(() => rows.remove(r)),
                    ),
                  ]),
                if (rows.length < 30)
                  TextButton.icon(
                    onPressed: () => setDialogState(() => rows.add((
                          service: TextEditingController(),
                          price: TextEditingController()
                        ))),
                    icon: const Icon(Icons.add),
                    label: const Text('Add service'),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final list = [
                  for (final r in rows)
                    if (r.service.text.trim().isNotEmpty &&
                        (double.tryParse(r.price.text.trim()) ?? 0) > 0)
                      {
                        'service': r.service.text.trim(),
                        'price': double.parse(r.price.text.trim()),
                      }
                ];
                Navigator.pop(dialogContext);
                try {
                  await auth.updateProfile({'price_list': list});
                  if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                        const SnackBar(content: Text('Price list saved')));
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(this.context)
                        .showSnackBar(SnackBar(content: Text('Error: $e')));
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSkillsDialog(BuildContext context, bool isDarkMode) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          backgroundColor: Colors.white,
          title: const Text('Select Skills',
              style: TextStyle(color: Colors.black, fontSize: 24)),
          content: SingleChildScrollView(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _availableSkills.map((skill) {
                final isSelected = _selectedSkills.contains(skill);
                return FilterChip(
                  label: Text(skill),
                  selected: isSelected,
                  onSelected: (selected) {
                    setDialogState(() {
                      setState(() {
                        if (selected) {
                          _selectedSkills.add(skill);
                        } else {
                          _selectedSkills.remove(skill);
                        }
                      });
                    });
                  },
                  backgroundColor: Colors.grey[100],
                  selectedColor: AppColors.primary.withOpacity(0.15),
                  checkmarkColor: AppColors.primary,
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.black)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                _saveProfile();
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationDialog(BuildContext context, bool isDarkMode) {
    final latController = TextEditingController(
      text: _pickedLocation != null ? _pickedLocation!.latitude.toString() : '',
    );
    final lngController = TextEditingController(
      text: _pickedLocation != null ? _pickedLocation!.longitude.toString() : '',
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: isDarkMode ? AppColors.darkCard : Colors.white,
        title: Text(
          'Update Location & Coordinates',
          style: TextStyle(
            color: isDarkMode ? Colors.white : Colors.black,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _addressController,
                maxLines: 2,
                style: TextStyle(color: isDarkMode ? Colors.white : Colors.black),
                decoration: const InputDecoration(
                  labelText: 'Shop Address',
                  hintText: 'Enter your shop address',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Custom Coordinates (Lat / Lng)',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: latController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      style: TextStyle(
                          color: isDarkMode ? Colors.white : Colors.black),
                      decoration: const InputDecoration(
                        labelText: 'Latitude',
                        hintText: 'e.g. 33.9946',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lngController,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true, signed: true),
                      style: TextStyle(
                          color: isDarkMode ? Colors.white : Colors.black),
                      decoration: const InputDecoration(
                        labelText: 'Longitude',
                        hintText: 'e.g. 72.9106',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(context);
                    await _useCurrentLocation();
                    if (mounted) {
                      _showLocationDialog(context, isDarkMode);
                    }
                  },
                  icon: const Icon(Icons.my_location, color: Colors.white),
                  label: const Text('Use Current GPS Location'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel',
                style:
                    TextStyle(color: isDarkMode ? Colors.white70 : Colors.black87)),
          ),
          ElevatedButton(
            onPressed: () async {
              final lat = double.tryParse(latController.text.trim());
              final lng = double.tryParse(lngController.text.trim());
              if (lat != null && lng != null) {
                setState(() {
                  _pickedLocation = LatLng(lat, lng);
                });
              }
              Navigator.pop(context);
              await _saveProfile();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save Location'),
          ),
        ],
      ),
    );
  }

  Stream<Map<String, dynamic>> _getMechanicStats(String mechanicId) {
    return ServiceRequestService()
        .watchRequests(mechanicId: mechanicId)
        .asyncMap((docs) async {
      int completed = 0;
      int activeJobs = 0;
      double calculatedEarnings = 0.0;
      double todayEarnings = 0.0;

      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final todayEnd = todayStart.add(const Duration(days: 1));

      for (final data in docs) {
        final status = data['status'];
        if (status == 'completed') {
          completed++;
          final finalCost = data['final_cost'];
          final amount = double.tryParse(finalCost.toString()) ?? 0.0;
          calculatedEarnings += amount;

          // Check if completed today
          final completedAt = data['completed_at'];
          if (completedAt != null) {
            DateTime completedDate;
            if (completedAt is DateTime) {
              completedDate = completedAt;
            } else {
              completedDate =
                  DateTime.tryParse(completedAt.toString()) ?? DateTime(2000);
            }

            if (completedDate.isAfter(todayStart) &&
                completedDate.isBefore(todayEnd)) {
              todayEarnings += amount;
            }
          }
        } else if (activeJobStatuses.contains(status)) {
          activeJobs++;
        }
      }

      // Get average rating from reviews
      final rating =
          (await ReviewService().getMechanicRating(mechanicId)).average;

      // Get total earnings from user profile
      double totalEarnings = 0.0;
      try {
        totalEarnings =
            await PaymentService().getMechanicTotalEarnings(mechanicId);

        if (totalEarnings == 0.0 && calculatedEarnings > 0.0) {
          totalEarnings = calculatedEarnings;
        }
      } catch (e) {
        print('Error fetching mechanic total earnings: $e');
        totalEarnings = calculatedEarnings;
      }

      return {
        'completed': completed,
        'rating': rating,
        'activeJobs': activeJobs,
        'totalEarnings': totalEarnings,
        'todayEarnings': todayEarnings,
      };
    });
  }

  Widget _buildViewOnlyProfile(
    BuildContext context,
    app_models.User mechanic,
    String displayName,
    String displayEmail,
    String displayPhone,
    bool isDarkMode,
    AuthProvider authProvider,
  ) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            floating: false,
            pinned: true,
            backgroundColor: AppColors.primary,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                color: AppColors.primary,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 40),
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: Colors.white,
                      child: Text(
                        displayName.isNotEmpty
                            ? displayName[0].toUpperCase()
                            : 'M',
                        style: const TextStyle(
                          fontSize: 40,
                          color: AppColors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      displayName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.email,
                                color: AppColors.secondary),
                            title: const Text('Email'),
                            subtitle: Text(displayEmail),
                          ),
                          const Divider(),
                          ListTile(
                            leading: const Icon(Icons.phone,
                                color: AppColors.secondary),
                            title: const Text('Phone'),
                            subtitle: Text(displayPhone),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final myUid = authProvider.uid;
                        if (myUid == null) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Please log in to contact this mechanic')),
                            );
                          }
                          return;
                        }

                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => const Center(
                              child: CircularProgressIndicator(
                                  color: AppColors.primary)),
                        );

                        try {
                          final chatId = await ChatService().createChat(
                            clientId: myUid,
                            mechanicId: mechanic.id,
                            serviceRequestId: null,
                          );

                          if (context.mounted) {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) =>
                                    ClientChatScreen(chatId: chatId),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Failed to start chat: $e')),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.chat),
                      label: const Text('Contact Mechanic',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.secondary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: Text(
            'MechaLine Privacy Policy\n\n'
            'Last Updated: January 2026\n\n'
            '1. Information We Collect\n'
            'We collect information you provide directly to us, including name, email, phone number, location data, shop details, and skills.\n\n'
            '2. How We Use Your Information\n'
            '• To provide and maintain our services\n'
            '• To connect mechanics with clients\n'
            '• To process transactions and send notifications\n'
            '• To improve our app and user experience\n\n'
            '3. Location Data\n'
            'We collect location data to help connect you with nearby service requests and provide accurate service delivery.\n\n'
            '4. Data Security\n'
            'We implement security measures to protect your personal information. However, no method of transmission over the internet is 100% secure.\n\n'
            '5. Your Rights\n'
            'You have the right to access, update, or delete your personal information at any time.\n\n'
            '6. Contact Us\n'
            'For privacy concerns, contact us at privacy@mechaline.com',
            style: TextStyle(fontSize: 14),
          ),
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

  void _showHelpSupport(BuildContext context) {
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
                'Mechanic FAQs',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              _buildFAQItem('How do I accept service requests?', isDarkMode),
              _buildFAQItem('Managing my availability status', isDarkMode),
              _buildFAQItem('Payment and earnings information', isDarkMode),
              _buildFAQItem('How to build my reputation', isDarkMode),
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

  void _showAbout(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        title: const Text('About MechaLine',
            style: TextStyle(color: AppColors.primary)),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Icon(
                  Icons.build_circle,
                  size: 80,
                  color: AppColors.primary,
                ),
              ),
              SizedBox(height: 16),
              Center(
                child: Text(
                  'MechaLine',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
              SizedBox(height: 8),
              Center(
                child: Text(
                  'Version 1.1.0',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              SizedBox(height: 24),
              Text(
                'MechaLine connects vehicle owners with skilled mechanics for on-demand automotive services.\n\n'
                'Our mission is to make vehicle maintenance and repairs convenient, reliable, and transparent.\n\n'
                '© 2026 MechaLine. All rights reserved.',
                style: TextStyle(fontSize: 14, color: Colors.black),
                textAlign: TextAlign.center,
              ),
            ],
          ),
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

  void _showChangePasswordDialog(
      BuildContext context, AuthProvider authProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'A password reset link will be sent to your email address.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            Text(
              authProvider.email ?? '',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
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
            onPressed: () async {
              final email = authProvider.email;
              if (email == null) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No email found')),
                );
                return;
              }

              Navigator.pop(context);
              final success = await authProvider.resetPassword(email);

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Password reset email sent! Check your inbox.'
                          : authProvider.error ?? 'Failed to send reset email',
                    ),
                    backgroundColor:
                        success ? AppColors.primary : AppColors.error,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
            ),
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
  }
}
