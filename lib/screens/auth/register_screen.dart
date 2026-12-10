import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/login_screen.dart';
import 'package:mechaline/screens/common/info_screens.dart';
import 'package:mechaline/screens/common/splash_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/custom_text_field.dart';
import 'package:mechaline/widgets/app_logo.dart';
import 'package:mechaline/widgets/cnic_photos.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/services/location_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Mechanic-specific fields
  final _shopNameController = TextEditingController();
  final _experienceController = TextEditingController();
  final _licenseController = TextEditingController();
  final _addressController = TextEditingController();
  final _cnicController = TextEditingController();

  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  String _userType = AppConstants.userTypeClient;
  bool _agreeToTerms = false;
  List<String> _selectedSkills = [];

  // CNIC photo uploads
  File? _cnicFrontImage;
  File? _cnicBackImage;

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
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _shopNameController.dispose();
    _experienceController.dispose();
    _licenseController.dispose();
    _addressController.dispose();
    _cnicController.dispose();
    _openTerms.dispose();
    _openPrivacy.dispose();
    super.dispose();
  }

  late final _openTerms = TapGestureRecognizer()
    ..onTap = () => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const InfoPage.terms()));
  late final _openPrivacy = TapGestureRecognizer()
    ..onTap = () => Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const InfoPage.privacy()));

  TextSpan _link(String text, TapGestureRecognizer recognizer) => TextSpan(
        text: text,
        recognizer: recognizer,
        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
      );

  bool _locating = false; // the shop location lookup can take ~10 s

  Future<void> _register() async {
    // Scroll to the first field that needs fixing; the form is long.
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context,
          alignment: 0.2, duration: const Duration(milliseconds: 300));
      return;
    }
    final isMechanic = _userType == AppConstants.userTypeMechanic;
    final problem = isMechanic && (_cnicFrontImage == null || _cnicBackImage == null)
        ? 'Please add photos of your CNIC front and back'
        : isMechanic && _selectedSkills.isEmpty
            ? 'Please select at least one skill'
            : !_agreeToTerms
                ? 'Please agree to the Terms and Conditions'
                : null;
    if (problem != null) {
      showMessage(context, problem, error: true);
      return;
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Asked before creating the account, so the shop has a location from the start.
    Map<String, dynamic>? shopLocation;
    if (isMechanic) {
      setState(() => _locating = true);
      try {
        final here = await LocationService().getCurrentLocation();
        shopLocation = {'lat': here.latitude, 'lng': here.longitude};
      } catch (e) {
        debugPrint('Location fetch at registration failed: $e');
      }
      if (!mounted) return;
      setState(() => _locating = false);
    }

    final success = await authProvider.register(
      name: _nameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text,
      phone: _phoneController.text.trim(),
      userType: _userType,
    );
    if (!mounted) return;
    if (!success) {
      // The error box sits at the top of a long form, out of sight from this button.
      showMessage(context, authProvider.error ?? 'Sign up failed. Please try again.', error: true);
      return;
    }

    if (isMechanic) {
      // The account exists now. If this part fails the dashboard asks for the
      // details again (kyc_completed stays false).
      try {
        await uploadCnicPhotos(_cnicFrontImage!, _cnicBackImage!);
        await authProvider.updateProfile({
          'shop_name': _shopNameController.text.trim(),
          'experience_years': int.tryParse(_experienceController.text.trim()) ?? 0,
          'license_number': _licenseController.text.trim(),
          'address': _addressController.text.trim(),
          'cnic': _cnicController.text.trim(),
          'skills': _selectedSkills,
          'kyc_completed': true,
          if (shopLocation != null) 'location': shopLocation,
        });
      } catch (e) {
        debugPrint('Saving mechanic details failed: $e');
      }
      if (!mounted) return;
    }
    _goHome(_userType);
  }

  void _goHome(String? userType) {
    final home = homeScreen(userType);
    if (home != null) {
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => home), (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : AppColors.lightBackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 12),

                // Mechaline Logo
                const AppLogo(size: 96),

                const SizedBox(height: 20),

                Text(
                  'Sign Up',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  'Fill your information or continue with your social account',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),

                // Role Toggle Pill (User vs Mechanic)
                Container(
                  height: 48,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: isDarkMode ? AppColors.darkCard : Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                    border: Border.all(color: AppColors.lightBorder),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _userType = AppConstants.userTypeClient;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _userType == AppConstants.userTypeClient
                                  ? AppColors.primaryButton
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                            ),
                            child: Text(
                              'User',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _userType == AppConstants.userTypeClient
                                    ? Colors.white
                                    : (isDarkMode ? Colors.white70 : AppColors.textPrimary),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _userType = AppConstants.userTypeMechanic;
                          }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _userType == AppConstants.userTypeMechanic
                                  ? AppColors.primaryButton
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                            ),
                            child: Text(
                              'Mechanic',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: _userType == AppConstants.userTypeMechanic
                                    ? Colors.white
                                    : (isDarkMode ? Colors.white70 : AppColors.textPrimary),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                if (authProvider.error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.error.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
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
                          icon: const Icon(Icons.close,
                              color: AppColors.error, size: 20),
                          onPressed: () {
                            authProvider.clearError();
                          },
                        ),
                      ],
                    ),
                  ),

                // Name, Email, Phone, Password fields
                CustomTextField(
                  controller: _nameController,
                  labelText: 'Full Name',
                  hintText: 'Enter your full name',
                  prefixIcon: Icons.person_outline,
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Please enter your name' : null,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _emailController,
                  labelText: 'Email',
                  hintText: 'Enter your email',
                  prefixIcon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) {
                    if (v == null || v.isEmpty)
                      return 'Please enter your email';
                    if (!RegExp(r'^\S+@\S+\.\S{2,}$').hasMatch(v.trim())) {
                      return 'Please enter a valid email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _phoneController,
                  labelText: 'Phone Number',
                  hintText: 'Enter your phone number',
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: (v) => isValidPhone(v ?? '') ? null : phoneError,
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _passwordController,
                  labelText: 'Password',
                  hintText: 'Enter your password',
                  prefixIcon: Icons.lock_outline,
                  obscureText: !_isPasswordVisible,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _isPasswordVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: Colors.grey,
                    ),
                    onPressed: () => setState(
                        () => _isPasswordVisible = !_isPasswordVisible),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty)
                      return 'Please enter your password';
                    if (v.length < 6)
                      return 'Password must be at least 6 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                CustomTextField(
                  controller: _confirmPasswordController,
                  labelText: 'Confirm Password',
                  hintText: 'Confirm your password',
                  prefixIcon: Icons.lock_outline,
                  obscureText: !_isConfirmPasswordVisible,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _isConfirmPasswordVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: Colors.grey,
                    ),
                    onPressed: () => setState(() =>
                        _isConfirmPasswordVisible = !_isConfirmPasswordVisible),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty)
                      return 'Please confirm your password';
                    if (v != _passwordController.text)
                      return 'Passwords do not match';
                    return null;
                  },
                ),

                // Mechanic-specific fields
                if (_userType == AppConstants.userTypeMechanic) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Professional Information',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDarkMode ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _shopNameController,
                    labelText: 'Shop/Business Name *',
                    hintText: 'Enter your shop name',
                    prefixIcon: Icons.store_outlined,
                    validator: (v) => v == null || v.isEmpty
                        ? 'Please enter your shop name'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _experienceController,
                    labelText: 'Years of Experience *',
                    hintText: 'Enter years of experience',
                    prefixIcon: Icons.work_outline,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.isEmpty)
                        return 'Please enter years of experience';
                      if (int.tryParse(v) == null)
                        return 'Please enter a valid number';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _licenseController,
                    labelText: 'Business License Number (Optional)',
                    hintText: 'Enter license number',
                    prefixIcon: Icons.badge_outlined,
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _cnicController,
                    labelText: 'CNIC Number *',
                    hintText: 'e.g., 12345-1234567-1',
                    prefixIcon: Icons.credit_card_outlined,
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      if (v == null || v.isEmpty)
                        return 'Please enter your CNIC number';
                      final cnic = v.replaceAll('-', '');
                      if (cnic.length != 13) return 'CNIC must be 13 digits';
                      if (int.tryParse(cnic) == null)
                        return 'CNIC must contain only numbers';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: _addressController,
                    labelText: 'Shop Address (Optional)',
                    hintText: 'Enter your shop address',
                    prefixIcon: Icons.location_on_outlined,
                    maxLines: 2,
                  ),
                  const SizedBox(height: 20),

                  // CNIC Photo Upload Section
                  Text(
                    'CNIC Photos *',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDarkMode ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Upload clear photos of your CNIC front and back',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDarkMode ? Colors.white54 : AppColors.lightTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  CnicPhotos(
                    front: _cnicFrontImage,
                    back: _cnicBackImage,
                    onFront: (f) => setState(() => _cnicFrontImage = f),
                    onBack: (f) => setState(() => _cnicBackImage = f),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Select Your Skills *',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isDarkMode ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableSkills.map((skill) {
                      final isSelected = _selectedSkills.contains(skill);
                      return FilterChip(
                        label: Text(skill),
                        selected: isSelected,
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedSkills.add(skill);
                            } else {
                              _selectedSkills.remove(skill);
                            }
                          });
                        },
                        showCheckmark: false, // it would push the other chips sideways
                        selectedColor: AppColors.primaryButton,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (isDarkMode ? Colors.white : AppColors.textPrimary),
                        ),
                      );
                    }).toList(),
                  ),
                ],

                const SizedBox(height: 24),

                // Terms and conditions
                Row(
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: _agreeToTerms,
                        onChanged: (value) {
                          setState(() {
                            _agreeToTerms = value ?? false;
                          });
                        },
                        activeColor: AppColors.primaryButton,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: 'I agree to the ',
                          style: TextStyle(
                            color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
                          ),
                          children: [
                            _link('Terms and Conditions', _openTerms),
                            const TextSpan(text: ' and the '),
                            _link('Privacy Policy', _openPrivacy),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Register button
                ElevatedButton(
                  onPressed: authProvider.isLoading || _locating ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryButton,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, AppSizes.buttonHeight),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.buttonPill),
                    ),
                    textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  child: authProvider.isLoading || _locating
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Sign Up'),
                ),
                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Already have an account? ',
                      style: TextStyle(
                        color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LoginScreen(),
                        ),
                      ),
                      child: const Text(
                        'Sign In',
                        style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
