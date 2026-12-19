import 'dart:typed_data';

/// Photos that exist only in memory (demo build: what the owner "uploads" in the demo).
/// Keys are photo paths as stored in `photo_paths`.
class LocalPhotoRegistry {
  LocalPhotoRegistry._();

  static final Map<String, Uint8List> _bytes = <String, Uint8List>{};

  static void put(String path, Uint8List bytes) => _bytes[path] = bytes;
  static Uint8List? get(String path) => _bytes[path];
  static void remove(String path) => _bytes.remove(path);
}
