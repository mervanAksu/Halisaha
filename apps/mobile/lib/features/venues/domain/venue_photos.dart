import '../../../core/l10n/strings.dart';

/// Labels a venue photo can carry (`venues.photo_labels`, migration 20261219090000), in menu order.
const List<String> venuePhotoLabelKeys = <String>[
  'exterior',
  'pitch',
  'locker_room',
  'shower',
  'cafe',
  'parking',
  'other',
];

String venuePhotoLabelText(String key) => switch (key) {
      'exterior' => S.photoLabelExterior,
      'pitch' => S.photoLabelPitch,
      'locker_room' => S.photoLabelLockerRoom,
      'shower' => S.photoLabelShower,
      'cafe' => S.photoLabelCafe,
      'parking' => S.photoLabelParking,
      _ => S.photoLabelOther,
    };

/// Keeps only labels of photos that exist and whose value is a known label (mirrors the DB rules).
Map<String, String> cleanPhotoLabels(Map<String, String> labels, List<String> paths) => {
      for (final e in labels.entries)
        if (paths.contains(e.key) && venuePhotoLabelKeys.contains(e.value)) e.key: e.value,
    };

/// Parses `photo_labels` (a JSON object); anything else becomes empty.
Map<String, String> parsePhotoLabels(Object? json) {
  if (json is! Map) return const <String, String>{};
  return {
    for (final e in json.entries)
      if (e.key is String && e.value is String) e.key as String: e.value as String,
  };
}

/// Photos of a venue: order, cover and labels. Owners edit it; players see it as a gallery.
class VenuePhotoSet {
  const VenuePhotoSet({required this.paths, this.cover, this.labels = const <String, String>{}});

  factory VenuePhotoSet.fromJson(Map<String, dynamic> json) {
    final paths = ((json['photo_paths'] as List?) ?? const []).map((e) => e as String).toList();
    final cover = json['cover_photo_path'] as String?;
    return VenuePhotoSet(
      paths: paths,
      cover: cover != null && paths.contains(cover) ? cover : (paths.isEmpty ? null : paths.first),
      labels: cleanPhotoLabels(parsePhotoLabels(json['photo_labels']), paths),
    );
  }

  static const int maxPhotos = 10;
  static const int maxBytes = 5 * 1024 * 1024;

  final List<String> paths;
  final String? cover;
  final Map<String, String> labels;

  bool get isFull => paths.length >= maxPhotos;

  String? labelOf(String path) => labels[path];

  /// Cover first, then the others in their order.
  List<String> get gallery => [if (cover != null) cover!, ...paths.where((p) => p != cover)];

  VenuePhotoSet added(String path, {String? label}) => VenuePhotoSet(
        paths: [...paths, path],
        cover: cover ?? path,
        labels: {...labels, if (label != null) path: label},
      );

  VenuePhotoSet removed(String path) {
    final next = paths.where((p) => p != path).toList();
    return VenuePhotoSet(
      paths: next,
      cover: cover == path ? (next.isEmpty ? null : next.first) : cover,
      labels: Map.of(labels)..remove(path),
    );
  }

  VenuePhotoSet withCover(String path) =>
      paths.contains(path) ? VenuePhotoSet(paths: paths, cover: path, labels: labels) : this;

  VenuePhotoSet withLabel(String path, String? label) {
    final next = Map.of(labels);
    if (label == null) {
      next.remove(path);
    } else if (venuePhotoLabelKeys.contains(label) && paths.contains(path)) {
      next[path] = label;
    }
    return VenuePhotoSet(paths: paths, cover: cover, labels: next);
  }

  /// Moves [path] one place earlier (`delta` -1) or later (+1); out of range is a no-op.
  VenuePhotoSet moved(String path, int delta) {
    final i = paths.indexOf(path);
    final j = i + delta;
    if (i < 0 || j < 0 || j >= paths.length) return this;
    final next = List.of(paths);
    next[i] = next[j];
    next[j] = path;
    return VenuePhotoSet(paths: next, cover: cover, labels: labels);
  }
}
