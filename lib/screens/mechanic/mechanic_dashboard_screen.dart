import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/providers/theme_provider.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/services/fare_service.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/notification_service.dart';
import 'package:mechaline/models/service_request.dart';

import 'package:mechaline/screens/mechanic/mechanic_profile_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_service_history_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_active_job_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_chats_list_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/mechanic_bottom_nav.dart';

class MechanicDashboardScreen extends StatefulWidget {
  const MechanicDashboardScreen({super.key});

  @override
  State<MechanicDashboardScreen> createState() =>
      _MechanicDashboardScreenState();
}

class _MechanicDashboardScreenState extends State<MechanicDashboardScreen> {
  GoogleMapController? _mapController;
  int _currentIndex = 0;

  final ServiceRequestService _serviceRequestService = ServiceRequestService();
  List<ServiceRequest> _activeRequests = [];
  ServiceRequest? _currentRequest;
  bool _isLoading = true;
  StreamSubscription? _pendingJobsSub;
  Timer? _heartbeat;
  Timer? _jobsRefresh;
  StreamSubscription<Map<String, dynamic>>? _pushSub;

  @override
  void initState() {
    super.initState();
    _loadActiveRequests();
    _sendHeartbeat();
    _heartbeat = Timer.periodic(
        const Duration(minutes: 2), (_) => _sendHeartbeat());
    // Reload the job list whenever a pending request is added/changed
    _pendingJobsSub = _serviceRequestService
        .watchRequests(statuses: ['pending'])
        .skip(1)
        .listen((_) {
      if (mounted) _loadActiveRequests();
    });
    // A job another mechanic takes is hidden from this one by RLS, so no
    // realtime event arrives. The server's "job_taken" push removes it at
    // once; the quiet reload is the fallback when a push is missed.
    _jobsRefresh = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) _loadActiveRequests(silent: true);
    });
    _pushSub = NotificationService().events.listen((data) {
      if (!mounted) return;
      if (data['type'] == 'job_taken') {
        setState(() => _activeRequests = _activeRequests
            .where((r) => r.id != data['request_id'])
            .toList());
      } else if (data['type'] == 'new_job') {
        _loadActiveRequests(silent: true);
      }
    });

    // Check for mandatory profile fields
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkProfileRequirements();
    });
  }

  @override
  void dispose() {
    _pendingJobsSub?.cancel();
    _heartbeat?.cancel();
    _jobsRefresh?.cancel();
    _pushSub?.cancel();
    super.dispose();
  }

  // Marks the mechanic online while the app is open. Customers treat a
  // last_seen older than 10 min as offline (app closed/killed).
  void _sendHeartbeat() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    auth
        .setOnline(auth.userProfile?['is_available'] != false)
        .catchError((e) => debugPrint('Heartbeat failed: $e'));
  }

  /// Asks the mechanic's price for [request] before accepting; null if cancelled.
  Future<double?> _askPrice(ServiceRequest request) {
    final controller = TextEditingController();
    String? error;
    return showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Your price for this job'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              prefixText: 'Rs ',
              hintText: 'e.g. 2500',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final v = double.tryParse(controller.text.trim());
                if (v == null || v <= 0) {
                  setDialogState(() => error = 'Enter a price above 0');
                  return;
                }
                Navigator.pop(context, v);
              },
              child: const Text('Accept Job'),
            ),
          ],
        ),
      ),
    );
  }

  /// True when [next] shows the same jobs as the list on screen, so a quiet
  /// refresh can skip the rebuild.
  bool _sameJobs(List<ServiceRequest> next) =>
      next.length == _activeRequests.length &&
      Iterable.generate(next.length).every((i) =>
          next[i].id == _activeRequests[i].id &&
          next[i].status == _activeRequests[i].status &&
          next[i].updatedAt == _activeRequests[i].updatedAt);

  Future<void> _loadActiveRequests({bool silent = false}) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!silent) setState(() => _isLoading = true);
    try {
      // First check if mechanic has any active jobs
      final activeJobs = await _serviceRequestService.getMechanicActiveJobs();

      if (activeJobs.isNotEmpty) {
        // Mechanic has active jobs
        if (!mounted || (silent && _sameJobs(activeJobs))) return;
        setState(() {
          _activeRequests = activeJobs;
          _currentRequest = activeJobs.first;
          _isLoading = false;
        });
        return;
      }

      // Jobs are matched against the shop location set in the profile,
      // not the mechanic's GPS. No shop location → only direct requests show.
      final uid = auth.uid;
      final userDoc = uid == null ? null : await auth.getUserById(uid);
      final shop = userDoc?['location'];
      final latitude = shop is Map
          ? double.tryParse('${shop['lat'] ?? shop['latitude']}') ?? 0.0
          : 0.0;
      final longitude = shop is Map
          ? double.tryParse('${shop['lng'] ?? shop['longitude']}') ?? 0.0
          : 0.0;

      final requests = await _serviceRequestService.getNearbyServiceRequests(
        latitude: latitude,
        longitude: longitude,
        radiusKm: 30.0,
      );

      if (!mounted || (silent && _currentRequest == null && _sameJobs(requests))) {
        return;
      }
      setState(() {
        _activeRequests = requests;
        _currentRequest = null; // No active job yet
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading active requests: $e');
      if (!mounted || silent) return; // keep the list on a failed quiet refresh
      setState(() {
        _activeRequests = [];
        _currentRequest = null;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;

    final hasActiveJob = _currentRequest != null;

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
          title: Text(_getAppBarTitle()),
          actions: [
            IconButton(
              icon: Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => themeProvider.toggleTheme(),
            ),
            IconButton(
              icon: CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary.withOpacity(0.1),
                backgroundImage: authProvider.photoUrl != null
                    ? NetworkImage(authProvider.photoUrl!)
                    : authProvider.userProfile?['profile_image_url'] != null
                        ? NetworkImage(
                            authProvider.userProfile!['profile_image_url'])
                        : null,
                child: (authProvider.photoUrl == null &&
                        authProvider.userProfile?['profile_image_url'] == null)
                    ? Text(
                        authProvider.userProfile?['name']
                                    ?.toString()
                                    .isNotEmpty ==
                                true
                            ? authProvider.userProfile!['name']
                                .toString()[0]
                                .toUpperCase()
                            : authProvider.displayName
                                        ?.isNotEmpty ==
                                    true
                                ? authProvider.displayName![0]
                                    .toUpperCase()
                                : authProvider
                                            .email?.isNotEmpty ==
                                        true
                                    ? authProvider.email![0]
                                        .toUpperCase()
                                    : 'M',
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 16),
                      )
                    : null,
              ),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const MechanicProfileScreen()),
              ),
            ),
          ],
        ),
        body: _buildBody(hasActiveJob),
        bottomNavigationBar: MechanicBottomNav(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
        ),
      ),
    );
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 0:
        return 'Dashboard';
      case 1:
        return 'Active Job';
      case 2:
        return 'Chats';
      case 3:
        return 'Service History';
      case 4:
        return 'Profile';
      default:
        return 'MechaLine';
    }
  }

  Widget _buildBody(bool hasActiveJob) {
    switch (_currentIndex) {
      case 0:
        // Dashboard always shows available jobs
        return _buildAvailableJobsView();
      case 1:
        return const MechanicActiveJobScreen();
      case 2:
        return const MechanicChatsListScreen();
      case 3:
        return const MechanicServiceHistoryScreen();
      case 4:
        return const MechanicProfileScreen();
      default:
        return const Center(child: Text('Page not found'));
    }
  }

  Widget _buildAvailableJobsView() {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDarkMode = themeProvider.isDarkMode;

    final profile = authProvider.userProfile;
    final approvalStatus = profile?['approval_status'] ?? 'approved';
    final isPending = approvalStatus == 'pending';

    if (isPending) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.hourglass_top_rounded,
                  size: 64,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Account Pending Approval',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'Your mechanic profile is currently pending admin verification. You will be able to view and accept customer requests within 30km once approved by an admin.',
                style: TextStyle(
                  fontSize: 14,
                  color: isDarkMode ? Colors.white70 : Colors.black54,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() => _currentIndex = 4); // Switch to Profile tab
                },
                icon: const Icon(Icons.person, color: Colors.white),
                label: const Text('View Profile & Status'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoading)
      return const Center(
          child: CircularProgressIndicator(color: AppColors.primary));

    if (_activeRequests.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.work_outline,
                size: 48, color: isDarkMode ? Colors.white30 : Colors.black12),
            const SizedBox(height: 16),
            Text('No available jobs',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Text('Check back later for new service requests within 30km',
                style: TextStyle(
                    fontSize: 14,
                    color: isDarkMode ? Colors.white60 : Colors.black45),
                textAlign: TextAlign.center),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _activeRequests.length,
      itemBuilder: (context, index) {
        final request = _activeRequests[index];
        return Card(
          key: ValueKey(request.id),
          margin: const EdgeInsets.only(bottom: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          color: isDarkMode ? Colors.grey[850] : Colors.white,
          elevation: 2,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.success.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Vehicle Issue',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.success)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(request.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDarkMode ? Colors.white : Colors.black)),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(request.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.white70 : Colors.black54)),
                const SizedBox(height: 8),
                FutureBuilder<Map<String, dynamic>?>(
                  future: _getClientDetails(request.clientId),
                  builder: (context, snapshot) {
                    final clientName = snapshot.data?['name'] ?? 'Client';
                    return Row(children: [
                      Icon(Icons.person,
                          size: 16,
                          color: isDarkMode ? Colors.white60 : Colors.black45),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text('Client: $clientName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                color: isDarkMode
                                    ? Colors.white60
                                    : Colors.black45)),
                      ),
                    ]);
                  },
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.location_on,
                      size: 16,
                      color: isDarkMode ? Colors.white60 : Colors.black45),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                        'Address: ${request.address.isNotEmpty ? request.address : 'N/A'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 12,
                            color:
                                isDarkMode ? Colors.white60 : Colors.black45)),
                  ),
                ]),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.bottomRight,
                  child: ElevatedButton(
                    onPressed: () async {
                      final price = await _askPrice(request);
                      if (price == null || !mounted) return;
                      try {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Accepting job...')),
                        );

                        await _serviceRequestService.acceptServiceRequest(
                          requestId: request.id,
                          estimatedCost: price,
                        );
                        // The price is the first fare proposal; the client
                        // accepts or counters it. The job is ours even if this fails.
                        try {
                          await FareService().submitFare(
                            serviceRequestId: request.id,
                            mechanicId: currentUid!,
                            clientId: request.clientId,
                            amount: price,
                            description: 'Initial quote',
                            byMechanic: true,
                          );
                        } catch (e) {
                          debugPrint('Initial fare failed: $e');
                        }

                        // Remove from list immediately
                        setState(() {
                          _activeRequests
                              .removeWhere((r) => r.id == request.id);
                        });

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Job accepted successfully!')),
                          );

                          // Navigate to active job screen
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MechanicActiveJobScreen(),
                            ),
                          );
                        }
                      } catch (e) {
                        // Another mechanic won it: drop it from this list.
                        final taken = e.toString().contains('already taken');
                        if (taken && mounted) {
                          setState(() => _activeRequests
                              .removeWhere((r) => r.id == request.id));
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(taken
                                    ? 'Job already taken by another mechanic'
                                    : 'Error: $e')),
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Accept Job'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<Map<String, dynamic>?> _getClientDetails(String clientId) async {
    try {
      return await Provider.of<AuthProvider>(context, listen: false)
          .getUserById(clientId);
    } catch (e) {
      debugPrint('Error fetching client details: $e');
      return null;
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
    final isPhoneMissing = phone == null || phone.trim().isEmpty;

    if (isPhoneMissing) {
      _showMandatoryDetailsDialog(isPhoneMissing: isPhoneMissing);
    }
  }

  void _showMandatoryDetailsDialog({required bool isPhoneMissing}) {
    final phoneController = TextEditingController();
    String? errorMessage;
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Required Account Details'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'To continue providing services, please complete your phone number:',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: 'Enter your phone number',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone),
                  ),
                ),
                const SizedBox(height: 12),
                if (isLoading)
                  const CircularProgressIndicator()
                else if (errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ]
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      final phoneVal = phoneController.text.trim();

                      if (phoneVal.isEmpty) {
                        setState(() => errorMessage = 'Phone number is required');
                        return;
                      }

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
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  // Dark mode map style (replace with actual JSON if needed)
  static const String _darkMapStyle = '''
  [
    {"elementType": "geometry","stylers":[{"color":"#212121"}]},
    {"elementType": "labels.icon","stylers":[{"visibility":"off"}]},
    {"elementType": "labels.text.fill","stylers":[{"color":"#757575"}]},
    {"elementType": "labels.text.stroke","stylers":[{"color":"#212121"}]}
  ]
  ''';
}
