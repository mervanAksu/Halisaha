import 'dart:math';
import 'dart:typed_data';

import '../../venues/domain/venue_photos.dart';

final Random _random = Random.secure();

/// Random RFC 4122 version-4 UUID, lower case: the file-name format `venues_photo_paths_ok` accepts.
String randomUuidV4() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

String photoContentType(String extension) => switch (extension) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };

/// File extension the bucket accepts for these bytes, from their signature (not the name), or null.
String? photoExtensionOf(Uint8List bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return 'jpg';
  if (bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47) return 'png';
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 && bytes[1] == 0x49 && bytes[2] == 0x46 && bytes[3] == 0x46 &&
      bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
    return 'webp';
  }
  return null;
}

/// Why a picked image can't be added, or null when it can (error codes of AppException / S strings).
String? photoRejection(Uint8List bytes, {required int currentCount}) {
  if (currentCount >= VenuePhotoSet.maxPhotos) return 'photos_limit';
  if (bytes.length > VenuePhotoSet.maxBytes) return 'photos_too_big';
  if (photoExtensionOf(bytes) == null) return 'photos_bad_type';
  return null;
}
