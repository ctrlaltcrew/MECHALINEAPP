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
import 'package:mechaline/screens/common/chats_list_screen.dart';
import 'package:mechaline/screens/mechanic/kyc_onboarding_screen.dart';
import 'package:mechaline/screens/common/info_screens.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/mechanic_bottom_nav.dart';

class MechanicDashboardScreen extends StatefulWidget {
  const MechanicDashboardScreen({super.key});

  @override
  State<MechanicDashboardScreen> createState() =>
      _MechanicDashboardScreenState();
}

class _MechanicDashboardScreenState extends State<MechanicDashboardScreen> {
  int _currentIndex = 0;

  final ServiceRequestService _serviceRequestService = ServiceRequestService();
  List<ServiceRequest> _activeRequests = [];
  ServiceRequest? _currentRequest;
  bool _isLoading = true;
  Object? _loadError;
  LatLng? _shop; // where the shop is, for distances
  bool _isAvailable = true;
  bool _accepting = false;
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
      if (mounted) _loadActiveRequests(silent: true);
    }, onError: (_) {});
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
            keyboardType: TextInputType.number,
            inputFormatters: moneyInput,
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
                final v = parseAmount(controller.text);
                if (v == null) {
                  setDialogState(() => error = amountError);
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
    if (!silent) {
      setState(() => _isLoading = _activeRequests.isEmpty && _currentRequest == null);
    }
    try {
      // First check if mechanic has any active jobs
      final activeJobs = await _serviceRequestService.getMechanicActiveJobs();

      if (activeJobs.isNotEmpty) {
        // Mechanic has active jobs
        if (!mounted ||
            (silent && _currentRequest != null && _sameJobs(activeJobs))) {
          return;
        }
        setState(() {
          _activeRequests = activeJobs;
          _currentRequest = activeJobs.first;
          _loadError = null;
          _isLoading = false;
        });
        return;
      }

      // Jobs are matched by the database against the shop location set in the
      // profile, not the mechanic's GPS. No shop location → only direct requests.
      final uid = auth.uid;
      final me = uid == null ? null : await auth.getUserById(uid);
      final shop = me?['location'] as Map?;
      final nextShop = shop == null ? null : LatLng(shop['lat'], shop['lng']);
      final available = me?['is_available'] != false;
      // An admin approved (or rejected) us since the profile was loaded.
      if (me != null &&
          me['approval_status'] != auth.userProfile?['approval_status']) {
        await auth.refreshUserProfile();
      }
      final requests =
          await _serviceRequestService.getNearbyServiceRequests(radiusKm: 30.0);
      if (available != _isAvailable || nextShop != _shop) silent = false;

      if (!mounted || (silent && _currentRequest == null && _sameJobs(requests))) {
        return;
      }
      setState(() {
        _activeRequests = requests;
        _currentRequest = null; // No active job yet
        _shop = nextShop;
        _isAvailable = available;
        _loadError = null;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading active requests: $e');
      if (!mounted || silent) return; // keep the list on a failed quiet refresh
      setState(() {
        _loadError = e;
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
        await confirmExit(context);
      },
      child: Scaffold(
        // Chats has a header of its own
        appBar: _currentIndex == 2 ? null : AppBar(
          automaticallyImplyLeading: false,
          title: Text(_getAppBarTitle()),
          actions: [
            IconButton(
              icon: Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode),
              onPressed: () => themeProvider.toggleTheme(),
            ),
            IconButton(
              tooltip: 'Profile',
              icon: Avatar(
                image: authProvider.userProfile?['profile_image'] ?? authProvider.photoUrl,
                name: authProvider.userProfile?['name'] ?? authProvider.displayName,
                radius: 18,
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
          onTap: (index) {
            setState(() => _currentIndex = index);
            if (index == 0) _loadActiveRequests(silent: true);
          },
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
        return const ChatsListScreen();
      case 3:
        return const MechanicServiceHistoryScreen();
      case 4:
        return const MechanicProfileScreen(embedded: true);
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
    final isRejected = approvalStatus == 'rejected';
    final needsDetails = !isRejected && profile?['kyc_completed'] != true;

    if (approvalStatus != 'approved') {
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
                child: Icon(
                  isRejected ? Icons.block : Icons.hourglass_top_rounded,
                  size: 64,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                isRejected ? 'Account Not Approved' : 'Account Pending Approval',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                isRejected
                    ? 'An admin did not approve your mechanic account, so you can\'t receive jobs. Questions? Write to $supportEmail.'
                    : needsDetails
                    ? 'Tell us about your workshop and add your CNIC photos, so an admin can approve you.'
                    : 'Your mechanic profile is currently pending admin verification. You will be able to view and accept customer requests within 30km once approved by an admin.',
                style: TextStyle(
                  fontSize: 14,
                  color: isDarkMode ? Colors.white70 : Colors.black54,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: needsDetails
                    ? () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const KycOnboardingScreen()))
                    : () => setState(() => _currentIndex = 4), // Profile tab
                icon: const Icon(Icons.person, color: Colors.white),
                label: Text(needsDetails ? 'Complete Your Details' : 'View Profile & Status'),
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

    if (_loadError != null && _activeRequests.isEmpty) {
      return LoadError(_loadError, onRetry: _loadActiveRequests);
    }

    if (_currentRequest != null) {
      final job = _currentRequest!;
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: const Icon(Icons.build_circle, color: AppColors.primary, size: 36),
            title: Text('Your active job: ${job.title}',
                maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('${job.client?.name ?? 'Client'}\n${statusLabel(job.status)}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _currentIndex = 1),
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(16),
          child: Text('New jobs show up here when this one is finished.',
              textAlign: TextAlign.center),
        ),
      ]);
    }

    if (_activeRequests.isEmpty) {
      final offline = !_isAvailable;
      final noShop = _shop == null;
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.work_outline,
                size: 48, color: isDarkMode ? Colors.white30 : Colors.black12),
            const SizedBox(height: 16),
            Text(offline ? 'You are offline' : 'No available jobs',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white70 : Colors.black54)),
            const SizedBox(height: 8),
            Text(
                offline
                    ? 'Turn on "Available" in your profile to get jobs.'
                    : noShop
                        ? 'Set your shop location in your profile to see jobs near you.'
                        : 'Check back later for new service requests within 30km',
                style: TextStyle(
                    fontSize: 14,
                    color: isDarkMode ? Colors.white60 : Colors.black45),
                textAlign: TextAlign.center),
            if (offline || noShop) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                  onPressed: () => setState(() => _currentIndex = 4),
                  child: const Text('Open Profile')),
            ],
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
                    child: Text(
                        request.targetMechanicId != null
                            ? 'Direct request'
                            : request.needsCargo
                                ? 'Cargo / towing'
                                : 'Vehicle issue',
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
                    maxLines: 8, // name and phone take the first four
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14,
                        color: isDarkMode ? Colors.white70 : Colors.black54)),
                const SizedBox(height: 8),
                if (request.needsCargo) ...[
                  Text(
                      'Cargo / towing needed'
                      '${request.cargoDistance == null ? '' : ', about ${request.cargoDistance!.round()} km'}',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accentOrange)),
                  const SizedBox(height: 8),
                ],
                if (request.images?.isNotEmpty == true) ...[
                  PhotoStrip(request.images!),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.location_on,
                      size: 16,
                      color: isDarkMode ? Colors.white60 : Colors.black45),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                        [
                          if (_shop != null)
                            '${distanceLabel(LocationService().calculateDistance(_shop!, LatLng(request.latitude, request.longitude)))} away',
                          if (request.address.isNotEmpty) request.address,
                        ].join(' · '),
                        maxLines: 2,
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
                    onPressed: _accepting ? null : () async {
                      final price = await _askPrice(request);
                      if (price == null || !mounted) return;
                      setState(() => _accepting = true);
                      try {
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

                        if (!mounted) return;
                        showMessage(context, 'Job accepted');
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => const MechanicActiveJobPage()));
                        await _loadActiveRequests(silent: true);
                      } catch (e) {
                        if (!mounted) return;
                        showError(context, e);
                        // Another mechanic won it: drop it from this list.
                        if (e.toString().contains('already taken')) {
                          setState(() => _activeRequests
                              .removeWhere((r) => r.id == request.id));
                        }
                      } finally {
                        if (mounted) setState(() => _accepting = false);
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

  Future<void> _checkProfileRequirements() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    var profile = authProvider.userProfile;
    if (profile == null) {
      profile = await authProvider.fetchUserProfile();
    }
    if (profile == null) return;

    final phone = profile['phone'] as String?;
    final isPhoneMissing = phone == null || phone.trim().isEmpty;

    if (isPhoneMissing && mounted) {
      await requirePhone(context, (phone) => authProvider.updateProfile({'phone': phone}));
    }
  }
}
