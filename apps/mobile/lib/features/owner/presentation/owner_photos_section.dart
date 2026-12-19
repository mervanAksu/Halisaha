import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/photo_label_chip.dart';
import '../../../core/widgets/venue_photo.dart';
import '../../favorites/presentation/favorites_providers.dart';
import '../../venues/domain/venue_photos.dart';
import '../../venues/presentation/venues_providers.dart';
import '../domain/owner_models.dart';
import '../domain/photo_upload.dart';
import 'owner_providers.dart';

final ownerVenuePhotosProvider = FutureProvider.autoDispose.family<VenuePhotoSet, String>((ref, venueId) {
  return ref.watch(ownerRepositoryProvider).fetchVenuePhotos(venueId);
});

/// Photo writes. Each refreshes what players see too (list cover, detail gallery, favourites).
class OwnerPhotoActions {
  OwnerPhotoActions(this._ref);

  final Ref _ref;

  void _refresh(String venueId) {
    _ref.invalidate(ownerVenuePhotosProvider(venueId));
    _ref.invalidate(venueDetailProvider(venueId));
    _ref.invalidate(venueListProvider);
    _ref.invalidate(favoriteVenuesProvider);
  }

  /// Uploads [bytes] and lists it on the venue; returns the new path.
  Future<String> add(String venueId, Uint8List bytes) async {
    final repo = _ref.read(ownerRepositoryProvider);
    final current = await repo.fetchVenuePhotos(venueId);
    final rejection = photoRejection(bytes, currentCount: current.paths.length);
    if (rejection != null) throw AppException(rejection, photoRejectionMessage(rejection));
    final String path;
    try {
      path = await repo.uploadVenuePhoto(venueId: venueId, bytes: bytes, extension: photoExtensionOf(bytes)!);
    } on AppException {
      throw const AppException('photos_upload_failed', S.photosUploadFailed);
    }
    try {
      await repo.saveVenuePhotos(venueId, current.added(path));
    } catch (_) {
      await repo.deleteVenuePhotoObject(path);
      rethrow;
    }
    _refresh(venueId);
    return path;
  }

  Future<void> save(String venueId, VenuePhotoSet photos) async {
    await _ref.read(ownerRepositoryProvider).saveVenuePhotos(venueId, photos);
    _refresh(venueId);
  }

  Future<void> remove(String venueId, VenuePhotoSet photos, String path) async {
    final repo = _ref.read(ownerRepositoryProvider);
    await repo.saveVenuePhotos(venueId, photos.removed(path));
    await repo.deleteVenuePhotoObject(path);
    _refresh(venueId);
  }
}

final ownerPhotoActionsProvider = Provider<OwnerPhotoActions>((ref) => OwnerPhotoActions(ref));

String photoRejectionMessage(String code) => switch (code) {
      'photos_limit' => S.photosLimit,
      'photos_too_big' => S.photosTooBig,
      'photos_bad_type' => S.photosBadType,
      _ => S.photosUploadFailed,
    };

/// "Tesis fotoğrafları" on the Sahalarım tab: add, label, reorder, set the cover, delete.
class OwnerPhotosSection extends ConsumerStatefulWidget {
  const OwnerPhotosSection({super.key, required this.venue});

  final OwnerVenue venue;

  @override
  ConsumerState<OwnerPhotosSection> createState() => _OwnerPhotosSectionState();
}

class _OwnerPhotosSectionState extends ConsumerState<OwnerPhotosSection> {
  bool _busy = false;

  void _toast(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pick(ImageSource source) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
    } catch (_) {
      _toast(S.photosUploadFailed);
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      final path = await ref.read(ownerPhotoActionsProvider).add(widget.venue.id, bytes);
      if (!mounted) return;
      _toast(S.photosUploaded);
      final photos = await ref.read(ownerVenuePhotosProvider(widget.venue.id).future);
      if (mounted) await _openPhoto(photos, path);
    } on AppException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast(S.photosUploadFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseSource() async {
    // The web build has no camera route through image_picker that works everywhere: gallery only.
    if (kIsWeb) return _pick(ImageSource.gallery);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text(S.photosFromGallery),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text(S.photosFromCamera),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
          const SizedBox(height: AppSpacing.m),
        ],
      ),
    );
    if (source != null) await _pick(source);
  }

  Future<void> _openPhoto(VenuePhotoSet photos, String path) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _PhotoSheet(venue: widget.venue, path: path),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final photosAsync = ref.watch(ownerVenuePhotosProvider(widget.venue.id));
    final photos = photosAsync.valueOrNull;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(S.photosTitle, style: theme.textTheme.titleMedium)),
              if (photos != null)
                Text('${photos.paths.length}/${VenuePhotoSet.maxPhotos} ${S.photosCount}', style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(S.photosHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.m),
          if (photosAsync.isLoading && photos == null)
            const SizedBox(height: 96, child: Center(child: CircularProgressIndicator()))
          else if (photosAsync.hasError && photos == null)
            Text(AppException.from(photosAsync.error!).message, style: theme.textTheme.bodySmall?.copyWith(color: t.danger))
          else if (photos != null) ...[
            if (photos.paths.isEmpty)
              Text(S.photosEmpty, style: theme.textTheme.bodyMedium)
            else
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.paths.length,
                  separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.s),
                  itemBuilder: (context, i) {
                    final path = photos.paths[i];
                    return _Thumb(
                      path: path,
                      venueName: widget.venue.name,
                      label: photos.labelOf(path),
                      isCover: photos.cover == path,
                      onTap: () => _openPhoto(photos, path),
                    );
                  },
                ),
              ),
            const SizedBox(height: AppSpacing.m),
            OutlinedButton.icon(
              onPressed: _busy || photos.isFull ? null : _chooseSource,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.add_photo_alternate_outlined),
              label: Text(photos.isFull ? S.photosLimit : S.photosAdd),
            ),
          ],
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.path,
    required this.venueName,
    required this.label,
    required this.isCover,
    required this.onTap,
  });

  final String path;
  final String venueName;
  final String? label;
  final bool isCover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final caption = [if (isCover) S.photosCover, if (label != null) venuePhotoLabelText(label!)].join(' · ');
    return Semantics(
      button: true,
      label: caption.isEmpty ? S.photosTitle : caption,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 168,
            child: Stack(
              fit: StackFit.expand,
              children: [
                VenuePhoto(path: path, venueName: venueName),
                if (isCover)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: t.highlight, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        S.photosCover,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: t.onHighlight, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                if (label != null) Positioned(left: 6, bottom: 6, child: PhotoLabelChip(text: venuePhotoLabelText(label!))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One photo: what it shows, cover, order, delete. Reads the live set so it never writes a stale one.
class _PhotoSheet extends ConsumerStatefulWidget {
  const _PhotoSheet({required this.venue, required this.path});

  final OwnerVenue venue;
  final String path;

  @override
  ConsumerState<_PhotoSheet> createState() => _PhotoSheetState();
}

class _PhotoSheetState extends ConsumerState<_PhotoSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function(VenuePhotoSet photos) action, {bool close = false, String? done}) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photos = await ref.read(ownerVenuePhotosProvider(widget.venue.id).future);
      await action(photos);
      if (close) navigator.pop();
      if (done != null) messenger.showSnackBar(SnackBar(content: Text(done)));
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.photosDelete),
        content: const Text(S.photosDeleteConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(S.cancelDismiss)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(S.photosDelete)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(
      (photos) => ref.read(ownerPhotoActionsProvider).remove(widget.venue.id, photos, widget.path),
      close: true,
      done: S.photosDeleted,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final photos = ref.watch(ownerVenuePhotosProvider(widget.venue.id)).valueOrNull;
    if (photos == null || !photos.paths.contains(widget.path)) {
      return const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()));
    }
    final index = photos.paths.indexOf(widget.path);
    final label = photos.labelOf(widget.path);
    final actions = ref.read(ownerPhotoActionsProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: AspectRatio(aspectRatio: 16 / 9, child: VenuePhoto(path: widget.path, venueName: widget.venue.name)),
          ),
          const SizedBox(height: AppSpacing.m),
          Text(S.photosLabel, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.xs,
            children: [
              for (final key in venuePhotoLabelKeys)
                ChoiceChip(
                  label: Text(venuePhotoLabelText(key)),
                  selected: label == key,
                  onSelected: _busy
                      ? null
                      : (on) => _run((p) => actions.save(widget.venue.id, p.withLabel(widget.path, on ? key : null))),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              if (photos.cover == widget.path)
                const Chip(avatar: Icon(Icons.star, size: 18), label: Text(S.photosCover))
              else
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _run((p) => actions.save(widget.venue.id, p.withCover(widget.path)), done: S.photosSaved),
                  icon: const Icon(Icons.star_outline),
                  label: const Text(S.photosMakeCover),
                ),
              OutlinedButton.icon(
                onPressed: _busy || index == 0 ? null : () => _run((p) => actions.save(widget.venue.id, p.moved(widget.path, -1))),
                icon: const Icon(Icons.chevron_left),
                label: const Text(S.photosMoveLeft),
              ),
              OutlinedButton.icon(
                onPressed: _busy || index == photos.paths.length - 1
                    ? null
                    : () => _run((p) => actions.save(widget.venue.id, p.moved(widget.path, 1))),
                icon: const Icon(Icons.chevron_right),
                label: const Text(S.photosMoveRight),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: t.danger),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline),
            label: const Text(S.photosDelete),
          ),
          if (_error != null) Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: t.danger)),
        ],
      ),
    );
  }
}
