import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/screens/client/client_payment_history_screen.dart';
import 'package:mechaline/screens/client/client_service_history_screen.dart';
import 'package:mechaline/screens/common/info_screens.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/widgets/reset_password_dialog.dart';
import 'package:mechaline/widgets/delete_account_button.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mechaline/services/payment_service.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

class ClientProfileScreen extends StatefulWidget {
  const ClientProfileScreen({super.key});

  @override
  State<ClientProfileScreen> createState() => _ClientProfileScreenState();
}

class _ClientProfileScreenState extends State<ClientProfileScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  bool _notificationsEnabled = true;
  final LocationService _locationService = LocationService();
  File? _newPhoto; // being uploaded
  Stream<Map<String, dynamic>>? _stats;

  @override
  void initState() {
    super.initState();
    final uid = Provider.of<AuthProvider>(context, listen: false).uid;
    if (uid != null) _stats = live(() => _getClientStats(uid));
    _loadProfileData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      await auth.refreshUserProfile();
    } catch (e) {
      debugPrint('Profile not refreshed: $e');
    }
    final profile = auth.userProfile;
    if (!mounted || profile == null) return;
    setState(() {
      _nameController.text = '${profile['name'] ?? ''}';
      _phoneController.text = '${profile['phone'] ?? ''}';
      _addressController.text = '${profile['address'] ?? ''}';
      _notificationsEnabled = profile['notifications_enabled'] != false;
    });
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

  /// Saves and says so. False when it failed.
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
    final displayName = profile?['name']?.toString() ??
        authProvider.displayName ??
        '';
    final displayEmail = authProvider.email ?? '';
    final uid = authProvider.uid;
    final profileImgUrl = profile?['profile_image'] as String?;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Top Header Bar (< My Profile ...)
              _buildTopProfileHeader(context, isDarkMode),

              const SizedBox(height: 20),

              // 2. Center Profile Avatar & User Info
              Center(
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        _pickImage();
                      },
                      child: Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDarkMode ? Colors.white24 : Colors.grey.shade300,
                                width: 2,
                              ),
                            ),
                            child: _newPhoto != null
                                ? CircleAvatar(
                                    radius: 52,
                                    backgroundImage: FileImage(_newPhoto!),
                                    child: const CircularProgressIndicator(
                                        color: Colors.white),
                                  )
                                : Avatar(
                                    image: profileImgUrl, name: displayName, radius: 52),
                          ),
                          Positioned(
                            bottom: 2,
                            right: 2,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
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
                    const SizedBox(height: 14),
                    Text(
                      displayName,
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: isDarkMode ? Colors.white : const Color(0xFF181818),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      displayEmail,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDarkMode ? Colors.white60 : const Color(0xFF777777),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Divider(
                      height: 1,
                      thickness: 0.8,
                      color: isDarkMode ? Colors.white12 : const Color(0xFFE5E5E5),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // 3. Quick Stats Bar
              if (uid != null)
                StreamBuilder<Map<String, dynamic>>(
                  stream: _stats,
                  builder: (context, snapshot) {
                    final stats = snapshot.data ??
                        {
                          'completed': 0,
                          'active': 0,
                          'totalSpent': 0.0,
                        };

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                _open(const ClientServiceHistoryScreen());
                              },
                              child: _buildStatItem(
                                Icons.pending_actions,
                                stats['active'].toString(),
                                'Active Requests',
                                isDarkMode,
                              ),
                            ),
                          ),
                          _buildDivider(isDarkMode),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                _showSpendingBreakdownDialog(context, isDarkMode);
                              },
                              child: _buildStatItem(
                                Icons.account_balance_wallet_outlined,
                                rs(stats['totalSpent']),
                                'Total Spent',
                                isDarkMode,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

              const SizedBox(height: 22),

              // 4. Section 1: "Account"
              Text(
                'Account',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
                ),
              ),
              _buildGroupedSectionCard(
                isDarkMode: isDarkMode,
                children: [
                  _buildGroupedListTile(
                    icon: Icons.person_outline_rounded,
                    title: 'Manage Profile',
                    isDarkMode: isDarkMode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _showEditDialog(context, isDarkMode);
                    },
                  ),
                  _buildGroupedListTile(
                    icon: Icons.lock_outline_rounded,
                    title: 'Passwords & Security',
                    isDarkMode: isDarkMode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _showSecurityDialog(context, isDarkMode);
                    },
                  ),
                  _buildGroupedListTile(
                    icon: Icons.notifications_none_rounded,
                    title: 'Notifications',
                    isDarkMode: isDarkMode,
                    trailing: Switch(
                      value: _notificationsEnabled,
                      activeColor: AppColors.primary,
                      onChanged: (val) async {
                        setState(() => _notificationsEnabled = val);
                        if (!await _save({'notifications_enabled': val}) && mounted) {
                          setState(() => _notificationsEnabled = !val);
                        }
                      },
                    ),
                  ),
                  _buildGroupedListTile(
                    icon: Icons.location_on_outlined,
                    title: 'Location & Address',
                    isDarkMode: isDarkMode,
                    showDivider: false,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _showLocationDialog(context, isDarkMode);
                    },
                  ),
                ],
              ),

              // 5. Section 2: "Preferences"
              Text(
                'Preferences',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
                ),
              ),
              _buildGroupedSectionCard(
                isDarkMode: isDarkMode,
                children: [
                  _buildGroupedListTile(
                    icon: Icons.help_outline,
                    title: 'Help & Support',
                    isDarkMode: isDarkMode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _open(const HelpSupportScreen());
                    },
                  ),
                  _buildGroupedListTile(
                    icon: Icons.calendar_today_outlined,
                    title: 'My Bookings',
                    isDarkMode: isDarkMode,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _open(const ClientServiceHistoryScreen());
                    },
                  ),
                  _buildGroupedListTile(
                    icon: Icons.receipt_long_outlined,
                    title: 'Payment History',
                    isDarkMode: isDarkMode,
                    onTap: () => _open(const ClientPaymentHistoryScreen()),
                  ),
                  _buildGroupedListTile(
                    icon: Icons.dark_mode_outlined,
                    title: 'Dark Mode',
                    isDarkMode: isDarkMode,
                    showDivider: false,
                    trailing: Switch(
                      value: isDarkMode,
                      activeColor: AppColors.primary,
                      onChanged: (_) => themeProvider.toggleTheme(),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // 6. Logout Button
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => _handleLogout(context, authProvider),
                  child: const Text(
                    'Logout',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 8),
              const DeleteAccountButton(),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  void _open(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  // --- UI HELPER WIDGETS ---

  Widget _buildTopProfileHeader(BuildContext context, bool isDarkMode) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Nothing to go back to when shown as a tab.
        if (Navigator.of(context).canPop())
          IconButton.filledTonal(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.chevron_left),
          )
        else
          const SizedBox(width: 48),
        Text(
          'My Profile',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
          ),
        ),
        PopupMenuButton<String>(
          icon: Icon(
            Icons.more_vert,
            color: isDarkMode ? Colors.white70 : const Color(0xFF1E1E1E),
          ),
          color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (value) {
            if (value == 'edit') {
              _showEditDialog(context, isDarkMode);
            } else if (value == 'theme') {
              Provider.of<ThemeProvider>(context, listen: false).toggleTheme();
            } else if (value == 'logout') {
              _handleLogout(context, authProvider);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  Icon(Icons.edit_outlined, size: 18, color: isDarkMode ? Colors.white : Colors.black87),
                  const SizedBox(width: 10),
                  const Text('Edit Profile'),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'theme',
              child: Row(
                children: [
                  Icon(Icons.brightness_6_outlined, size: 18, color: isDarkMode ? Colors.white : Colors.black87),
                  const SizedBox(width: 10),
                  const Text('Toggle Theme'),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              value: 'logout',
              child: Row(
                children: [
                  Icon(Icons.logout, size: 18, color: Colors.red),
                  SizedBox(width: 10),
                  Text('Logout', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGroupedSectionCard({
    required List<Widget> children,
    required bool isDarkMode,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 20),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildGroupedListTile({
    required IconData icon,
    required String title,
    required bool isDarkMode,
    VoidCallback? onTap,
    Widget? trailing,
    bool showDivider = true,
  }) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: Icon(
            icon,
            color: isDarkMode ? Colors.white70 : const Color(0xFF1E1E1E),
            size: 22,
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDarkMode ? Colors.white : const Color(0xFF1E1E1E),
            ),
          ),
          trailing: trailing ??
              Icon(
                Icons.chevron_right,
                size: 20,
                color: isDarkMode ? Colors.white38 : const Color(0xFFCCCCCC),
              ),
          onTap: onTap,
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 0.8,
            indent: 52,
            endIndent: 16,
            color: isDarkMode ? Colors.white12 : const Color(0xFFEEEEEE),
          ),
      ],
    );
  }

  Widget _buildStatItem(
    IconData icon,
    String value,
    String label,
    bool isDarkMode,
  ) {
    return Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 24),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: isDarkMode ? Colors.white : Colors.black,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: isDarkMode ? Colors.grey[400] : Colors.grey[600],
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  Widget _buildDivider(bool isDarkMode) =>
      Container(height: 30, width: 1, color: isDarkMode ? Colors.white12 : Colors.grey[300]);

  // --- DIALOG HELPER METHODS ---

  void _showEditDialog(BuildContext context, bool isDarkMode) {
    String? nameError, phoneErr;
    var saving = false;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Edit Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    errorText: nameError,
                    prefixIcon: const Icon(Icons.person),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Phone Number',
                    errorText: phoneErr,
                    prefixIcon: const Icon(Icons.phone),
                  ),
                ),
              ],
            ),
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
                      final name = _nameController.text.trim();
                      final phone = _phoneController.text.trim();
                      setDialog(() {
                        nameError = name.isEmpty ? 'Name can\'t be empty' : null;
                        phoneErr = isValidPhone(phone) ? null : phoneError;
                      });
                      if (nameError != null || phoneErr != null) return;
                      setDialog(() => saving = true);
                      final ok = await _save({'name': name, 'phone': phone});
                      if (!ctx.mounted) return;
                      if (ok) {
                        Navigator.pop(ctx);
                      } else {
                        setDialog(() => saving = false);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    ).then((_) => _resetFields());
  }

  /// Back to the saved values after a dialog was cancelled.
  void _resetFields() {
    if (!mounted) return;
    final profile = Provider.of<AuthProvider>(context, listen: false).userProfile;
    _nameController.text = '${profile?['name'] ?? ''}';
    _phoneController.text = '${profile?['phone'] ?? ''}';
    _addressController.text = '${profile?['address'] ?? ''}';
  }

  void _showSecurityDialog(BuildContext context, bool isDarkMode) => showResetPassword(
      context, Provider.of<AuthProvider>(context, listen: false).email ?? '');

  void _showLocationDialog(BuildContext context, bool isDarkMode) {
    LatLng? position;
    String? positionText; // the address that belongs to [position]
    String? error;
    var busy = false;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(builder: (ctx, setDialog) {
        Future<void> run(Future<void> Function() work) async {
          setDialog(() {
            busy = true;
            error = null;
          });
          try {
            await work();
          } catch (e) {
            error = friendlyError(e);
          }
          if (ctx.mounted) setDialog(() => busy = false);
        }

        return AlertDialog(
          title: const Text('Location & Address'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _addressController,
                  maxLines: 3,
                  minLines: 1,
                  decoration: InputDecoration(
                    labelText: 'Address',
                    errorText: error,
                    errorMaxLines: 3,
                    prefixIcon: const Icon(Icons.location_on),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: busy
                      ? null
                      : () => run(() async {
                            final l = await _locationService.getCurrentLocation();
                            final address =
                                await _locationService.getAddressFromCoordinates(
                                    latitude: l.latitude!, longitude: l.longitude!);
                            position = LatLng(l.latitude!, l.longitude!);
                            positionText = address;
                            if (ctx.mounted) _addressController.text = address;
                          }),
                  icon: const Icon(Icons.my_location),
                  label: Text(busy ? 'Please wait…' : 'Use Current Location'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                        final address = _addressController.text.trim();
                        if (address.isEmpty) {
                          error = 'Enter an address';
                          return;
                        }
                        final at = address == positionText
                            ? position
                            : await _locationService.findAddress(address);
                        final ok = await _save({
                          'address': address,
                          if (at != null)
                            'location': {'lat': at.latitude, 'lng': at.longitude},
                        });
                        if (ok && ctx.mounted) Navigator.pop(ctx);
                      }),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      }),
    ).then((_) => _resetFields());
  }

  Future<void> _handleLogout(BuildContext context, AuthProvider authProvider) async {
    HapticFeedback.lightImpact();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF2C2C2E)
            : Colors.white,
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
              foregroundColor: Colors.white,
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
  }

  Stream<Map<String, dynamic>> _getClientStats(String clientId) {
    return ServiceRequestService()
        .watchRequests(clientId: clientId)
        .asyncMap((docs) async {
      int completed = 0;
      int active = 0;
      double calculatedSpent = 0.0;

      for (final data in docs) {
        final status = data['status'];

        if (status == 'completed') {
          completed++;
          final finalCost = data['final_cost'];
          if (finalCost != null) {
            calculatedSpent += double.tryParse(finalCost.toString()) ?? 0.0;
          }
        } else if (status == 'pending' || activeJobStatuses.contains(status)) {
          active++;
        }
      }

      double totalSpent = 0.0;
      try {
        totalSpent = await PaymentService().getClientTotalSpent(clientId);

        if (totalSpent == 0.0 && calculatedSpent > 0.0) {
          totalSpent = calculatedSpent;
        }
      } catch (e) {
        debugPrint('Error fetching user total spent: $e');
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

  void _showSpendingBreakdownDialog(BuildContext context, bool isDarkMode) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final uid = authProvider.uid;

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
                    rs(breakdown['today']),
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Yesterday',
                    rs(breakdown['yesterday']),
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Last 7 Days',
                    rs(breakdown['lastWeek']),
                    isDarkMode,
                  ),
                  const Divider(height: 20),
                  _buildSpendingRow(
                    'Last 30 Days',
                    rs(breakdown['lastMonth']),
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
              foregroundColor: Colors.white,
            ),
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

  Stream<Map<String, dynamic>> _getSpendingBreakdown(String clientId) {
    return ServiceRequestService()
        .watchRequests(clientId: clientId, statuses: ['completed'])
        .asyncMap((docs) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final sevenDaysAgo = today.subtract(const Duration(days: 7));
      final thirtyDaysAgo = today.subtract(const Duration(days: 30));

      double todaySpent = 0;
      double yesterdaySpent = 0;
      double lastWeekSpent = 0;
      double lastMonthSpent = 0;

      for (final data in docs) {
        // Requests store the paid amount in final_cost (total_cost is never written).
        final amount = double.tryParse(
                '${data['final_cost'] ?? data['total_cost'] ?? 0}') ??
            0.0;

        final completedAt = data['completed_at'] as DateTime?;
        if (completedAt != null) {
          final completedDate = DateTime(
            completedAt.year,
            completedAt.month,
            completedAt.day,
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
}
