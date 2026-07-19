import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:mechaline/screens/client/client_dashboard_screen.dart';
import 'package:mechaline/services/location_service.dart';
import 'package:mechaline/services/service_request_service.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/widgets/custom_text_field.dart';

class ClientRequestServiceScreen extends StatefulWidget {
  const ClientRequestServiceScreen({super.key});

  @override
  State<ClientRequestServiceScreen> createState() =>
      _ClientRequestServiceScreenState();
}

class _ClientRequestServiceScreenState
    extends State<ClientRequestServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _addressController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  GoogleMapController? _mapController;
  List<File> _selectedImages = [];
  DateTime? _scheduledTime;
  bool _isScheduled = false;
  bool _needsCargo = false; // Cargo service toggle

  // Location and mechanics tracking
  LatLng? _currentLocation;
  Set<Marker> _markers = {};
  bool _isLoadingMechanics = false;

  @override
  void initState() {
    super.initState();
    _initLocation();
    _loadNearbyMechanics();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _addressController.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    try {
      final location = await LocationService().getCurrentLocation();
      final address = await LocationService().getAddressFromCoordinates(
        latitude: location.latitude!,
        longitude: location.longitude!,
      );

      final newLocation = LatLng(location.latitude!, location.longitude!);

      setState(() {
        _currentLocation = newLocation;
        _addressController.text = address;

        // Add user's current location marker
        _markers.add(Marker(
          markerId: const MarkerId('my_location'),
          position: newLocation,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: 'Your Location'),
        ));
      });

      // Move camera to user's location
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(newLocation, AppConstants.defaultMapZoom),
      );

      // Reload mechanics based on new location
      _loadNearbyMechanics();
    } catch (e) {
      debugPrint('Error initializing location: $e');
    }
  }

  Future<void> _loadNearbyMechanics() async {
    if (_currentLocation == null) return;

    setState(() => _isLoadingMechanics = true);

    try {
      // Query Firestore for nearby mechanics (within 10km radius)
      final mechanicsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('user_type', isEqualTo: AppConstants.userTypeMechanic)
          .where('is_available', isEqualTo: true)
          .get();

      final newMarkers = <Marker>{
        // Keep user's location marker
        Marker(
          markerId: const MarkerId('my_location'),
          position: _currentLocation!,
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          infoWindow: const InfoWindow(title: 'Your Location'),
        ),
      };

      // Add mechanic markers
      for (var doc in mechanicsSnapshot.docs) {
        final data = doc.data();
        final location = data['location'];

        if (location != null &&
            location['lat'] != null &&
            location['lng'] != null) {
          final mechanicLat = double.tryParse(location['lat'].toString());
          final mechanicLng = double.tryParse(location['lng'].toString());

          if (mechanicLat != null && mechanicLng != null) {
            final mechanicPos = LatLng(mechanicLat, mechanicLng);

            // Calculate distance to filter nearby mechanics
            final distance = LocationService().calculateDistance(
              _currentLocation!,
              mechanicPos,
            );

            // Only show mechanics within 10km
            if (distance <= 10.0) {
              final mechanicName = data['name'] ?? 'Mechanic';
              final shopName = data['shop_name'] ?? 'Auto Shop';
              final rating = data['rating']?.toString() ?? 'New';

              newMarkers.add(Marker(
                markerId: MarkerId(doc.id),
                position: mechanicPos,
                icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueRed),
                infoWindow: InfoWindow(
                  title: shopName,
                  snippet:
                      '$mechanicName • ${distance.toStringAsFixed(1)}km away • ⭐ $rating',
                ),
              ));
            }
          }
        }
      }

      setState(() {
        _markers = newMarkers;
        _isLoadingMechanics = false;
      });
    } catch (e) {
      debugPrint('Error loading nearby mechanics: $e');
      setState(() => _isLoadingMechanics = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final pickedFile =
          await _imagePicker.pickImage(source: source, imageQuality: 70);
      if (pickedFile != null) {
        setState(() {
          _selectedImages.add(File(pickedFile.path));
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  Future<void> _selectDateTime() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (pickedDate != null) {
      final TimeOfDay? pickedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );

      if (pickedTime != null) {
        setState(() {
          _scheduledTime = DateTime(
            pickedDate.year,
            pickedDate.month,
            pickedDate.day,
            pickedTime.hour,
            pickedTime.minute,
          );
        });
      }
    }
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;

    if (_currentLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Location not available')),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
          child: CircularProgressIndicator(color: AppColors.primary)),
    );

    try {
      // Calculate cargo distance if cargo is needed
      double? cargoDistance;
      if (_needsCargo && _currentLocation != null) {
        // For now, use a default distance or calculate to nearest mechanic
        // You can enhance this to let user pick destination
        cargoDistance = 5.0; // Default 5km, can be enhanced
      }

      await ServiceRequestService().createServiceRequest(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        latitude: _currentLocation!.latitude,
        longitude: _currentLocation!.longitude,
        address: _addressController.text.trim(),
        images: _selectedImages,
        scheduledTime: _isScheduled ? _scheduledTime : null,
        needsCargo: _needsCargo,
        cargoDistance: cargoDistance,
      );

      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Service request submitted successfully!')),
        );
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const ClientDashboardScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      debugPrint('Error submitting request: $e');
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Service'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Map view
              Container(
                height: 200,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      GoogleMap(
                        initialCameraPosition: CameraPosition(
                          target: LatLng(
                            AppConstants.defaultLatitude,
                            AppConstants.defaultLongitude,
                          ),
                          zoom: AppConstants.defaultMapZoom,
                        ),
                        myLocationEnabled: true,
                        myLocationButtonEnabled: true,
                        markers: _markers,
                        onMapCreated: (controller) {
                          _mapController = controller;
                          if (isDarkMode) {
                            controller.setMapStyle(_darkMapStyle);
                          }

                          // If we already have location, move camera
                          if (_currentLocation != null) {
                            controller.animateCamera(
                              CameraUpdate.newLatLngZoom(
                                _currentLocation!,
                                AppConstants.defaultMapZoom,
                              ),
                            );
                          }
                        },
                        onTap: (position) {
                          // User can tap to change location
                          setState(() {
                            _currentLocation = position;
                            _markers.removeWhere(
                                (m) => m.markerId.value == 'my_location');
                            _markers.add(Marker(
                              markerId: const MarkerId('my_location'),
                              position: position,
                              icon: BitmapDescriptor.defaultMarkerWithHue(
                                  BitmapDescriptor.hueBlue),
                              infoWindow:
                                  const InfoWindow(title: 'Selected Location'),
                            ));
                          });
                        },
                      ),
                      if (_isLoadingMechanics)
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Finding mechanics...',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Refresh button
                      Positioned(
                        bottom: 10,
                        right: 10,
                        child: FloatingActionButton.small(
                          onPressed: _loadNearbyMechanics,
                          backgroundColor: AppColors.primary,
                          child: const Icon(Icons.refresh, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Service details form
              Text('Service Details',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : Colors.black,
                  )),
              const SizedBox(height: 16),

              CustomTextField(
                controller: _titleController,
                labelText: 'Title',
                hintText: 'e.g., Car won\'t start',
                prefixIcon: Icons.title,
                validator: (value) => value == null || value.isEmpty
                    ? 'Please enter a title'
                    : null,
              ),
              const SizedBox(height: 16),

              CustomTextField(
                controller: _descriptionController,
                labelText: 'Description',
                hintText: 'Describe your issue in detail',
                prefixIcon: Icons.description,
                maxLines: 5,
                validator: (value) => value == null || value.isEmpty
                    ? 'Please enter a description'
                    : null,
              ),
              const SizedBox(height: 16),

              CustomTextField(
                controller: _addressController,
                labelText: 'Address',
                hintText: 'Your current location',
                prefixIcon: Icons.location_on,
                validator: (value) => value == null || value.isEmpty
                    ? 'Please enter an address'
                    : null,
              ),
              const SizedBox(height: 24),

              // Schedule option
              Row(
                children: [
                  Checkbox(
                    value: _isScheduled,
                    onChanged: (value) {
                      setState(() {
                        _isScheduled = value ?? false;
                        if (_isScheduled && _scheduledTime == null) {
                          _selectDateTime();
                        }
                      });
                    },
                    activeColor: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Text('Schedule for later',
                      style: TextStyle(
                        color: isDarkMode ? Colors.white : Colors.black,
                      )),
                  const Spacer(),
                  if (_isScheduled && _scheduledTime != null)
                    TextButton(
                      onPressed: _selectDateTime,
                      child: Text(
                        '${_scheduledTime!.day}/${_scheduledTime!.month}/${_scheduledTime!.year} '
                        'at ${_scheduledTime!.hour}:${_scheduledTime!.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(color: AppColors.primary),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),

              // Cargo Service Toggle
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDarkMode ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _needsCargo
                        ? AppColors.primary
                        : (isDarkMode
                            ? AppColors.darkBorder
                            : AppColors.lightBorder),
                    width: _needsCargo ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.local_shipping,
                          color: _needsCargo
                              ? AppColors.primary
                              : AppColors.secondary,
                          size: 28,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Need Cargo Service?',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color:
                                      isDarkMode ? Colors.white : Colors.black,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Transport/towing service required',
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
                        Switch(
                          value: _needsCargo,
                          activeThumbColor: AppColors.primary,
                          onChanged: (value) {
                            setState(() => _needsCargo = value);
                          },
                        ),
                      ],
                    ),
                    if (_needsCargo && _currentLocation != null) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.lightBackground,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline,
                                color: AppColors.primary, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Only mechanics offering cargo service will see this request. '
                                'Price calculated based on distance.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDarkMode
                                      ? Colors.white
                                      : Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Images section
              Text(
                'Add Images (Optional)',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDarkMode ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 16),

              // Image picker
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickImage(ImageSource.camera),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: isDarkMode ? AppColors.darkCard : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDarkMode
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.camera_alt,
                                size: 32, color: AppColors.primary),
                            const SizedBox(height: 8),
                            Text(
                              'Take Photo',
                              style: TextStyle(
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickImage(ImageSource.gallery),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: isDarkMode ? AppColors.darkCard : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDarkMode
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.photo_library,
                                size: 32, color: AppColors.secondary),
                            const SizedBox(height: 8),
                            Text(
                              'Gallery',
                              style: TextStyle(
                                color: isDarkMode
                                    ? Colors.white70
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Selected images preview
              if (_selectedImages.isNotEmpty) ...[
                SizedBox(
                  height: 100,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _selectedImages.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(
                                _selectedImages[index],
                                width: 100,
                                height: 100,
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
                                    color: Colors.black.withOpacity(0.5),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.close,
                                      size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Submit button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitRequest,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Submit Request',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // Dark mode map style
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
    "featureType": "administrative.country",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#9e9e9e"}]
  },
  {
    "featureType": "administrative.land_parcel",
    "stylers": [{"visibility": "off"}]
  },
  {
    "featureType": "administrative.locality",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#bdbdbd"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "geometry",
    "stylers": [{"color": "#181818"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#616161"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#1b1b1b"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#2c2c2c"}]
  },
  {
    "featureType": "road",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#8a8a8a"}]
  },
  {
    "featureType": "road.arterial",
    "elementType": "geometry",
    "stylers": [{"color": "#373737"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "geometry",
    "stylers": [{"color": "#3c3c3c"}]
  },
  {
    "featureType": "road.highway.controlled_access",
    "elementType": "geometry",
    "stylers": [{"color": "#4e4e4e"}]
  },
  {
    "featureType": "road.local",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#616161"}]
  },
  {
    "featureType": "transit",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#757575"}]
  },
  {
    "featureType": "water",
    "elementType": "geometry",
    "stylers": [{"color": "#000000"}]
  },
  {
    "featureType": "water",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#3d3d3d"}]
  }
]
''';
}
