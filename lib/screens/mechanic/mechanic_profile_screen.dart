import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/chat_service.dart';
import 'package:mechaline/screens/common/chat_screen.dart';
import 'package:mechaline/screens/common/info_screens.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/widgets/reset_password_dialog.dart';
import 'package:mechaline/widgets/delete_account_button.dart';
import 'package:mechaline/widgets/shop_gallery.dart';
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

  /// Shown as a tab, under the dashboard's own app bar.
  final bool embedded;

  const MechanicProfileScreen({super.key, this.mechanic, this.embedded = false});

  @override
  State<MechanicProfileScreen> createState() => _MechanicProfileScreenState();
}

class _MechanicProfileScreenState extends State<MechanicProfileScreen> {
  final _shopController = TextEditingController();
  final _addressController = TextEditingController();
  final _bioController = TextEditingController();
  final _experienceController = TextEditingController();
  bool _isAvailable = true;
  bool _notificationsEnabled = true;
  bool _offersCargo = false;
  LatLng? _pickedLocation;
  final LocationService _locationService = LocationService();
  File? _newPhoto; // being uploaded
  Stream<Map<String, dynamic>>? _stats;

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
    final uid = Provider.of<AuthProvider>(context, listen: false).uid;
    if (uid != null && widget.mechanic == null) _stats = live(() => _getMechanicStats(uid));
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

  Future<void> _loadProfileData() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    try {
      await authProvider.refreshUserProfile();
    } catch (e) {
      debugPrint('Profile not refreshed: $e');
    }
    if (!mounted) return;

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
    if (_newPhoto != null) return;
    try {
      final picked = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 800);
      if (picked == null || !mounted) return;
      setState(() => _newPhoto = File(picked.path));
      final auth = Provider.of<AuthProvider>(context, listen: false);
      await uploadProfilePhoto(_newPhoto!);
      await auth.refreshUserProfile();
      if (mounted) showMessage(context, 'Photo saved');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _newPhoto = null);
    }
  }

  /// Saves and says so; on failure the old values come back.
  Future<bool> _save(Map<String, dynamic> updates) async {
    try {
      await Provider.of<AuthProvider>(context, listen: false).updateProfile(updates);
      if (mounted) showMessage(context, 'Profile updated');
      return true;
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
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
      appBar: widget.embedded ? null : AppBar(title: const Text('Profile')),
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
                    _newPhoto != null
                        ? CircleAvatar(
                            radius: 35,
                            backgroundImage: FileImage(_newPhoto!),
                            child:
                                const CircularProgressIndicator(color: Colors.white))
                        : Avatar(
                            image: profile?['profile_image'],
                            name: displayName,
                            radius: 35),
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
                        stream: _stats,
                        builder: (context, snapshot) {
                          return Text(
                            '★ ${ratingLabel(snapshot.data?['rating'])}',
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
              stream: _stats,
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
                          rs(stats['todayEarnings']),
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
            'Shop Photos',
            subtitle: 'Show customers your workshop',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Shop Photos')),
                      body: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          const Text('Customers see these on your workshop page. Tap × to remove one.'),
                          const SizedBox(height: 16),
                          ShopGallery(
                              mechanicId: Provider.of<AuthProvider>(context, listen: false).uid!,
                              editable: true),
                        ],
                      ),
                    ))),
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
                : (authProvider.userProfile?['approval_status'] == 'rejected')
                    ? 'Not approved'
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
              onChanged: (value) async {
                setState(() => _isAvailable = value);
                if (!await _save({'is_available': value}) && mounted) {
                  setState(() => _isAvailable = !value);
                }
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
              onChanged: (value) async {
                setState(() => _offersCargo = value);
                if (!await _save({'offers_cargo': value}) && mounted) {
                  setState(() => _offersCargo = !value);
                }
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
              onChanged: (value) async {
                setState(() => _notificationsEnabled = value);
                if (!await _save({'notifications_enabled': value}) && mounted) {
                  setState(() => _notificationsEnabled = !value);
                }
              },
            ),
            isDarkMode: isDarkMode,
          ),
          _buildMenuItem(
            context,
            'Change Password',
            subtitle: 'We email you a code',
            icon: Icons.lock_outline,
            onTap: () => showResetPassword(context, authProvider.email ?? ''),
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
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const HelpSupportScreen(mechanic: true))),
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

          const DeleteAccountButton(),
          const SizedBox(height: 32),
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
      onTap: onTap,
    );
  }

  // Dialog methods for clean UI
  void _showEditProfileDialog(BuildContext context, bool isDarkMode) {
    String? shopError, yearsError;
    var saving = false;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          scrollable: true,
          title: const Text('Edit Profile'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _shopController,
                decoration:
                    InputDecoration(labelText: 'Shop Name', errorText: shopError),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _experienceController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: 'Years of Experience', errorText: yearsError),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _bioController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Bio'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final shop = _shopController.text.trim();
                      final yearsText = _experienceController.text.trim();
                      final years = int.tryParse(yearsText);
                      setDialog(() {
                        shopError = shop.isEmpty ? 'Shop name can\'t be empty' : null;
                        yearsError = yearsText.isEmpty ||
                                (years != null && years >= 0 && years <= 70)
                            ? null
                            : 'Enter a number from 0 to 70';
                      });
                      if (shopError != null || yearsError != null) return;
                      setDialog(() => saving = true);
                      final ok = await _save({
                        'shop_name': shop,
                        'bio': _bioController.text.trim(),
                        if (years != null) 'experience_years': years,
                      });
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.pop(ctx);
                      } else {
                        setDialog(() => saving = false);
                      }
                    },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).then((_) => _loadProfileData());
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
          insetPadding: const EdgeInsets.all(16),
          contentPadding: const EdgeInsets.all(16),
          title: const Text('Price List'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in rows)
                  Row(children: [
                    Expanded(
                      flex: 4,
                      child: TextField(
                          controller: r.service,
                          decoration: const InputDecoration(hintText: 'Service')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: TextField(
                          controller: r.price,
                          keyboardType: TextInputType.number,
                          inputFormatters: moneyInput,
                          decoration: const InputDecoration(
                              hintText: 'From Rs',
                              contentPadding: EdgeInsets.symmetric(horizontal: 8))),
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
                        parseAmount(r.price.text) != null)
                      {
                        'service': r.service.text.trim(),
                        'price': parseAmount(r.price.text),
                      }
                ];
                Navigator.pop(dialogContext);
                try {
                  await auth.updateProfile({'price_list': list});
                  if (mounted) {
                    showMessage(this.context, 'Price list saved');
                  }
                } catch (e) {
                  if (mounted) showError(this.context, e);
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
                Navigator.pop(context, true);
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    ).then((save) async {
      if (save == true) await _save({'skills': _selectedSkills});
      _loadProfileData(); // a cancelled choice goes back
    });
  }

  void _showLocationDialog(BuildContext context, bool isDarkMode) {
    final lat = TextEditingController(text: '${_pickedLocation?.latitude ?? ''}');
    final lng = TextEditingController(text: '${_pickedLocation?.longitude ?? ''}');
    String? addressError, latError, lngError, error;
    var busy = false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setDialog) {
        Future<void> useGps() async {
          setDialog(() {
            busy = true;
            error = null;
          });
          try {
            final l = await _locationService.getCurrentLocation();
            final address = await _locationService.getAddressFromCoordinates(
                latitude: l.latitude!, longitude: l.longitude!);
            if (!ctx.mounted) return;
            lat.text = '${l.latitude}';
            lng.text = '${l.longitude}';
            _addressController.text = address;
          } catch (e) {
            error = friendlyError(e);
          }
          if (ctx.mounted) setDialog(() => busy = false);
        }

        Future<void> save() async {
          final address = _addressController.text.trim();
          final latitude = parseCoordinate(lat.text, 90);
          final longitude = parseCoordinate(lng.text, 180);
          setDialog(() {
            addressError = address.isEmpty ? 'Enter your shop address' : null;
            latError = latitude == null ? '-90 to 90' : null;
            lngError = longitude == null ? '-180 to 180' : null;
          });
          if (address.isEmpty || latitude == null || longitude == null) return;
          setDialog(() => busy = true);
          final ok = await _save({
            'address': address,
            'location': {'lat': latitude, 'lng': longitude},
          });
          if (!ctx.mounted) return;
          if (ok) {
            Navigator.pop(ctx);
          } else {
            setDialog(() => busy = false);
          }
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.all(16),
          title: const Text('Shop Location'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _addressController,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Shop Address',
                  errorText: addressError,
                  prefixIcon: const Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (controller, label, message) in [
                    (lat, 'Latitude', latError),
                    (lng, 'Longitude', lngError),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: TextField(
                          controller: controller,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true, signed: true),
                          decoration:
                              InputDecoration(labelText: label, errorText: message),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: busy ? null : useGps,
                icon: const Icon(Icons.my_location),
                label: Text(busy ? 'Please wait…' : 'Use Current Location'),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!, style: const TextStyle(color: AppColors.error)),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy ? null : save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      }),
    ).then((_) => _loadProfileData());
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
                    Avatar(
                        image: mechanic.profileImage, name: displayName, radius: 50),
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
                                    ChatScreen(chatId: chatId),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            Navigator.of(context).pop();
                            showError(context, e);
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

  void _showAbout(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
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
                style: TextStyle(fontSize: 14),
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
}
