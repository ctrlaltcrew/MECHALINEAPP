import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mechaline/utils/constants.dart';

/// Front and back of a mechanic's CNIC; tap a card to pick its photo.
class CnicPhotos extends StatelessWidget {
  final File? front;
  final File? back;
  final ValueChanged<File> onFront;
  final ValueChanged<File> onBack;
  const CnicPhotos(
      {super.key,
      required this.front,
      required this.back,
      required this.onFront,
      required this.onBack});

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _CnicCard('Front Side', front, onFront)),
        const SizedBox(width: 12),
        Expanded(child: _CnicCard('Back Side', back, onBack)),
      ]);
}

class _CnicCard extends StatelessWidget {
  final String label;
  final File? image;
  final ValueChanged<File> onPicked;
  const _CnicCard(this.label, this.image, this.onPicked);

  Future<void> _pick(BuildContext context) async {
    final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery, imageQuality: 80, maxWidth: 1600);
    if (picked != null) onPicked(File(picked.path));
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () => _pick(context),
      child: Container(
        height: 110,
        decoration: BoxDecoration(
          color: isDarkMode ? AppColors.darkCard : AppColors.lightCard,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: image != null
                ? AppColors.primary
                : (isDarkMode ? AppColors.darkBorder : AppColors.lightBorder),
            width: image != null ? 2 : 1,
          ),
        ),
        child: image != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(image!, fit: BoxFit.cover),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        color: Colors.black54,
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 28,
                    color: isDarkMode ? Colors.white54 : Colors.black38,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDarkMode ? Colors.white70 : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap to upload',
                    style: TextStyle(
                      fontSize: 10,
                      color: isDarkMode ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
