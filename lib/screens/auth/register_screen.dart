import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/auth/login_screen.dart';
import 'package:mechaline/screens/client/client_dashboard_screen.dart';
import 'package:mechaline/screens/mechanic/mechanic_dashboard_screen.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/custom_text_field.dart';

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
    super.dispose();
  }

  Future<void> _register() async {
    if (_formKey.currentState!.validate()) {
      // Validate mechanic-specific fields
      if (_userType == AppConstants.userTypeMechanic) {
        if (_shopNameController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please enter your shop name'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
        if (_experienceController.text.trim().isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please enter your years of experience'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
        if (_selectedSkills.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please select at least one skill'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
      }

      if (_userType == AppConstants.userTypeMechanic) {
        final cnicVal = _cnicController.text.trim().replaceAll('-', '');
        if (cnicVal.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please enter your CNIC'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
        if (cnicVal.length != 13 || int.tryParse(cnicVal) == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('CNIC must be exactly 13 digits'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }

        // Verify CNIC uniqueness
        try {
          final query = await FirebaseFirestore.instance
              .collection('users')
              .where('cnic', isEqualTo: cnicVal)
              .get();
          if (query.docs.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('This CNIC is already registered to another user'),
                backgroundColor: AppColors.error,
              ),
            );
            return;
          }
        } catch (e) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error validating CNIC: $e'),
              backgroundColor: AppColors.error,
            ),
          );
          return;
        }
      }

      if (!_agreeToTerms) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please agree to the Terms and Conditions'),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }

      final authProvider = Provider.of<AuthProvider>(context, listen: false);

      final success = await authProvider.register(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        phone: _phoneController.text.trim(),
        userType: _userType,
      );

      if (success && mounted) {
        // If mechanic, update additional profile fields
        if (_userType == AppConstants.userTypeMechanic) {
          await authProvider.updateProfile({
            'shop_name': _shopNameController.text.trim(),
            'experience_years':
                int.tryParse(_experienceController.text.trim()) ?? 0,
            'license_number': _licenseController.text.trim(),
            'address': _addressController.text.trim(),
            'cnic': _cnicController.text.trim(),
            'skills': _selectedSkills,
            'is_available': true,
          });
        }

        if (_userType == AppConstants.userTypeClient) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
          );
        } else {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
          );
        }
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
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
      final phone = _phoneController.text.trim();
      final password = _passwordController.text.trim();
      final cnic = _cnicController.text.trim().replaceAll('-', '');

      final isPhoneMissing = phone.isEmpty;
      final isCnicMissing = _userType == AppConstants.userTypeMechanic && cnic.isEmpty;

      if (isPhoneMissing || isCnicMissing) {
        _showCompleteProfileDialog(result);
      } else {
        // If they provided a CNIC, verify uniqueness first
        if (_userType == AppConstants.userTypeMechanic) {
          if (cnic.length != 13 || int.tryParse(cnic) == null) {
            _showCompleteProfileDialog(result);
            return;
          }
          try {
            final query = await FirebaseFirestore.instance
                .collection('users')
                .where('cnic', isEqualTo: cnic)
                .get();
            if (query.docs.isNotEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('This CNIC is already registered to another user'),
                  backgroundColor: AppColors.error,
                ),
              );
              _showCompleteProfileDialog(result);
              return;
            }
          } catch (_) {
            _showCompleteProfileDialog(result);
            return;
          }
        }

        final success = await authProvider.completeGoogleSignUp(
          userType: _userType,
          phone: phone,
          password: password.isNotEmpty ? password : null,
          cnic: _userType == AppConstants.userTypeMechanic ? cnic : null,
        );

        if (!mounted) return;

        if (success) {
          if (_userType == AppConstants.userTypeClient) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
            );
          } else {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
            );
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(authProvider.error ?? 'Failed to complete signup')),
          );
        }
      }
    } else {
      // Existing user - navigate to dashboard
      final userType = result['userType'];
      if (userType == AppConstants.userTypeClient) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
        );
      } else if (userType == AppConstants.userTypeMechanic) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
        );
      }
    }
  }

  void _showCompleteProfileDialog(Map<String, dynamic> userData) {
    final passwordController = TextEditingController(text: _passwordController.text);
    final phoneController = TextEditingController(text: _phoneController.text);
    final cnicController = TextEditingController(text: _cnicController.text);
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
                  'Welcome ${userData['name']}!\n\nPlease enter your details to complete registration:',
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
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                if (_userType == AppConstants.userTypeMechanic) ...[
                  TextField(
                    controller: cnicController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '13-Digit CNIC',
                      hintText: 'Enter CNIC without dashes',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.credit_card),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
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

                if (_userType == AppConstants.userTypeMechanic) {
                  if (cnic.isEmpty) {
                    setState(() {
                      errorMessage = 'CNIC is required';
                    });
                    return;
                  }
                  if (cnic.length != 13 || int.tryParse(cnic) == null) {
                    setState(() {
                      errorMessage = 'CNIC must be exactly 13 digits';
                    });
                    return;
                  }

                  // Verify CNIC uniqueness
                  setState(() {
                    isLoading = true;
                    errorMessage = null;
                  });

                  try {
                    final query = await FirebaseFirestore.instance
                        .collection('users')
                        .where('cnic', isEqualTo: cnic)
                        .get();
                    if (query.docs.isNotEmpty) {
                      setState(() {
                        isLoading = false;
                        errorMessage = 'This CNIC is already registered to another user';
                      });
                      return;
                    }
                  } catch (e) {
                    setState(() {
                      isLoading = false;
                      errorMessage = 'Error checking CNIC: $e';
                    });
                    return;
                  }
                }

                Navigator.pop(context);
                final authProvider = context.read<AuthProvider>();
                final success = await authProvider.completeGoogleSignUp(
                  userType: _userType,
                  phone: phone,
                  password: password.isNotEmpty ? password : null,
                  cnic: _userType == AppConstants.userTypeMechanic ? cnic : null,
                );

                if (!mounted) return;

                if (success) {
                  if (_userType == AppConstants.userTypeClient) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                          builder: (_) => const ClientDashboardScreen()),
                    );
                  } else {
                    Navigator.of(context).pushReplacement(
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
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserTypeCard({
    required String label,
    required IconData icon,
    required bool isSelected,
    required bool isDarkMode,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primary
            : (isDarkMode ? AppColors.darkCard : AppColors.lightCard),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected
              ? AppColors.primary
              : (isDarkMode ? AppColors.darkBorder : AppColors.lightBorder),
        ),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 32,
            color: isSelected
                ? Colors.white
                : (isDarkMode ? Colors.white70 : Colors.black54),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? Colors.white
                  : (isDarkMode ? Colors.white70 : Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Account'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Join MechaLine',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Create an account to get started',
                  style: TextStyle(
                    fontSize: 16,
                    color: isDarkMode ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 32),

                if (authProvider.error != null)
                  Container(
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
                if (authProvider.error != null) const SizedBox(height: 16),

                Text(
                  'I am a:',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDarkMode ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _userType = AppConstants.userTypeClient;
                        }),
                        child: _buildUserTypeCard(
                          label: 'Client',
                          icon: Icons.person,
                          isSelected: _userType == AppConstants.userTypeClient,
                          isDarkMode: isDarkMode,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _userType = AppConstants.userTypeMechanic;
                        }),
                        child: _buildUserTypeCard(
                          label: 'Mechanic',
                          icon: Icons.build,
                          isSelected:
                              _userType == AppConstants.userTypeMechanic,
                          isDarkMode: isDarkMode,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Name, Email, Phone, Password fields
                CustomTextField(
                  controller: _nameController,
                  labelText: 'Full Name',
                  hintText: 'Enter your full name',
                  prefixIcon: Icons.person_outline,
                  validator: (v) =>
                      v == null || v.isEmpty ? 'Please enter your name' : null,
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
                    final emailRegex =
                        RegExp(r'^[\w\.\-]+@([\w\-]+\.)+[\w\-]{2,4}$');
                    if (!emailRegex.hasMatch(v)) {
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
                  validator: (v) => v == null || v.isEmpty
                      ? 'Please enter your phone number'
                      : null,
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
                      color: isDarkMode ? Colors.white : Colors.black,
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
                      // Remove hyphens for validation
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
                  const SizedBox(height: 16),
                  Text(
                    'Select Your Skills *',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isDarkMode ? Colors.white : Colors.black87,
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
                        selectedColor: AppColors.primary,
                        checkmarkColor: Colors.white,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : (isDarkMode ? Colors.white : Colors.black87),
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
                        activeColor: AppColors.primary,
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
                            color: isDarkMode ? Colors.white70 : Colors.black54,
                          ),
                          children: [
                            TextSpan(
                              text: 'Terms and Conditions',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                              // Add gesture recognizer here if needed
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                // Register button
                ElevatedButton(
                  onPressed: authProvider.isLoading ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    minimumSize: const Size(double.infinity, 56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    disabledBackgroundColor: AppColors.lightBackground,
                  ),
                  child: authProvider.isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Create Account',
                          style: TextStyle(fontSize: 18),
                        ),
                ),
                const SizedBox(height: 24),

                // Divider with "OR"
                Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'OR',
                        style: TextStyle(
                          color: isDarkMode ? Colors.white70 : Colors.black54,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
                const SizedBox(height: 24),

                // Google Sign-In Button
                OutlinedButton.icon(
                  onPressed: authProvider.isLoading ? null : _signInWithGoogle,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 56),
                    side: BorderSide(
                      color: isDarkMode ? Colors.white38 : Colors.black26,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Center(
                      child: Text(
                        'G',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue[700],
                        ),
                      ),
                    ),
                  ),
                  label: Text(
                    'Continue with Google',
                    style: TextStyle(
                      fontSize: 16,
                      color: isDarkMode ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Login link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Already have an account? ',
                      style: TextStyle(
                        color: isDarkMode ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LoginScreen(),
                          ),
                        );
                      },
                      child: Text(
                        'Login',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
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
