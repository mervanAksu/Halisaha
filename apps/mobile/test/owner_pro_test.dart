import 'package:flutter_test/flutter_test.dart';
import 'package:halisaha/core/errors/app_exception.dart';
import 'package:halisaha/core/utils/formatters.dart';
import 'package:halisaha/demo/demo_owner_repository.dart';
import 'package:halisaha/demo/demo_store.dart';
import 'package:halisaha/features/booking/domain/booking.dart';
import 'package:halisaha/features/owner/domain/owner_models.dart';
import 'package:halisaha/features/owner/domain/owner_pro_logic.dart';
import 'package:halisaha/features/owner/domain/owner_pro_models.dart';

Booking _b({
  required String source,
  required BookingStatus status,
  required DateTime start,
  int minutes = 60,
  int price = 300000,
  String? seriesId,
}) =>
    Booking(
      id: 'b${start.millisecondsSinceEpoch}$source',
      pitchId: 'p1',
      venueId: 'v1',
      source: source,
      status: status,
      startsAt: start,
      endsAt: start.add(Duration(minutes: minutes)),
      priceKurus: price,
      depositKurus: 0,
      commissionKurus: 0,
      seriesId: seriesId,
    );

void main() {
  group('bookingColumns', () {
    test('never selects * or the commission column (F-06: Postgres refuses * without every column grant)', () {
      expect(bookingColumns.contains('*'), isFalse);
      expect(bookingColumns.contains('commission'), isFalse);
      expect(bookingColumns.split(', '), containsAll(<String>['id', 'status', 'starts_at', 'series_id']));
    });
  });

  group('model parsing', () {
    test('plan, series, result, customer, report', () {
      final plan = OwnerPlan.fromJson({'plan': 'pro', 'has_pro': false, 'plan_expires_at': '2026-12-01T00:00:00Z'});
      expect(plan.isPro && plan.expired && !plan.hasPro, isTrue);

      final s = BookingSeries.fromJson({
        'id': 's1', 'pitch_id': 'p1', 'pitch_name': 'Saha 1', 'customer_name': 'Ekip', 'iso_weekday': 2,
        'local_start': '21:30:00', 'duration_minutes': 90, 'first_date': '2026-12-15', 'weeks': 12,
        'cancelled_at': null, 'upcoming': 11, 'next_starts_at': '2026-12-22T18:30:00Z',
      });
      expect(s.localStartMinutes, 21 * 60 + 30);
      expect(s.stopped, isFalse);

      expect(SeriesResult.fromJson({'created': 3, 'skipped': [{'reason': 'slot_taken'}]}).skipped, 1);

      final c = CustomerStat.fromJson({
        'customer_key': 'u:x', 'user_id': 'x', 'full_name': null, 'phone': null, 'is_app': true,
        'bookings': 3, 'completed': 1, 'no_show': 2, 'cancelled': 0, 'last_starts_at': null, 'blocked': false,
      });
      expect(c.canBlock, isTrue);
      expect(c.withBlocked(true).blocked, isTrue);

      final r = VenueReport.fromJson({
        'capacity_minutes': 1200, 'booked_minutes': 300, 'blocked_minutes': 0, 'revenue_kurus': 900000,
        'app_bookings': 2, 'manual_bookings': 3, 'series_bookings': 1, 'no_show': 1, 'cancelled': 0,
        'by_weekday': [{'iso_weekday': 1, 'capacity_minutes': 600, 'booked_minutes': 150}],
      });
      expect(r.percent, 25);
      expect(r.matches, 5);
      expect(r.byWeekday.single.percent, 25);
    });
  });

  group('logic', () {
    test('occupancy percent', () {
      expect(occupancyPercent(1, 3), 33);
      expect(occupancyPercent(5, 0), 0);
    });

    test('report ranges are inclusive Istanbul dates', () {
      final today = DateTime.utc(2026, 12, 13);
      final last7 = reportRangeDates(ReportRange.last7, today);
      expect(last7.from, DateTime.utc(2026, 12, 7));
      expect(last7.to, today);
      final next = reportRangeDates(ReportRange.next14, today);
      expect(next.to.difference(next.from).inDays, 13);
    });

    test('weekly series keeps the Istanbul wall-clock time', () {
      final starts = seriesStarts(firstDateWallClock: DateTime.utc(2026, 12, 15), startMinutes: 21 * 60, weeks: 3);
      expect(starts, hasLength(3));
      for (final s in starts) {
        expect(toIstanbul(s).hour, 21);
        expect(toIstanbul(s).weekday, DateTime.tuesday);
      }
      expect(starts[1].difference(starts[0]), const Duration(days: 7));
    });

    test('overnight opening hours count past midnight', () {
      expect(openMinutesOf(const DayHours(isoWeekday: 1, closed: false, openMinutes: 12 * 60, closeMinutes: 6 * 60)), 18 * 60);
      expect(openMinutesOf(const DayHours.closed(2)), 0);
    });

    test('report matches the server rules', () {
      // Monday 2026-12-14, 20:00 Istanbul.
      final mon = DateTime.utc(2026, 12, 14, 17);
      final report = buildVenueReport(
        bookings: [
          _b(source: 'app', status: BookingStatus.completed, start: mon),
          _b(source: 'manual', status: BookingStatus.confirmed, start: mon.add(const Duration(hours: 1)), seriesId: 's'),
          _b(source: 'app', status: BookingStatus.noShow, start: mon.add(const Duration(hours: 2))),
          _b(source: 'manual', status: BookingStatus.cancelled, start: mon.add(const Duration(hours: 3))),
          _b(source: 'block', status: BookingStatus.confirmed, start: mon.subtract(const Duration(hours: 2)), price: 0),
          _b(source: 'app', status: BookingStatus.completed, start: mon.add(const Duration(days: 30))), // outside
        ],
        hours: [for (var d = 1; d <= 7; d++) DayHours(isoWeekday: d, closed: d == 7, openMinutes: 600, closeMinutes: 1380)],
        activePitches: 2,
        from: DateTime.utc(2026, 12, 14),
        to: DateTime.utc(2026, 12, 20),
      );
      expect(report.capacityMinutes, 6 * 780 * 2); // Sunday closed
      expect(report.bookedMinutes, 180); // completed + confirmed + no-show
      expect(report.blockedMinutes, 60);
      expect(report.revenueKurus, 600000); // no-show and cancelled bring no revenue
      expect(report.appBookings, 2);
      expect(report.manualBookings, 1);
      expect(report.seriesBookings, 1);
      expect(report.noShow, 1);
      expect(report.cancelled, 1);
      expect(report.byWeekday.first.bookedMinutes, 180);
      expect(report.byWeekday.last.capacityMinutes, 0);
    });
  });

  group('demo Pro package', () {
    // 2026-11-20 19:00 Istanbul, a Friday.
    final now = DateTime.utc(2026, 11, 20, 16);
    late DemoOwnerRepository repo;

    setUp(() => repo = DemoOwnerRepository(DemoStore(clock: () => now)));

    Future<AppException> failure(Future<Object?> Function() action) async {
      try {
        await action();
      } on AppException catch (e) {
        return e;
      }
      fail('expected an AppException');
    }

    test('demo venues are on Pro and come with sample series, customers and history', () async {
      expect((await repo.fetchPlan('demo-venue-1')).hasPro, isTrue);
      final series = await repo.fetchSeries('demo-venue-1');
      expect(series.length, greaterThanOrEqualTo(2));
      expect(series.every((s) => s.upcoming > 0 && !s.stopped), isTrue);
      final stats = await repo.fetchCustomerStats('demo-venue-1');
      expect(stats.first.noShow, greaterThan(0), reason: 'no-shows sort first');
      expect(stats.any((c) => !c.isApp), isTrue);
      final r = await repo.fetchReport(
          venueId: 'demo-venue-1', from: DateTime.utc(2026, 10, 22), to: DateTime.utc(2026, 11, 20));
      expect(r.capacityMinutes, greaterThan(0));
      expect(r.bookedMinutes, greaterThan(0));
      expect(r.noShow, greaterThan(0));
    });

    test('a new series skips weeks already taken and lands in the calendar', () async {
      final pitch = (await repo.fetchPitches('demo-venue-1')).first;
      // Saturday 21 Nov 2026 10:00 Istanbul; week 2 is pre-booked by phone.
      final first = DateTime.utc(2026, 11, 21, 7);
      await repo.createManualBooking(
        pitchId: pitch.id,
        startsAt: first.add(const Duration(days: 7)),
        endsAt: first.add(const Duration(days: 7, hours: 1)),
        source: 'manual',
        customerName: 'Telefon',
      );
      final result = await repo.createSeries(
          pitchId: pitch.id, firstStartsAt: first, durationMinutes: 60, weeks: 4, customerName: 'Cumartesi Ekibi');
      expect(result.created, 3);
      expect(result.skipped, 1);
      final booked = await repo.fetchBookings(
          venueId: 'demo-venue-1', fromUtc: first, toUtc: first.add(const Duration(days: 30)));
      expect(booked.where((b) => b.seriesId != null && b.customerName == 'Cumartesi Ekibi'), hasLength(3));

      final mine = (await repo.fetchSeries('demo-venue-1')).firstWhere((s) => s.customerName == 'Cumartesi Ekibi');
      expect(await repo.cancelSeries(mine.id), 3);
      final after = (await repo.fetchSeries('demo-venue-1')).firstWhere((s) => s.id == mine.id);
      expect(after.stopped, isTrue);
      expect(after.upcoming, 0);
    });

    test('series validation and fully booked weeks', () async {
      final pitch = (await repo.fetchPitches('demo-venue-1')).first;
      final first = DateTime.utc(2026, 11, 22, 7);
      expect((await failure(() => repo.createSeries(
              pitchId: pitch.id, firstStartsAt: first, durationMinutes: 60, weeks: 27, customerName: 'X')))
          .code, 'invalid_weeks');
      expect((await failure(() => repo.createSeries(
              pitchId: pitch.id, firstStartsAt: first, durationMinutes: 60, weeks: 2, customerName: ' ')))
          .code, 'customer_name_required');
      await repo.createSeries(pitchId: pitch.id, firstStartsAt: first, durationMinutes: 60, weeks: 1, customerName: 'A');
      expect((await failure(() => repo.createSeries(
              pitchId: pitch.id, firstStartsAt: first, durationMinutes: 60, weeks: 1, customerName: 'B')))
          .code, 'no_slots_available');
    });

    test('only app customers who booked here can be blocked', () async {
      final stats = await repo.fetchCustomerStats('demo-venue-1');
      final app = stats.firstWhere((c) => c.canBlock);
      await repo.setCustomerBlocked(venueId: 'demo-venue-1', userId: app.userId!, blocked: true);
      expect((await repo.fetchCustomerStats('demo-venue-1')).firstWhere((c) => c.key == app.key).blocked, isTrue);
      await repo.setCustomerBlocked(venueId: 'demo-venue-1', userId: app.userId!, blocked: false);
      expect((await repo.fetchCustomerStats('demo-venue-1')).firstWhere((c) => c.key == app.key).blocked, isFalse);
      expect((await failure(() => repo.setCustomerBlocked(venueId: 'demo-venue-1', userId: 'nobody', blocked: true)))
          .code, 'customer_not_found');
    });
  });
}
