import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:mechaline/services/db.dart';
import 'package:mechaline/services/profile_data.dart';
import 'package:mechaline/utils/constants.dart';

/// A mechanic's shop photos. Clients see them; the mechanic can add and remove.
class ShopGallery extends StatefulWidget {
  final String mechanicId;
  final bool editable;
  const ShopGallery({super.key, required this.mechanicId, this.editable = false});

  @override
  State<ShopGallery> createState() => _ShopGalleryState();
}

class _ShopGalleryState extends State<ShopGallery> {
  // shortcut: fixed cap keeps storage small, raise it if mechanics ask for more.
  static const _max = 12;
  late Future<List<String>> _photos = shopPhotos(widget.mechanicId);
  bool _busy = false;

  void _reload() {
    _busy = false;
    setState(() {
      _photos = shopPhotos(widget.mechanicId);
    });
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _add() async {
    final picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1200);
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      await addShopPhoto(File(picked.path));
    } catch (_) {
      if (mounted) _say('Could not upload the photo. Check your connection and try again.');
    }
    if (mounted) _reload();
  }

  Future<void> _remove(String path) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this photo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remove', style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await removeShopPhoto(path);
    } catch (_) {
      if (mounted) _say('Could not remove the photo. Try again.');
    }
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = TextStyle(color: dark ? Colors.white60 : Colors.black45);
    return FutureBuilder<List<String>>(
      future: _photos,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done || _busy) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          );
        }
        if (snap.hasError) {
          return Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('Could not load photos', style: muted)));
        }
        final photos = snap.data ?? const <String>[];
        final canAdd = widget.editable && photos.length < _max;
        if (photos.isEmpty && !canAdd) {
          return Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('No shop photos yet', style: muted)));
        }
        return GridView.count(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            if (canAdd)
              Material(
                color: dark ? Colors.white12 : Colors.grey[200],
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _add,
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                      SizedBox(height: 6),
                      Text('Add photo', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
            for (final path in photos)
              Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: FutureBuilder<String?>(
                      future: signedUrl(path),
                      builder: (_, url) => url.data == null
                          ? Container(color: dark ? Colors.white12 : Colors.grey[300])
                          : Image.network(url.data!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                  color: dark ? Colors.white12 : Colors.grey[300],
                                  child: const Icon(Icons.broken_image, color: Colors.grey))),
                    ),
                  ),
                  if (widget.editable)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton.filled(
                        tooltip: 'Remove photo',
                        iconSize: 16,
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => _remove(path),
                      ),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}
