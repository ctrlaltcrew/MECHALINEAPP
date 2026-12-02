import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:mechaline/models/user.dart' as app_models;
import 'package:mechaline/providers/auth_provider.dart';
import 'package:mechaline/screens/client/client_dashboard_screen.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';
import 'package:mechaline/widgets/location_off_banner.dart';

class ClientRequestServiceScreen extends StatefulWidget {
  final app_models.User? targetMechanic;
  final List<String>? preselectedServices;
  final bool needsCargo;

  const ClientRequestServiceScreen({
    super.key,
    this.targetMechanic,
    this.preselectedServices,
    this.needsCargo = false,
  });

  @override
  State<ClientRequestServiceScreen> createState() =>
      _ClientRequestServiceScreenState();
}

class _ClientRequestServiceScreenState
    extends State<ClientRequestServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _titleController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  GoogleMapController? _mapController;
  List<File> _selectedImages = [];
  DateTime? _scheduledTime;
  bool _isScheduled = false;
  late bool _needsCargo = widget.needsCargo;
  final _distanceController = TextEditingController();
  bool _submitting = false;
  // The address text that belongs to the pin; other text was typed by the client.
  String? _pinAddress;

  LatLng? _currentLocation;
  Set<Marker> _markers = {};
  BitmapDescriptor? _wrenchPinIcon;

  @override
  void initState() {
    super.initState();
    _initLocation();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final profile = authProvider.userProfile;
      if (profile != null) {
        final name = profile['name']?.toString() ?? '';
        final phone = profile['phone']?.toString() ?? '';
        if (_nameController.text.isEmpty && name.isNotEmpty) {
          _nameController.text = name;
        }
        if (_phoneController.text.isEmpty && phone.isNotEmpty) {
          _phoneController.text = phone;
        }
      }
    });

    if (widget.preselectedServices != null && widget.preselectedServices!.isNotEmpty) {
      _titleController.text = widget.preselectedServices!.first;
      _descriptionController.text =
          'Selected Services:\n' + widget.preselectedServices!.map((s) => '• $s').join('\n');
    } else if (widget.targetMechanic != null) {
      final shopName = widget.targetMechanic!.shopName?.isNotEmpty == true
          ? widget.targetMechanic!.shopName!
          : widget.targetMechanic!.name;
      _titleController.text = 'Service Request for $shopName';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _distanceController.dispose();
    _titleController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<BitmapDescriptor> _createCustomWrenchPinIcon() async {
    final pictureRecorder = ui.PictureRecorder();
    final canvas = Canvas(pictureRecorder);

    final bgPaint = Paint()
      ..color = const Color(0xFF1E1E1E)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(40, 40), 36, bgPaint);

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawCircle(const Offset(40, 40), 36, borderPaint);

    final textPainter = TextPainter(textDirection: ui.TextDirection.ltr);
    textPainter.text = TextSpan(
      text: String.fromCharCode(Icons.build_rounded.codePoint),
      style: TextStyle(
        fontSize: 34,
        fontFamily: Icons.build_rounded.fontFamily,
        package: Icons.build_rounded.fontPackage,
        color: Colors.white,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(40 - textPainter.width / 2, 40 - textPainter.height / 2),
    );

    final img = await pictureRecorder.endRecording().toImage(80, 80);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List());
  }

  Future<void> _initLocation() async {
    try {
      final location = await LocationService().getCurrentLocation();
      final here = LatLng(location.latitude!, location.longitude!);
      // At once: a slow flight from the default city could be stopped half way.
      _mapController?.moveCamera(
        CameraUpdate.newLatLngZoom(here, AppConstants.defaultMapZoom),
      );
      await _setPin(here);
    } catch (e) {
      debugPrint('Error initializing location: $e'); // the banner says so
    }
  }

  /// Moves the pin and fills in its address, unless the client typed their own.
  Future<void> _setPin(LatLng position) async {
    final typed = _addressController.text.trim();
    final keepText = typed.isNotEmpty && typed != _pinAddress;
    try {
      _wrenchPinIcon ??= await _createCustomWrenchPinIcon();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _currentLocation = position;
      _markers = {
        Marker(
          markerId: const MarkerId('my_location'),
          position: position,
          icon: _wrenchPinIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
          infoWindow: const InfoWindow(title: 'Service Location'),
        ),
      };
    });
    if (keepText) return;
    final address = await LocationService().getAddressFromCoordinates(
        latitude: position.latitude, longitude: position.longitude);
    // Only for the latest pin, and not over text typed meanwhile.
    if (!mounted || _currentLocation != position || _addressController.text.trim() != typed) {
      return;
    }
    // No address found: leave the field empty, so they type one.
    _pinAddress = address == 'Unknown location' ? '' : address;
    _addressController.text = _pinAddress!;
  }

  Future<void> _showImagePickerModal() async {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: AppColors.primary),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: AppColors.secondary),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final pickedFile = await _imagePicker.pickImage(
        source: source,
        imageQuality: 80,
      );

      if (pickedFile != null) {
        setState(() {
          _selectedImages.add(File(pickedFile.path));
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
      if (mounted) {
        showMessage(context, 'Could not open the photo. Please try again.', error: true);
      }
    }
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;

    if (_submitting) return;
    setState(() => _submitting = true);

    try {
      // No GPS and no pin: use the address they typed.
      if (_currentLocation == null) {
        final found = await LocationService().findAddress(_addressController.text.trim());
        if (!mounted) return;
        if (found == null) {
          showMessage(context,
              'We couldn\'t find that address. Tap your place on the map, or turn location on.',
              error: true);
          return;
        }
        await _setPin(found);
      }

      final name = _nameController.text.trim();
      final phone = _phoneController.text.trim();
      final issue = _descriptionController.text.trim();

      final fullDescription = 'Client Name: $name\nPhone: $phone\n\nIssue Details:\n$issue';
      final title = _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : (issue.length > 30 ? '${issue.substring(0, 30)}...' : issue);

      await ServiceRequestService().createServiceRequest(
        title: title.isNotEmpty ? title : 'Automotive Service Request',
        description: fullDescription,
        latitude: _currentLocation!.latitude,
        longitude: _currentLocation!.longitude,
        address: _addressController.text.trim(),
        images: _selectedImages,
        scheduledTime: _isScheduled ? _scheduledTime : null,
        needsCargo: _needsCargo,
        cargoDistance: _needsCargo ? double.parse(_distanceController.text) : null,
        targetMechanicId: widget.targetMechanic?.id,
        targetMechanicName: widget.targetMechanic?.shopName?.isNotEmpty == true
            ? widget.targetMechanic!.shopName!
            : widget.targetMechanic?.name,
      );

      if (!mounted) return;
      showMessage(context, 'Service request sent');
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
        (route) => false,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDarkMode ? AppColors.darkBackground : const Color(0xFFF7F7F7),
      appBar: AppBar(
        title: const Text('Request Service'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Direct Request Banner if Targeted Shop
              if (widget.targetMechanic != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E1E1E),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.store_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Direct Request for ${widget.targetMechanic!.shopName?.isNotEmpty == true ? widget.targetMechanic!.shopName! : widget.targetMechanic!.name}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: isDarkMode ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Only this workshop will receive and view your request',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              const LocationOffBanner(),

              // Map Preview Card (Matching Mockup 1:1)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: _currentLocation ??
                          LatLng(AppConstants.defaultLatitude, AppConstants.defaultLongitude),
                      zoom: AppConstants.defaultMapZoom,
                    ),
                    myLocationEnabled: true,
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    markers: _markers,
                    style: isDarkMode ? _darkMapStyle : null,
                    onMapCreated: (controller) {
                      _mapController = controller;
                      if (_currentLocation != null) {
                        controller.moveCamera(CameraUpdate.newLatLngZoom(
                            _currentLocation!, AppConstants.defaultMapZoom));
                      }
                    },
                    onTap: _setPin,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Section Header: Service Information
              Text(
                'Service Information',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 16),

              // 1. Full Name Input Card
              _buildLabeledInputField(
                label: 'Full Name',
                hintText: 'Enter Your Name',
                controller: _nameController,
                isDarkMode: isDarkMode,
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Please enter your name' : null,
              ),
              const SizedBox(height: 16),

              // 2. Phone Number Input Card
              _buildLabeledInputField(
                label: 'Phone Number',
                hintText: 'Phone Number',
                controller: _phoneController,
                isDarkMode: isDarkMode,
                keyboardType: TextInputType.phone,
                validator: (val) =>
                    isValidPhone(val ?? '') ? null : phoneError,
              ),
              const SizedBox(height: 16),

              // 3. Location Input Card
              _buildLabeledInputField(
                label: 'Location',
                hintText: 'Enter Location',
                controller: _addressController,
                isDarkMode: isDarkMode,
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Please enter location' : null,
              ),
              const SizedBox(height: 16),

              // 4. Description Input Card (Multilined)
              _buildLabeledInputField(
                label: 'Description',
                hintText: 'Describe Your Issue',
                controller: _descriptionController,
                isDarkMode: isDarkMode,
                maxLines: 4,
                validator: (val) =>
                    val == null || val.trim().isEmpty ? 'Please describe your issue' : null,
              ),
              const SizedBox(height: 16),

              // 5. Add Images (optional) Upload Card
              _buildImageUploadCard(isDarkMode),
              const SizedBox(height: 16),

              // 6. Need Cargo Service Card
              _buildCargoServiceTile(isDarkMode),
              if (_needsCargo) ...[
                const SizedBox(height: 16),
                _buildLabeledInputField(
                  label: 'Towing distance (km)',
                  hintText: 'How far does the vehicle need to go?',
                  controller: _distanceController,
                  isDarkMode: isDarkMode,
                  keyboardType: TextInputType.number,
                  validator: (val) {
                    final km = double.tryParse(val ?? '');
                    return km == null || !(km > 0 && km <= 1000)
                        ? 'Enter a distance from 1 to 1000 km'
                        : null;
                  },
                ),
              ],
              const SizedBox(height: 28),

              // 7. Submit Request Dark Black Pill Button
              _buildSubmitButton(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLabeledInputField({
    required String label,
    required String hintText,
    required TextEditingController controller,
    required bool isDarkMode,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isDarkMode ? Colors.white70 : const Color(0xFF2C2C2E),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.03),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: TextFormField(
            controller: controller,
            maxLines: maxLines,
            keyboardType: keyboardType,
            validator: validator,
            style: TextStyle(
              fontSize: 14,
              color: isDarkMode ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: TextStyle(
                fontSize: 14,
                color: isDarkMode ? Colors.white38 : const Color(0xFFC4C4C4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 14),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              errorBorder: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImageUploadCard(bool isDarkMode) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Add Images (optional)',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isDarkMode ? Colors.white70 : const Color(0xFF2C2C2E),
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _showImagePickerModal,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: double.infinity,
            height: 120,
            decoration: BoxDecoration(
              color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Center(
              child: Text(
                'Upload Photo',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: isDarkMode ? Colors.white38 : const Color(0xFFB0B0B0),
                ),
              ),
            ),
          ),
        ),
        if (_selectedImages.isNotEmpty) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 90,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _selectedImages.length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(
                          _selectedImages[index],
                          width: 90,
                          height: 90,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: InkWell(
                          onTap: () {
                            setState(() {
                              _selectedImages.removeAt(index);
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close,
                                size: 14, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCargoServiceTile(bool isDarkMode) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDarkMode ? const Color(0xFF2C2C2E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkMode ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDarkMode ? Colors.white12 : const Color(0xFFF5F5F5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.local_shipping_outlined,
              size: 26,
              color: isDarkMode ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Need Cargo Service',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Transport/towing service required',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDarkMode ? Colors.white60 : const Color(0xFF999999),
                  ),
                ),
              ],
            ),
          ),
          Checkbox(
            value: _needsCargo,
            activeColor: AppColors.primary,
            onChanged: (v) => setState(() => _needsCargo = v ?? false),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() => SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton(
          onPressed: _submitting ? null : _submitRequest,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
          ),
          child: _submitting
              ? const SizedBox(
                  width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Submit Request',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ),
      );

  static const String _darkMapStyle = '''
[
  {
    "elementType": "geometry",
    "stylers": [{"color": "#212121"}]
  },
  {
    "elementType": "labels.icon",
    "stylers": [{"visibility": "off"}]
  },
  {
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#212121"}]
  },
  {
    "featureType": "administrative",
    "elementType": "geometry",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#2c2c2c"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry.stroke",
    "stylers": [{"color": "#1b1b1b"}]
  },
  {
    "featureType": "water",
    "elementType": "geometry",
    "stylers": [{"color": "#000000"}]
  }
]
''';
}
