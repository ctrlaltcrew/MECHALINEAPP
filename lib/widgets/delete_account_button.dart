import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/utils/app_routes.dart';
import 'package:mechaline/utils/constants.dart';

/// "Delete my account" with a confirmation, for both profile screens.
class DeleteAccountButton extends StatelessWidget {
  const DeleteAccountButton({super.key});

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
            'Your profile, jobs, reviews, payments and the messages you sent will be '
            'permanently deleted. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final auth = context.read<AuthProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await deleteMyAccount();
    } catch (e) {
      debugPrint('Delete account failed: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not delete your account. Check your connection and try again.')));
      return;
    }
    await auth.logout();
    nav.pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
    messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: () => _delete(context),
        icon: Icon(Icons.delete_forever, color: AppColors.error),
        label: Text('Delete my account', style: TextStyle(color: AppColors.error)),
        style: TextButton.styleFrom(minimumSize: const Size(double.infinity, 48)),
      );
}
