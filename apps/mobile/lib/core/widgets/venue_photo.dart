import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../utils/urls.dart';
import 'generated_venue_image.dart';
import 'local_photo_registry.dart';
import 'network_image_box.dart';

/// A venue photo by its stored path. Demo builds show the bundled illustrations (`demo/...`) and photos
/// "uploaded" in the demo (kept in memory); otherwise the public Storage URL. No path: placeholder.
class VenuePhoto extends StatelessWidget {
  const VenuePhoto({super.key, required this.path, required this.venueName, this.fit = BoxFit.cover});

  final String? path;
  final String venueName;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (AppConfig.demoMode) {
      if (p == null || p.isEmpty) return GeneratedVenueImage(name: venueName);
      final bytes = LocalPhotoRegistry.get(p);
      if (bytes != null) {
        return Image.memory(bytes, fit: fit, width: double.infinity, height: double.infinity, gaplessPlayback: true);
      }
      if (p.startsWith('demo/')) {
        return Image.asset(
          'assets/$p',
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (context, _, __) => GeneratedVenueImage(name: venueName),
        );
      }
      return GeneratedVenueImage(name: venueName);
    }
    return NetworkImageBox(url: venuePhotoUrl(p), fit: fit);
  }
}
