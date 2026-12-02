import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mechaline/services/location_service.dart';

/// Says that the phone gives us no position, with a way to fix it. Takes no
/// room while location works.
class LocationOffBanner extends StatelessWidget {
  const LocationOffBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: LocationService.isOff,
        builder: (context, off, _) => !off
            ? const SizedBox.shrink()
            : Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.only(left: 12),
                decoration: BoxDecoration(
                    color: Colors.orange[100], borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(Icons.location_off, color: Colors.orange[900]),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text('Can\'t find your location. Check that it\'s on to see mechanics near you.',
                          style: TextStyle(color: Colors.orange[900], fontSize: 13))),
                  TextButton(
                      onPressed: openAppSettings,
                      child: Text('Settings',
                          style: TextStyle(
                              color: Colors.orange[900], fontWeight: FontWeight.bold))),
                ]),
              ),
      );
}
