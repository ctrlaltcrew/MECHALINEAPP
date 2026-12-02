import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/onboarding_screen.dart';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';

/// Admins only: approve or reject mechanics waiting for review.
/// The database checks the admin role (set_mechanic_approval) and pushes the
/// result to the mechanic.
class AdminApprovalsScreen extends StatefulWidget {
  const AdminApprovalsScreen({super.key});

  @override
  State<AdminApprovalsScreen> createState() => _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends State<AdminApprovalsScreen> {
  late Future<List<Map<String, dynamic>>> _pending = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    fetchProfile(requireUid()).ignore(); // signs out if this account was deleted
    final res = await db
        .from('profiles')
        .select('id, name, phone, shop_name, city, address, kyc_completed, created_at, '
            'private:profile_private(email, cnic, license_number)')
        .eq('user_type', AppConstants.userTypeMechanic)
        .eq('approval_status', 'pending')
        .order('created_at');
    return List<Map<String, dynamic>>.from(res);
  }

  Future<void> _decide(Map<String, dynamic> m, String status) async {
    // The mechanic is told at once and leaves this list, so ask first.
    final action = status == 'approved' ? 'Approve' : 'Reject';
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action ${m['name'] ?? 'this mechanic'}?'),
        content: const Text('They get a notification. You can\'t undo this in the app.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await db.rpc('set_mechanic_approval',
          params: {'p_mechanic_id': m['id'], 'p_status': status});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${m['name'] ?? 'Mechanic'} $status')));
      setState(() => _pending = _load());
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _logout() async {
    await Provider.of<AuthProvider>(context, listen: false).logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const OnboardingScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pending mechanics'),
        actions: [
          IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() => _pending = _load())),
          IconButton(
              tooltip: 'Log out', icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _pending,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.primary));
          }
          if (snap.hasError) {
            return LoadError(snap.error,
                onRetry: () => setState(() => _pending = _load()));
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return const Center(child: Text('No mechanics waiting for approval'));
          }
          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _pending = _load());
              await _pending;
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final m = list[i];
                final priv = m['private'] is Map ? m['private'] as Map : const {};
                final lines = [
                  m['shop_name'], m['address'], m['city'], priv['email'], m['phone'],
                  if ((priv['cnic'] ?? '') != '') 'CNIC: ${priv['cnic']}',
                  if ((priv['license_number'] ?? '') != '') 'License: ${priv['license_number']}',
                ].where((v) => v != null && '$v'.isNotEmpty).join('\n');
                return Card(
                  key: ValueKey(m['id']),
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(m['name'] ?? 'Unnamed',
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(lines),
                        const SizedBox(height: 8),
                        if (m['kyc_completed'] == true)
                          PhotoStrip([
                            'cnic/${m['id']}/front.jpg',
                            'cnic/${m['id']}/back.jpg',
                          ])
                        else
                          const Text('Has not finished their details yet',
                              style: TextStyle(color: AppColors.warning)),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                                onPressed: () => _decide(m, 'rejected'),
                                child: const Text('Reject')),
                            const SizedBox(width: 8),
                            ElevatedButton(
                                onPressed: () => _decide(m, 'approved'),
                                child: const Text('Approve')),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
