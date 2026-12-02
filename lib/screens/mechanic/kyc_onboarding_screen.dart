import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/mechanic/mechanic_dashboard_screen.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/cnic_photos.dart';
import 'package:mechaline/widgets/app_button.dart';
import 'package:mechaline/widgets/custom_text_field.dart';

class KycOnboardingScreen extends StatefulWidget {
  const KycOnboardingScreen({super.key});

  @override
  State<KycOnboardingScreen> createState() => _KycOnboardingScreenState();
}

class _KycOnboardingScreenState extends State<KycOnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentStep = 0;

  // Step 1: Personal Info Controllers
  final _fullNameController = TextEditingController();
  final _cnicController = TextEditingController();
  final _dobController = TextEditingController();
  final _whatsappController = TextEditingController();
  String _selectedGender = 'Male';

  // Step 2: Business Info Controllers
  final _workshopNameController = TextEditingController();
  final _shopLocationController = TextEditingController();
  final _distanceController = TextEditingController();
  final _experienceController = TextEditingController();
  final _cityController = TextEditingController();

  final List<String> _selectedServices = [];
  final List<String> _availableServices = [
    'General Mechanic',
    'Auto Electrician',
    'Tyre & Alignment',
    'AC Specialist',
    'Engine Specialist',
    'Transmission Expert',
    'Denting & Painting',
    'Multi Service',
    'Health Checkup',
  ];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  void _loadInitialData() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final profile = authProvider.userProfile;
    if (profile != null) {
      if (profile['name'] != null) {
        _fullNameController.text = profile['name'].toString();
      }
      if (profile['phone'] != null) {
        _whatsappController.text = profile['phone'].toString();
      }
      if (profile['cnic'] != null) {
        _cnicController.text = profile['cnic'].toString();
      }
      if (profile['shop_name'] != null) {
        _workshopNameController.text = profile['shop_name'].toString();
      }
      if (profile['experience_years'] != null) {
        _experienceController.text = profile['experience_years'].toString();
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _fullNameController.dispose();
    _cnicController.dispose();
    _dobController.dispose();
    _whatsappController.dispose();
    _workshopNameController.dispose();
    _shopLocationController.dispose();
    _distanceController.dispose();
    _experienceController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  File? _cnicFront;
  File? _cnicBack;
  bool _saving = false;

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final format = DateFormat('dd/MM/yyyy');
    final d = await showDatePicker(
      context: context,
      initialDate: format.tryParse(_dobController.text) ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 90),
      lastDate: DateTime(now.year - 18, now.month, now.day),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (d != null) _dobController.text = format.format(d);
  }

  String? _personalProblem() {
    if (_fullNameController.text.trim().isEmpty) return 'Please enter your name';
    if (!RegExp(r'^\d{13}$').hasMatch(_cnicController.text.replaceAll('-', '').trim())) {
      return 'CNIC must be 13 digits';
    }
    if (!isValidPhone(_whatsappController.text)) return phoneError;
    if (_cnicFront == null || _cnicBack == null) {
      return 'Please add photos of your CNIC front and back';
    }
    return null;
  }

  String? _businessProblem() {
    if (_workshopNameController.text.trim().isEmpty) return 'Please enter your workshop name';
    if (_shopLocationController.text.trim().isEmpty) return 'Please enter your shop address';
    if (int.tryParse(_experienceController.text.trim()) == null) {
      return 'Please enter your years of experience';
    }
    if (_selectedServices.isEmpty) return 'Please select at least one service';
    return null;
  }

  Future<void> _submitKyc() async {
    final problem = _businessProblem();
    if (problem != null) {
      showMessage(context, problem, error: true);
      return;
    }
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    setState(() => _saving = true);
    try {
      // Jobs are matched against the shop's position: the typed address, or
      // where the phone is now.
      final location = LocationService();
      final found = await location.findAddress(
          '${_shopLocationController.text.trim()}, ${_cityController.text.trim()}');
      Map<String, dynamic>? shop;
      if (found != null) {
        shop = {'lat': found.latitude, 'lng': found.longitude};
      } else {
        try {
          final here = await location.getCurrentLocation();
          shop = {'lat': here.latitude, 'lng': here.longitude};
        } on LocationOff catch (e) {
          debugPrint('No shop position: $e'); // can be set in the profile
        }
      }
      await uploadCnicPhotos(_cnicFront!, _cnicBack!);
      await authProvider.updateProfile({
        'name': _fullNameController.text.trim(),
        'cnic': _cnicController.text.trim(),
        'dob': _dobController.text.trim(),
        'gender': _selectedGender,
        'whatsapp': _whatsappController.text.trim(),
        'shop_name': _workshopNameController.text.trim(),
        'address': _shopLocationController.text.trim(),
        'max_distance_km':
            (double.tryParse(_distanceController.text.trim()) ?? 15).clamp(1, 30).round(),
        'experience_years': int.parse(_experienceController.text.trim()),
        'city': _cityController.text.trim(),
        'skills': _selectedServices,
        'kyc_completed': true,
        if (shop != null) 'location': shop,
        // approval_status is intentionally NOT set here — admin controls it
      });
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MechanicDashboardScreen()),
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : AppColors.lightBackground,
      appBar: AppBar(
        title: Text(_currentStep == 0 ? 'Personal Details' : 'Business Details'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top Step Progress Indicator (Figma Specs)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: _buildStepChip(
                      label: 'Personal',
                      isActive: _currentStep >= 0,
                      isDarkMode: isDarkMode,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStepChip(
                      label: 'Business',
                      isActive: _currentStep >= 1,
                      isDarkMode: isDarkMode,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (step) => setState(() => _currentStep = step),
                children: [
                  _buildKycStep1(isDarkMode),
                  _buildKycStep2(isDarkMode),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStepChip({
    required String label,
    required bool isActive,
    required bool isDarkMode,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isActive ? AppColors.primaryButton : (isDarkMode ? AppColors.darkCard : Colors.white),
        borderRadius: BorderRadius.circular(AppRadius.buttonPill),
        border: Border.all(
          color: isActive ? AppColors.primaryButton : AppColors.lightBorder,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: isActive ? Colors.white : (isDarkMode ? Colors.white70 : AppColors.textPrimary),
        ),
      ),
    );
  }

  // Figma Frame KYC 1
  Widget _buildKycStep1(bool isDarkMode) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Personal Information',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Fill in the required fields to continue',
            style: TextStyle(
              fontSize: 14,
              color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 24),
          CustomTextField(
            controller: _fullNameController,
            labelText: 'Full Name',
            hintText: 'Enter your full name',
            prefixIcon: Icons.person_outline,
          ),
          const SizedBox(height: 16),
          CustomTextField(
            controller: _cnicController,
            labelText: 'CNIC',
            hintText: '3xxxx-xxxxxxx-x',
            prefixIcon: Icons.credit_card_outlined,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 16),
          CustomTextField(
            controller: _dobController,
            labelText: 'Date of birth',
            hintText: 'DD/MM/YYYY',
            prefixIcon: Icons.calendar_today_outlined,
            readOnly: true,
            onTap: _pickDob,
          ),
          const SizedBox(height: 16),
          Text(
            'Gender',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDarkMode ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('Male')),
                  selected: _selectedGender == 'Male',
                  onSelected: (val) => setState(() => _selectedGender = 'Male'),
                  selectedColor: AppColors.primaryButton,
                  labelStyle: TextStyle(
                    color: _selectedGender == 'Male' ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ChoiceChip(
                  label: const Center(child: Text('Female')),
                  selected: _selectedGender == 'Female',
                  onSelected: (val) => setState(() => _selectedGender = 'Female'),
                  selectedColor: AppColors.primaryButton,
                  labelStyle: TextStyle(
                    color: _selectedGender == 'Female' ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CustomTextField(
            controller: _whatsappController,
            labelText: 'WhatsApp Number',
            hintText: '+92 3xxxx-xxxxxxx',
            prefixIcon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 16),
          const Text('CNIC Photos', style: TextStyle(fontWeight: FontWeight.w500)),
          const SizedBox(height: 8),
          CnicPhotos(
            front: _cnicFront,
            back: _cnicBack,
            onFront: (f) => setState(() => _cnicFront = f),
            onBack: (f) => setState(() => _cnicBack = f),
          ),
          const SizedBox(height: 32),
          AppButton(
            label: 'Continue',
            variant: AppButtonVariant.primary,
            onPressed: () {
              final problem = _personalProblem();
              if (problem != null) {
                showMessage(context, problem, error: true);
                return;
              }
              _pageController.nextPage(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
              );
            },
          ),
        ],
      ),
    );
  }

  // Figma Frame KYC 2
  Widget _buildKycStep2(bool isDarkMode) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Business Details',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Fill in the required fields to continue',
            style: TextStyle(
              fontSize: 14,
              color: isDarkMode ? Colors.white70 : AppColors.lightTextSecondary,
            ),
          ),
          const SizedBox(height: 24),
          CustomTextField(
            controller: _workshopNameController,
            labelText: 'Workshop / Garage Name',
            hintText: 'e.g. Auto Spot',
            prefixIcon: Icons.store_outlined,
          ),
          const SizedBox(height: 16),
          CustomTextField(
            controller: _shopLocationController,
            labelText: 'Shop Location',
            hintText: 'Johar Town, Lahore',
            prefixIcon: Icons.location_on_outlined,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: CustomTextField(
                  controller: _experienceController,
                  labelText: 'Experience (Years)',
                  hintText: 'e.g. 5',
                  prefixIcon: Icons.work_outline,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CustomTextField(
                  controller: _distanceController,
                  labelText: 'Radius (km)',
                  hintText: '15',
                  prefixIcon: Icons.navigation_outlined,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CustomTextField(
            controller: _cityController,
            labelText: 'City',
            hintText: 'Lahore',
            prefixIcon: Icons.location_city_outlined,
          ),
          const SizedBox(height: 20),
          Text(
            'Services',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: isDarkMode ? Colors.white : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _availableServices.map((service) {
              final isSelected = _selectedServices.contains(service);
              return FilterChip(
                label: Text(service),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedServices.add(service);
                    } else {
                      _selectedServices.remove(service);
                    }
                  });
                },
                showCheckmark: false,
                selectedColor: AppColors.primaryButton,
                labelStyle: TextStyle(
                  color: isSelected
                      ? Colors.white
                      : (isDarkMode ? Colors.white : AppColors.textPrimary),
                  fontWeight: FontWeight.w500,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Back',
                  variant: AppButtonVariant.outline,
                  onPressed: () {
                    _pageController.previousPage(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                    );
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: AppButton(
                  label: 'Complete',
                  variant: AppButtonVariant.primary,
                  isLoading: _saving,
                  onPressed: _submitKyc,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
