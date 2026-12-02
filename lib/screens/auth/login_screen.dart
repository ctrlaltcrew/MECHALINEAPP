import 'package:flutter/material.dart';
import 'package:mechaline/widgets/reset_password_dialog.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/register_screen.dart';
import 'package:mechaline/screens/common/splash_screen.dart';
import 'package:mechaline/screens/mechanic/kyc_onboarding_screen.dart';
import 'package:mechaline/utils/ui_helpers.dart';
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
      password: _passwordController.text, // not trimmed: sign-up doesn't either
    );
    // A failure is shown above the form (authProvider.error).
    if (mounted && success) _goHome(authProvider.userProfile?['user_type']);
  }

  void _goHome(String? userType) {
    final home = homeScreen(userType);
    if (home == null) {
      showMessage(context, 'This account has no role. Please contact support.', error: true);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => home), (_) => false);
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
                  hintText: 'Enter your email',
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
                  hintText: 'Enter your password',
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
                    onPressed: () => showResetPassword(context, _emailController.text.trim()),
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
                  icon: SvgPicture.asset('assets/icons/google.svg', width: 22, height: 22),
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
                      'Don\'t have an account? ',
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

    if (result == null) return; // cancelled, or the error is shown above the form

    if (result['isNewUser'] == true) {
      // New user - show user type selection dialog
      _showUserTypeDialog(result);
    } else {
      _goHome(result['userType']);
    }
  }

  void _showUserTypeDialog(Map<String, dynamic> userData) {
    String selectedType = AppConstants.userTypeClient;
    final passwordController = TextEditingController();
    final phoneController = TextEditingController();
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
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isLoading ? null : () async {
                final phone = phoneController.text.trim();
                final password = passwordController.text;

                if (!isValidPhone(phone)) {
                  setState(() => errorMessage = phoneError);
                  return;
                }
                if (password.isNotEmpty && password.length < 6) {
                  setState(() =>
                      errorMessage = 'The password needs at least 6 characters');
                  return;
                }

                setState(() => isLoading = true);
                final authProvider = this.context.read<AuthProvider>();
                final success = await authProvider.completeGoogleSignUp(
                  userType: selectedType,
                  phone: phone,
                  password: password.isNotEmpty ? password : null,
                );

                if (!context.mounted) return;
                if (!success) {
                  setState(() {
                    isLoading = false;
                    errorMessage = authProvider.error ?? 'Failed to complete profile';
                  });
                  authProvider.clearError();
                  return;
                }
                Navigator.pop(context);
                // Mechanics still have to give their shop and CNIC details.
                if (selectedType == AppConstants.userTypeMechanic) {
                  Navigator.of(this.context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const KycOnboardingScreen()),
                      (_) => false);
                } else {
                  _goHome(selectedType);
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
}
