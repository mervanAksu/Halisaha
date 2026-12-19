import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:halisaha/core/widgets/local_photo_registry.dart';
import 'package:halisaha/demo/demo_data.dart';
import 'package:halisaha/demo/demo_owner_repository.dart';
import 'package:halisaha/demo/demo_repositories.dart';
import 'package:halisaha/demo/demo_store.dart';
import 'package:halisaha/features/owner/domain/photo_upload.dart';
import 'package:halisaha/features/venues/domain/venue_detail.dart';
import 'package:halisaha/features/venues/domain/venue_photos.dart';

void main() {
  group('VenuePhotoSet', () {
    const a = 'v/a.jpg', b = 'v/b.jpg', c = 'v/c.jpg';
    const set = VenuePhotoSet(paths: [a, b, c], cover: b, labels: {a: 'exterior', b: 'pitch'});

    test('gallery puts the cover first', () => expect(set.gallery, [b, a, c]));

    test('remove drops the label and moves the cover', () {
      final r = set.removed(b);
      expect(r.paths, [a, c]);
      expect(r.cover, a);
      expect(r.labels.containsKey(b), isFalse);
    });

    test('labels only take known values; null clears', () {
      expect(set.withLabel(c, 'locker_room').labelOf(c), 'locker_room');
      expect(set.withLabel(c, '<b>junk</b>').labelOf(c), isNull);
      expect(set.withLabel(a, null).labelOf(a), isNull);
    });

    test('move swaps neighbours and ignores the ends', () {
      expect(set.moved(c, -1).paths, [a, c, b]);
      expect(set.moved(a, -1).paths, [a, b, c]);
      expect(set.moved(c, 1).paths, [a, b, c]);
    });

    test('first photo becomes the cover; full at ten', () {
      final s = const VenuePhotoSet(paths: []).added(a, label: 'shower');
      expect(s.cover, a);
      expect(s.labelOf(a), 'shower');
      final ten = VenuePhotoSet(paths: [for (var i = 0; i < 10; i++) 'v/$i.jpg']);
      expect(ten.isFull, isTrue);
    });

    test('JSON: unknown labels and labels of missing photos are dropped, bad cover falls back', () {
      final s = VenuePhotoSet.fromJson({
        'photo_paths': [a, b],
        'cover_photo_path': 'v/gone.jpg',
        'photo_labels': {a: 'locker_room', b: 'hacked', 'v/gone.jpg': 'pitch'},
      });
      expect(s.cover, a);
      expect(s.labels, {a: 'locker_room'});
      expect(VenuePhotoSet.fromJson({'photo_labels': 'nope'}).paths, isEmpty);
    });

    test('venue detail reads labels', () {
      final d = VenueDetail.fromJson({
        'id': 'v', 'name': 'N', 'city': 'Van', 'district': 'Tuşba', 'address': '', 'photo_paths': [a],
        'photo_labels': {a: 'exterior'}, 'amenities': <String>[], 'cancellation_window_hours': 24, 'pitches': <dynamic>[],
      });
      expect(d.photoLabels[a], 'exterior');
    });

    test('every label key has Turkish text', () {
      final texts = venuePhotoLabelKeys.map(venuePhotoLabelText).toSet();
      expect(texts, hasLength(venuePhotoLabelKeys.length), reason: 'one distinct text per label');
      expect(venuePhotoLabelText('locker_room'), 'Soyunma odası');
    });
  });

  group('photo upload rules', () {
    test('uuid v4 matches the file-name format the database accepts', () {
      final re = RegExp(r'^[0-9a-f-]{36}$');
      for (var i = 0; i < 50; i++) {
        final u = randomUuidV4();
        expect(re.hasMatch(u), isTrue, reason: u);
        expect(u[14], '4');
      }
    });

    test('type is taken from the bytes, not the name', () {
      expect(photoExtensionOf(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), 'jpg');
      expect(photoExtensionOf(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])), 'png');
      expect(photoExtensionOf(Uint8List.fromList('RIFF0000WEBP'.codeUnits)), 'webp');
      expect(photoExtensionOf(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
    });

    test('rejections', () {
      final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      expect(photoRejection(jpg, currentCount: 3), isNull);
      expect(photoRejection(jpg, currentCount: 10), 'photos_limit');
      expect(photoRejection(Uint8List(VenuePhotoSet.maxBytes + 1)..setAll(0, jpg), currentCount: 0), 'photos_too_big');
      expect(photoRejection(Uint8List.fromList('GIF89a'.codeUnits), currentCount: 0), 'photos_bad_type');
    });
  });

  group('demo photos', () {
    test('each demo venue has a cover and photos matching its amenities, all labelled', () {
      for (var i = 0; i < demoVenues.length; i++) {
        final v = demoVenues[i];
        final s = demoPhotoSetFor(v, i);
        expect(s.cover, isNotNull, reason: v.id);
        expect(s.paths.every((p) => p.startsWith('demo/venues/') && p.endsWith('.webp')), isTrue);
        expect(s.paths.every((p) => s.labelOf(p) != null), isTrue, reason: v.id);
        expect(s.labels.containsValue('locker_room'), v.amenities.contains('soyunma'), reason: v.id);
        expect(s.labels.containsValue('shower'), v.amenities.contains('dus'), reason: v.id);
      }
    });

    test('what the demo owner changes is what players see', () async {
      final store = DemoStore();
      final owner = DemoOwnerRepository(store);
      final venues = DemoVenuesRepository(store);
      const id = 'demo-venue-1';

      final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);
      final path = await owner.uploadVenuePhoto(venueId: id, bytes: jpg, extension: 'jpg');
      expect(LocalPhotoRegistry.get(path), jpg);

      final before = await owner.fetchVenuePhotos(id);
      await owner.saveVenuePhotos(id, before.added(path, label: 'parking').withCover(path));

      final detail = await venues.fetchVenue(id);
      expect(detail.galleryPaths.first, path);
      expect(detail.photoLabels[path], 'parking');
      final list = await venues.listVenues();
      expect(list.firstWhere((v) => v.id == id).coverPhotoPath, path);

      final after = await owner.fetchVenuePhotos(id);
      await owner.saveVenuePhotos(id, after.removed(path));
      await owner.deleteVenuePhotoObject(path);
      expect(LocalPhotoRegistry.get(path), isNull);
      expect((await venues.fetchVenue(id)).photoPaths.contains(path), isFalse);
    });
  });
}
