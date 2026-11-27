import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/register_screen.dart';
import 'package:mechaline/screens/admin/admin_approvals_screen.dart';
import 'package:mechaline/screens/client/client_dashboard_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_dashboard_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/custom_text_field.dart';
import 'package:mechaline/widgets/app_button.dart';
import 'package:mechaline/widgets/app_logo.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPasswordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();

    final success = await authProvider.login(
      email: _emailController.text.trim(),
      password: _passwordController.text.trim(),
    );

    if (!mounted || !success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(authProvider.error ?? 'Login failed')),
      );
      return;
    }

    if (!mounted) return;

    // Add small delay to allow Firebase to stabilize
    await Future.delayed(const Duration(milliseconds: 500));

    if (!mounted) return;

    try {
      final userType = await authProvider.getUserType().catchError((e) {
        debugPrint('getUserType error: $e');
        return null;
      });

      if (!mounted) return;

      if (userType == AppConstants.userTypeClient) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
        );
      } else if (userType == AppConstants.userTypeMechanic) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
        );
      } else if (userType == AppConstants.userTypeAdmin) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AdminApprovalsScreen()),
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Unable to determine user type')),
          );
        }
      }
    } catch (e) {
      debugPrint('Login navigation error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : AppColors.lightBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 12),

                // Mechaline Logo
                const AppLogo(size: 96),

                const SizedBox(height: 20),

                // Centered Headers (Figma Specs)
                Text(
                  'Sign in',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'Welcome back! sign in to continue to\nMechaline',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
                    height: 1.35,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 28),

                if (authProvider.error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.error.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            authProvider.error!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: authProvider.clearError,
                        )
                      ],
                    ),
                  ),

                // Email Input
                CustomTextField(
                  controller: _emailController,
                  labelText: 'Email',
                  hintText: 'Enter Your Gmail',
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      v == null || v.isEmpty ? 'Enter your email' : null,
                ),

                const SizedBox(height: 16),

                // Password Input
                CustomTextField(
                  controller: _passwordController,
                  labelText: 'Password',
                  hintText: 'Enter Your Password',
                  prefixIcon: Icons.lock_outline,
                  obscureText: !_isPasswordVisible,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _isPasswordVisible
                          ? Icons.visibility
                          : Icons.visibility_off,
                    ),
                    onPressed: () => setState(
                        () => _isPasswordVisible = !_isPasswordVisible),
                  ),
                  validator: (v) =>
                      v == null || v.isEmpty ? 'Enter your password' : null,
                ),

                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _showForgotPasswordDialog(),
                    child: const Text(
                      'Forgot password?',
                      style: TextStyle(
                        color: AppColors.lightTextSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Sign In Primary CTA Pill Button
                AppButton(
                  label: 'Sign In',
                  variant: AppButtonVariant.primary,
                  isLoading: authProvider.isLoading,
                  onPressed: _login,
                ),

                const SizedBox(height: 24),

                // Divider with "or"
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'or',
                        style: TextStyle(
                          color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),

                const SizedBox(height: 20),

                // Google Sign-In Button (Figma Specs)
                OutlinedButton.icon(
                  onPressed: authProvider.isLoading ? null : _signInWithGoogle,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isDarkMode ? AppColors.darkCard : Colors.white,
                    minimumSize: const Size(double.infinity, AppSizes.buttonHeight),
                    side: const BorderSide(color: AppColors.lightBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                    ),
                  ),
                  icon: Image.network(
                    'https://upload.wikimedia.org/wikipedia/commons/5/53/Google_%22G%22_Logo.svg',
                    width: 22,
                    height: 22,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.g_mobiledata_rounded,
                      color: Colors.red,
                      size: 28,
                    ),
                  ),
                  label: Text(
                    'Continue with Google',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDarkMode ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Figma Bottom Link: "Do you have an account? Register"
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Do you have an account? ',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDarkMode ? Colors.white70 : AppColors.textPrimary,
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const RegisterScreen(),
                          ),
                        );
                      },
                      child: const Text(
                        'Register',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _signInWithGoogle() async {
    final authProvider = context.read<AuthProvider>();
    final result = await authProvider.signInWithGoogle();

    if (!mounted) return;

    if (result == null) {
      // User canceled or error occurred
      if (authProvider.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(authProvider.error!)),
        );
      }
      return;
    }

    if (result['isNewUser'] == true) {
      // New user - show user type selection dialog
      _showUserTypeDialog(result);
    } else {
      // Existing user - navigate to dashboard
      final userType = result['userType'];
      if (userType == AppConstants.userTypeClient) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
        );
      } else if (userType == AppConstants.userTypeMechanic) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
        );
      } else if (userType == AppConstants.userTypeAdmin) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AdminApprovalsScreen()),
        );
      }
    }
  }

  void _showUserTypeDialog(Map<String, dynamic> userData) {
    String selectedType = AppConstants.userTypeClient;
    final passwordController = TextEditingController();
    final phoneController = TextEditingController();
    final cnicController = TextEditingController();
    bool obscurePassword = true;
    String? errorMessage;
    bool isLoading = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Complete Your Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Welcome ${userData['name']}!\n\nPlease complete your account details to register:',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                RadioListTile<String>(
                  title: const Text('User (Normal User)'),
                  subtitle: const Text('I need mechanic services'),
                  value: AppConstants.userTypeClient,
                  groupValue: selectedType,
                  onChanged: (value) {
                    setState(() => selectedType = value!);
                  },
                ),
                RadioListTile<String>(
                  title: const Text('Mechanic'),
                  subtitle: const Text('I provide mechanic services'),
                  value: AppConstants.userTypeMechanic,
                  groupValue: selectedType,
                  onChanged: (value) {
                    setState(() => selectedType = value!);
                  },
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Set Password (Optional)',
                    hintText: 'Create a password for email login',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscurePassword ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () {
                        setState(() => obscurePassword = !obscurePassword);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: 'Enter your phone number',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                if (selectedType == AppConstants.userTypeMechanic) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: cnicController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'CNIC Number (Optional)',
                      hintText: 'Enter CNIC without dashes',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.credit_card),
                    ),
                  ),
                ],
                if (isLoading) ...[
                  const SizedBox(height: 12),
                  const CircularProgressIndicator(),
                ] else if (errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMessage!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isLoading ? null : () async {
                // Sign out and close dialog
                await context.read<AuthProvider>().logout();
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isLoading ? null : () async {
                final phone = phoneController.text.trim();
                final password = passwordController.text.trim();
                final cnic = cnicController.text.trim().replaceAll('-', '');

                if (phone.isEmpty) {
                  setState(() {
                    errorMessage = 'Phone number is required';
                  });
                  return;
                }

                Navigator.pop(context);
                final authProvider = context.read<AuthProvider>();
                final success = await authProvider.completeGoogleSignUp(
                  userType: selectedType,
                  phone: phone,
                  password: password.isNotEmpty ? password : null,
                  cnic: cnic.isNotEmpty ? cnic : null,
                );

                if (!mounted) return;

                if (success) {
                  if (selectedType == AppConstants.userTypeClient) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const ClientDashboardScreen()),
                    );
                  } else if (selectedType == AppConstants.userTypeMechanic) {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const MechanicDashboardScreen()),
                    );
                  }
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                        content: Text(authProvider.error ??
                            'Failed to complete profile')),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
              ),
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  void _showForgotPasswordDialog() {
    final emailController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter your email address and we\'ll send you a link to reset your password.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.email),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
              final email = emailController.text.trim();
              if (email.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter your email')),
                );
                return;
              }

              Navigator.pop(context);
              final authProvider = context.read<AuthProvider>();
              final success = await authProvider.resetPassword(email);

              if (mounted) {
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
