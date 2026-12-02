import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';

/// Email first, then the 6-digit code from the email. A correct code signs in
/// for recovery and main.dart asks for the new password.
void showResetPassword(BuildContext context, String address) {
  final email = TextEditingController(text: address);
  final code = TextEditingController();
  final auth = context.read<AuthProvider>();
  var sent = false, busy = false;
  String? error;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDialog) {
        Future<void> submit() async {
          final value = sent ? code.text.trim() : email.text.trim();
          if (value.isEmpty) {
            setDialog(() => error = sent ? 'Enter the code' : 'Enter your email');
            return;
          }
          setDialog(() {
            busy = true;
            error = null;
          });
          final ok = sent
              ? await auth.verifyResetCode(email.text.trim(), value)
              : await auth.resetPassword(value);
          final failure = auth.error;
          auth.clearError(); // shown here, not behind the dialog
          if (!dialogContext.mounted) return;
          if (ok && sent) {
            Navigator.of(dialogContext).pop();
            return;
          }
          setDialog(() {
            busy = false;
            sent = sent || ok;
            error = ok ? null : failure ?? 'Something went wrong. Please try again.';
          });
        }

        return AlertDialog(
          title: const Text('Reset Password'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  sent
                      ? 'We emailed ${email.text.trim()}. Type the 6-digit code from the '
                          'email here, or open its link on this phone.'
                      : 'Enter your email address and we\'ll send you a code to reset '
                          'your password.',
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: ValueKey(sent),
                  controller: sent ? code : email,
                  enabled: !busy,
                  autofocus: true,
                  keyboardType:
                      sent ? TextInputType.number : TextInputType.emailAddress,
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: sent ? 'Code' : 'Email',
                    errorText: error,
                    errorMaxLines: 3,
                    prefixIcon: Icon(sent ? Icons.pin_outlined : Icons.email),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'Please wait…' : (sent ? 'Continue' : 'Send code')),
            ),
          ],
        );
      },
    ),
  );
}
