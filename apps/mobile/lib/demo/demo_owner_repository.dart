import 'dart:typed_data';

import '../core/errors/app_exception.dart';
import '../core/l10n/strings.dart';
import '../core/utils/formatters.dart';
import '../core/widgets/local_photo_registry.dart';
import '../features/booking/domain/booking.dart';
import '../features/owner/data/owner_repository.dart';
import '../features/owner/domain/owner_logic.dart';
import '../features/owner/domain/owner_models.dart';
import '../features/owner/domain/owner_pro_logic.dart';
import '../features/owner/domain/owner_pro_models.dart';
import '../features/owner/domain/photo_upload.dart';
import '../features/venues/domain/pitch.dart';
import '../features/venues/domain/venue_photos.dart';
import 'demo_data.dart';
import 'demo_store.dart';

/// Ids of the demo venues the demo "işletmeci" owns (Mavi Çim: 09-23, Gece Kuşu: 12-06).
const List<String> demoOwnedVenueIds = <String>['demo-venue-1', demoOvernightVenueId];

/// In-memory [OwnerRepository] for the web preview. State lives in this object only; a reload
/// resets it. Mirrors the server rules the UI depends on: `slot_taken`, `invalid_range`,
/// `not_cancellable`, `slot_started`, `invalid_status`.
class DemoOwnerRepository implements OwnerRepository {
  DemoOwnerRepository(this._store) {
    _seed();
  }

  final DemoStore _store;

  final Map<String, List<Pitch>> _pitches = <String, List<Pitch>>{};
  final Map<String, List<DayHours>> _hours = <String, List<DayHours>>{};
  final List<Booking> _bookings = <Booking>[];
  final Map<String, OwnerContact> _contacts = <String, OwnerContact>{};
  final List<_DemoSeries> _series = <_DemoSeries>[];
  final Set<String> _blocked = <String>{}; // '<venueId>|<userId>'
  int _nextId = 1;

  Future<void> _latency() => Future<void>.delayed(const Duration(milliseconds: 150));

  List<DemoVenue> get _venues => [for (final id in demoOwnedVenueIds) _store.venueById(id)!];

  // --- Reads ---------------------------------------------------------------------------------

  @override
  Future<List<OwnerVenue>> fetchMyVenues() async {
    await _latency();
    return [for (final v in _venues) OwnerVenue(id: v.id, name: v.name, district: v.district)];
  }

  @override
  Future<List<Pitch>> fetchPitches(String venueId) async {
    await _latency();
    return List<Pitch>.of(_pitches[venueId] ?? const <Pitch>[]);
  }

  @override
  Future<List<DayHours>> fetchHours(String venueId) async {
    await _latency();
    return List<DayHours>.of(_hours[venueId] ?? [for (var d = 1; d <= 7; d++) DayHours.closed(d)]);
  }

  @override
  Future<void> saveHours(String venueId, List<DayHours> days) async {
    await _latency();
    _hours[venueId] = List<DayHours>.of(days);
  }

  @override
  Future<List<Booking>> fetchBookings({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) async {
    await _latency();
    _expireHolds();
    final list = _bookings
        .where((b) => b.venueId == venueId && !b.startsAt.isBefore(fromUtc) && b.startsAt.isBefore(toUtc))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return list;
  }

  @override
  Future<List<OwnerContact>> fetchContacts(List<String> userIds) async {
    await _latency();
    return [for (final id in userIds) if (_contacts[id] != null) _contacts[id]!];
  }

  // --- Writes --------------------------------------------------------------------------------

  Pitch? _pitch(String pitchId) {
    for (final list in _pitches.values) {
      for (final p in list) {
        if (p.id == pitchId) return p;
      }
    }
    return null;
  }

  String _venueOfPitch(String pitchId) {
    for (final entry in _pitches.entries) {
      if (entry.value.any((p) => p.id == pitchId)) return entry.key;
    }
    throw AppException.fromCode('forbidden');
  }

  void _expireHolds() {
    final now = _store.now();
    for (var i = 0; i < _bookings.length; i++) {
      final b = _bookings[i];
      if (b.status == BookingStatus.pendingPayment && b.holdExpiresAt != null && !b.holdExpiresAt!.isAfter(now)) {
        _bookings[i] = b.copyWith(status: BookingStatus.expired);
      }
    }
  }

  bool _overlaps(String pitchId, DateTime start, DateTime end) {
    final now = _store.now();
    return _bookings.any((b) =>
        b.pitchId == pitchId && isLiveOwnerBooking(b, now) && b.startsAt.isBefore(end) && b.endsAt.isAfter(start));
  }

  Booking _make({
    required Pitch pitch,
    required String venueId,
    required String source,
    required BookingStatus status,
    required DateTime startsAt,
    DateTime? endsAt,
    String? userId,
    String? customerName,
    String? customerPhone,
    String? note,
    DateTime? holdExpiresAt,
    String? seriesId,
  }) {
    final venue = _store.venueById(venueId)!;
    final end = endsAt ?? startsAt.add(Duration(minutes: pitch.slotMinutes));
    final minutes = end.difference(startsAt).inMinutes;
    return Booking(
      id: 'demo-owner-booking-${_nextId++}',
      pitchId: pitch.id,
      venueId: venueId,
      userId: userId,
      source: source,
      status: status,
      startsAt: startsAt,
      endsAt: end,
      priceKurus: source == 'block' ? 0 : pitch.hourlyPriceKurus * minutes ~/ 60,
      depositKurus: source == 'app' ? pitch.depositKurus : 0,
      commissionKurus: 0,
      holdExpiresAt: holdExpiresAt,
      pitchName: pitch.name,
      pitchFormat: pitch.format,
      venueName: venue.name,
      venueDistrict: venue.district,
      cancellationWindowHours: venue.cancellationWindowHours,
      customerName: customerName,
      customerPhone: customerPhone,
      note: note,
      seriesId: seriesId,
    );
  }

  @override
  Future<Booking> createManualBooking({
    required String pitchId,
    required DateTime startsAt,
    required DateTime endsAt,
    required String source,
    String? customerName,
    String? customerPhone,
    String? note,
  }) async {
    await _latency();
    if (source != 'manual' && source != 'block') throw AppException.fromCode('invalid_source');
    final pitch = _pitch(pitchId);
    if (pitch == null) throw AppException.fromCode('forbidden');
    if (!endsAt.isAfter(startsAt) || endsAt.difference(startsAt) > const Duration(hours: 24)) {
      throw AppException.fromCode('invalid_range');
    }
    _expireHolds();
    if (_overlaps(pitchId, startsAt, endsAt)) throw AppException.fromCode('slot_taken');
    final booking = _make(
      pitch: pitch,
      venueId: _venueOfPitch(pitchId),
      source: source,
      status: BookingStatus.confirmed,
      startsAt: startsAt.toUtc(),
      endsAt: endsAt.toUtc(),
      customerName: customerName,
      customerPhone: customerPhone,
      note: note,
    );
    _bookings.add(booking);
    return booking;
  }

  int _indexOf(String bookingId) => _bookings.indexWhere((b) => b.id == bookingId);

  @override
  Future<Booking> cancelBooking(String bookingId, {String? reason}) async {
    await _latency();
    _expireHolds();
    final i = _indexOf(bookingId);
    if (i < 0) throw AppException.fromCode('forbidden');
    final b = _bookings[i];
    if (b.status != BookingStatus.confirmed && b.status != BookingStatus.pendingPayment) {
      throw AppException.fromCode('not_cancellable');
    }
    final now = _store.now();
    if (!b.startsAt.isAfter(now)) throw AppException.fromCode('slot_started');
    _bookings[i] = b.copyWith(status: BookingStatus.cancelled, cancelledAt: now);
    return _bookings[i];
  }

  @override
  Future<Booking> markAttendance(String bookingId, {required bool attended}) async {
    await _latency();
    final i = _indexOf(bookingId);
    if (i < 0) throw AppException.fromCode('forbidden');
    final b = _bookings[i];
    final marked =
        b.status == BookingStatus.confirmed || b.status == BookingStatus.completed || b.status == BookingStatus.noShow;
    if (!marked || b.source == 'block' || b.startsAt.isAfter(_store.now())) {
      throw AppException.fromCode('invalid_status');
    }
    _bookings[i] = b.copyWith(status: attended ? BookingStatus.completed : BookingStatus.noShow);
    return _bookings[i];
  }

  @override
  Future<Pitch> updatePitch({
    required String pitchId,
    required int hourlyPriceKurus,
    required int depositKurus,
    required bool isActive,
  }) async {
    await _latency();
    final venueId = _venueOfPitch(pitchId);
    final list = _pitches[venueId]!;
    final index = list.indexWhere((p) => p.id == pitchId);
    final old = list[index];
    if (hourlyPriceKurus <= 0 ||
        depositKurus < 0 ||
        !depositWithinPrice(
          depositKurus: depositKurus,
          hourlyPriceKurus: hourlyPriceKurus,
          slotMinutes: old.slotMinutes,
        )) {
      throw const AppException('invalid_range', S.depositTooHigh);
    }
    final updated = Pitch(
      id: old.id,
      name: old.name,
      format: old.format,
      isIndoor: old.isIndoor,
      hourlyPriceKurus: hourlyPriceKurus,
      depositKurus: depositKurus,
      slotMinutes: old.slotMinutes,
      sortOrder: old.sortOrder,
      isActive: isActive,
    );
    list[index] = updated;
    return updated;
  }



  // --- Venue photos ---------------------------------------------------------------------------

  @override
  Future<VenuePhotoSet> fetchVenuePhotos(String venueId) async {
    await _latency();
    return _store.photosOf(venueId);
  }

  /// Demo "upload": the bytes stay in memory under a path the photo widget resolves.
  @override
  Future<String> uploadVenuePhoto({required String venueId, required Uint8List bytes, required String extension}) async {
    await _latency();
    final path = 'local/${randomUuidV4()}.$extension';
    LocalPhotoRegistry.put(path, bytes);
    return path;
  }

  @override
  Future<void> saveVenuePhotos(String venueId, VenuePhotoSet photos) async {
    await _latency();
    if (photos.paths.length > VenuePhotoSet.maxPhotos) throw AppException.fromCode('invalid_input');
    _store.venuePhotos[venueId] = VenuePhotoSet(
      paths: photos.paths,
      cover: photos.cover,
      labels: cleanPhotoLabels(photos.labels, photos.paths),
    );
  }

  @override
  Future<void> deleteVenuePhotoObject(String path) async => LocalPhotoRegistry.remove(path);

  // --- Pro package ---------------------------------------------------------------------------

  /// The demo venues are on a 90-day Pro trial, so the whole package can be shown.
  @override
  Future<OwnerPlan> fetchPlan(String venueId) async {
    await _latency();
    return OwnerPlan(isPro: true, hasPro: true, expiresAt: _store.now().add(const Duration(days: 90)));
  }

  @override
  Future<List<BookingSeries>> fetchSeries(String venueId) async {
    await _latency();
    final now = _store.now();
    final list = <BookingSeries>[];
    for (final s in _series.where((s) => s.venueId == venueId)) {
      final future = _bookings
          .where((b) => b.seriesId == s.id && b.status == BookingStatus.confirmed && b.startsAt.isAfter(now))
          .toList()
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
      list.add(BookingSeries(
        id: s.id,
        pitchId: s.pitch.id,
        pitchName: s.pitch.name,
        customerName: s.customerName,
        customerPhone: s.customerPhone,
        note: s.note,
        isoWeekday: s.isoWeekday,
        localStartMinutes: s.startMinutes,
        durationMinutes: s.durationMinutes,
        weeks: s.weeks,
        upcoming: future.length,
        cancelledAt: s.cancelledAt,
        nextStartsAt: future.isEmpty ? null : future.first.startsAt,
      ));
    }
    list.sort((a, b) {
      if (a.stopped != b.stopped) return a.stopped ? 1 : -1;
      final d = a.isoWeekday.compareTo(b.isoWeekday);
      return d != 0 ? d : a.localStartMinutes.compareTo(b.localStartMinutes);
    });
    return list;
  }

  @override
  Future<SeriesResult> createSeries({
    required String pitchId,
    required DateTime firstStartsAt,
    required int durationMinutes,
    required int weeks,
    required String customerName,
    String? customerPhone,
    String? note,
  }) async {
    await _latency();
    final pitch = _pitch(pitchId);
    if (pitch == null) throw AppException.fromCode('forbidden');
    if (weeks < 1 || weeks > 26) throw AppException.fromCode('invalid_weeks');
    if (durationMinutes < 30 || durationMinutes > 240) throw AppException.fromCode('invalid_range');
    if (customerName.trim().isEmpty) throw AppException.fromCode('customer_name_required');
    return _addSeries(
      pitch: pitch,
      firstStartsAt: firstStartsAt,
      durationMinutes: durationMinutes,
      weeks: weeks,
      customerName: customerName.trim(),
      customerPhone: customerPhone,
      note: note,
    );
  }

  SeriesResult _addSeries({
    required Pitch pitch,
    required DateTime firstStartsAt,
    required int durationMinutes,
    required int weeks,
    required String customerName,
    String? customerPhone,
    String? note,
    bool seedHistory = false,
  }) {
    final now = _store.now();
    if (!seedHistory && firstStartsAt.isBefore(now.subtract(const Duration(hours: 1)))) {
      throw AppException.fromCode('slot_in_past');
    }
    final local = toIstanbul(firstStartsAt);
    final venueId = _venueOfPitch(pitch.id);
    final series = _DemoSeries(
      id: 'demo-series-${_nextId++}',
      venueId: venueId,
      pitch: pitch,
      customerName: customerName,
      customerPhone: customerPhone,
      note: note,
      isoWeekday: local.weekday,
      startMinutes: local.hour * 60 + local.minute,
      durationMinutes: durationMinutes,
      weeks: weeks,
    );
    _expireHolds();
    var created = 0, skipped = 0;
    for (final start in seriesStarts(
      firstDateWallClock: DateTime.utc(local.year, local.month, local.day),
      startMinutes: series.startMinutes,
      weeks: weeks,
    )) {
      final end = start.add(Duration(minutes: durationMinutes));
      final past = start.isBefore(now.subtract(const Duration(hours: 1)));
      if ((past && !seedHistory) || _overlaps(pitch.id, start, end) || (past && _takenInPast(pitch.id, start, end))) {
        skipped++;
        continue;
      }
      _bookings.add(_make(
        pitch: pitch,
        venueId: venueId,
        source: 'manual',
        status: past ? BookingStatus.completed : BookingStatus.confirmed,
        startsAt: start,
        endsAt: end,
        customerName: customerName,
        customerPhone: customerPhone,
        note: note,
        seriesId: series.id,
      ));
      created++;
    }
    if (created == 0) throw AppException.fromCode('no_slots_available');
    _series.add(series);
    return SeriesResult(created: created, skipped: skipped);
  }

  /// A played (or missed) booking already uses this past slot.
  bool _takenInPast(String pitchId, DateTime start, DateTime end) => _bookings.any((b) =>
      b.pitchId == pitchId &&
      (b.status == BookingStatus.completed || b.status == BookingStatus.noShow || b.status == BookingStatus.confirmed) &&
      b.startsAt.isBefore(end) &&
      b.endsAt.isAfter(start));

  @override
  Future<int> cancelSeries(String seriesId) async {
    await _latency();
    final s = _series.where((x) => x.id == seriesId).firstOrNull;
    if (s == null) throw AppException.fromCode('forbidden');
    final now = _store.now();
    var count = 0;
    for (var i = 0; i < _bookings.length; i++) {
      final b = _bookings[i];
      if (b.seriesId == seriesId && b.status == BookingStatus.confirmed && b.startsAt.isAfter(now)) {
        _bookings[i] = b.copyWith(status: BookingStatus.cancelled, cancelledAt: now);
        count++;
      }
    }
    s.cancelledAt ??= now;
    return count;
  }

  @override
  Future<List<CustomerStat>> fetchCustomerStats(String venueId) async {
    await _latency();
    final now = _store.now();
    final groups = <String, List<Booking>>{};
    for (final b in _bookings) {
      if (b.venueId != venueId || b.startsAt.isBefore(now.subtract(const Duration(days: 365)))) continue;
      if (b.source == 'block' || b.status == BookingStatus.pendingPayment || b.status == BookingStatus.expired) continue;
      final String key;
      if (b.source == 'app') {
        if (b.userId == null) continue;
        key = 'u:${b.userId}';
      } else {
        final digits = (b.customerPhone ?? '').replaceAll(RegExp(r'\D'), '');
        final name = (b.customerName ?? '').trim().toLowerCase();
        if (digits.isEmpty && name.isEmpty) continue;
        key = digits.isNotEmpty ? 'p:${digits.length > 10 ? digits.substring(digits.length - 10) : digits}' : 'n:$name';
      }
      groups.putIfAbsent(key, () => <Booking>[]).add(b);
    }
    final stats = <CustomerStat>[];
    groups.forEach((key, list) {
      list.sort((a, b) => b.startsAt.compareTo(a.startsAt));
      final first = list.first;
      final isApp = first.source == 'app';
      final contact = isApp ? _contacts[first.userId] : null;
      stats.add(CustomerStat(
        key: key,
        userId: isApp ? first.userId : null,
        fullName: isApp ? contact?.fullName : first.customerName,
        phone: isApp ? contact?.phone : first.customerPhone,
        isApp: isApp,
        bookings: list.where((b) => b.status != BookingStatus.cancelled).length,
        completed: list.where((b) => b.status == BookingStatus.completed).length,
        noShow: list.where((b) => b.status == BookingStatus.noShow).length,
        cancelled: list.where((b) => b.status == BookingStatus.cancelled).length,
        lastStartsAt: first.startsAt,
        blocked: isApp && _blocked.contains('$venueId|${first.userId}'),
      ));
    });
    stats.sort((a, b) {
      final n = b.noShow.compareTo(a.noShow);
      if (n != 0) return n;
      final c = b.bookings.compareTo(a.bookings);
      return c != 0 ? c : (b.lastStartsAt ?? now).compareTo(a.lastStartsAt ?? now);
    });
    return stats;
  }

  @override
  Future<void> setCustomerBlocked({
    required String venueId,
    required String userId,
    required bool blocked,
    String? reason,
  }) async {
    await _latency();
    if (blocked && !_bookings.any((b) => b.venueId == venueId && b.userId == userId && b.source == 'app')) {
      throw AppException.fromCode('customer_not_found');
    }
    final key = '$venueId|$userId';
    blocked ? _blocked.add(key) : _blocked.remove(key);
  }

  @override
  Future<VenueReport> fetchReport({required String venueId, required DateTime from, required DateTime to}) async {
    await _latency();
    _expireHolds();
    return buildVenueReport(
      bookings: _bookings.where((b) => b.venueId == venueId).toList(),
      hours: _hours[venueId] ?? const <DayHours>[],
      activePitches: (_pitches[venueId] ?? const <Pitch>[]).where((p) => p.isActive).length,
      from: from,
      to: to,
    );
  }

  // --- Seed ----------------------------------------------------------------------------------

  /// Istanbul wall-clock [hour] on the business day [daysFromToday] away, as a UTC instant.
  /// Hours below 6 belong to the next calendar day (overnight venue).
  DateTime _at(int daysFromToday, int hour) {
    final today = businessDayToday(_store.now());
    final extraDay = hour < businessDayStartHour ? 1 : 0;
    return DateTime.utc(today.year, today.month, today.day + daysFromToday + extraDay, hour).subtract(istanbulOffset);
  }

  void _seed() {
    for (final v in _venues) {
      _pitches[v.id] = List<Pitch>.of(v.pitches);
      _hours[v.id] = [
        for (var d = 1; d <= 7; d++)
          DayHours(isoWeekday: d, closed: false, openMinutes: v.openMinutes, closeMinutes: v.closeMinutes),
      ];
    }
    _contacts['demo-customer-1'] = const OwnerContact(userId: 'demo-customer-1', fullName: 'Elif Demir', phone: '+905550000101');
    _contacts['demo-customer-2'] = const OwnerContact(userId: 'demo-customer-2', fullName: 'Burak Aydın', phone: '+905550000102');
    _contacts['demo-customer-3'] = const OwnerContact(userId: 'demo-customer-3', fullName: 'Selin Koç', phone: '+905550000103');

    final v1 = _pitches['demo-venue-1']!;
    final v2 = _pitches[demoOvernightVenueId]!;
    final now = _store.now();

    void app(Pitch p, String venue, int day, int hour, String user, {BookingStatus status = BookingStatus.confirmed}) {
      _bookings.add(_make(
        pitch: p,
        venueId: venue,
        source: 'app',
        status: status,
        startsAt: _at(day, hour),
        userId: user,
        holdExpiresAt: status == BookingStatus.pendingPayment ? now.add(const Duration(minutes: 8)) : null,
      ));
    }

    void manual(Pitch p, String venue, int day, int hour, String name, String phone, {String? note}) {
      _bookings.add(_make(
        pitch: p,
        venueId: venue,
        source: 'manual',
        status: BookingStatus.confirmed,
        startsAt: _at(day, hour),
        customerName: name,
        customerPhone: phone,
        note: note,
      ));
    }

    void block(Pitch p, String venue, int day, int hour, {String? note}) {
      _bookings.add(_make(
        pitch: p,
        venueId: venue,
        source: 'block',
        status: BookingStatus.confirmed,
        startsAt: _at(day, hour),
        note: note,
      ));
    }

    // Mavi Çim (09-23): a mix for today, a finished evening yesterday and some days ahead.
    app(v1[0], 'demo-venue-1', 0, 20, 'demo-customer-1');
    app(v1[0], 'demo-venue-1', 0, 21, 'demo-customer-2');
    manual(v1[0], 'demo-venue-1', 0, 18, 'Ahmet Yılmaz', '+905550000201', note: 'Kalan ücret sahada ödenecek');
    block(v1[1], 'demo-venue-1', 0, 19, note: 'Zemin bakımı');
    app(v1[1], 'demo-venue-1', 0, 20, 'demo-customer-3', status: BookingStatus.pendingPayment);
    manual(v1[2], 'demo-venue-1', 0, 22, 'Mehmet Kaya', '+905550000202');
    app(v1[0], 'demo-venue-1', -1, 20, 'demo-customer-2');
    manual(v1[1], 'demo-venue-1', -1, 21, 'Cem Arslan', '+905550000203');
    app(v1[0], 'demo-venue-1', 1, 19, 'demo-customer-1');
    manual(v1[2], 'demo-venue-1', 1, 21, 'Kerem Şahin', '+905550000204');
    block(v1[1], 'demo-venue-1', 2, 18);
    app(v1[1], 'demo-venue-1', 3, 20, 'demo-customer-3');

    // Gece Kuşu (12-06, overnight).
    app(v2[0], demoOvernightVenueId, 0, 21, 'demo-customer-2');
    manual(v2[1], demoOvernightVenueId, 0, 23, 'Oğuz Tan', '+905550000205', note: 'Vardiya çıkışı');
    block(v2[1], demoOvernightVenueId, 0, 15, note: 'Turnuva hazırlığı');
    app(v2[0], demoOvernightVenueId, 0, 1, 'demo-customer-1');
    app(v2[0], demoOvernightVenueId, 1, 20, 'demo-customer-3');
    manual(v2[0], demoOvernightVenueId, -1, 22, 'Hakan Çelik', '+905550000206');

    // A fixed team that has played every week for a month and keeps playing (Pro: sabit rezervasyon).
    _addSeries(
      pitch: v1[2],
      firstStartsAt: _at(-24, 21),
      durationMinutes: v1[2].slotMinutes,
      weeks: 16,
      customerName: 'Akşamcılar – Emre',
      customerPhone: '+905550000301',
      note: 'Ücret ay sonunda toplu',
      seedHistory: true,
    );
    _addSeries(
      pitch: v1[0],
      firstStartsAt: _at(2, 22),
      durationMinutes: v1[0].slotMinutes,
      weeks: 8,
      customerName: 'Ofis Ligi – Deniz',
      customerPhone: '+905550000302',
    );

    // Thirty days of history at Mavi Çim: busy evenings, quieter days, a few no-shows, so the customer
    // list and the report look like a real venue. Deterministic, so screenshots and tests are stable.
    const names = <(String, String)>[
      ('Ahmet Yılmaz', '+905550000201'),
      ('Kerem Şahin', '+905550000204'),
      ('Mert Öz', '+905550000207'),
      ('Cem Arslan', '+905550000203'),
      ('Mehmet Kaya', '+905550000202'),
      ('Onur Ekinci', '+905550000208'),
      ('Barış Uçar', '+905550000209'),
    ];
    const users = <String>['demo-customer-1', 'demo-customer-2', 'demo-customer-3'];
    var n = 0;
    for (var day = -30; day <= -1; day++) {
      final weekend = toIstanbul(_at(day, 12)).weekday >= DateTime.saturday;
      final hoursOfDay = <int>[if (weekend) ...[11, 13, 15, 17], 18, 19, 20, 21, 22];
      for (var pi = 0; pi < v1.length; pi++) {
        for (final hour in hoursOfDay) {
          n++;
          if ((day * 7 + hour * 3 + pi * 5).abs() % 10 < 3) continue; // about 70 % of these slots are played
          final start = _at(day, hour);
          final end = start.add(Duration(minutes: v1[pi].slotMinutes));
          if (_takenInPast(v1[pi].id, start, end)) continue;
          final viaApp = n % 4 == 0;
          final who = names[n % names.length];
          final user = users[n % users.length];
          // A couple of habitual no-shows (what the blocklist is for); everyone else turns up.
          final absent = (viaApp && user == 'demo-customer-2' && n % 5 == 0) || (!viaApp && who.$1 == 'Barış Uçar' && n % 5 == 0);
          final status = absent ? BookingStatus.noShow : BookingStatus.completed;
          _bookings.add(_make(
            pitch: v1[pi],
            venueId: 'demo-venue-1',
            source: viaApp ? 'app' : 'manual',
            status: status,
            startsAt: start,
            endsAt: end,
            userId: viaApp ? user : null,
            customerName: viaApp ? null : who.$1,
            customerPhone: viaApp ? null : who.$2,
          ));
        }
      }
    }
  }
}

/// A recurring series of the demo owner.
class _DemoSeries {
  _DemoSeries({
    required this.id,
    required this.venueId,
    required this.pitch,
    required this.customerName,
    required this.isoWeekday,
    required this.startMinutes,
    required this.durationMinutes,
    required this.weeks,
    this.customerPhone,
    this.note,
  });

  final String id;
  final String venueId;
  final Pitch pitch;
  final String customerName;
  final String? customerPhone;
  final String? note;
  final int isoWeekday;
  final int startMinutes;
  final int durationMinutes;
  final int weeks;
  DateTime? cancelledAt;
}
