import '../../../core/utils/formatters.dart';
import '../../booking/domain/booking.dart';
import 'owner_models.dart';
import 'owner_pro_models.dart';

/// Inclusive Istanbul calendar dates `(from, to)` of a report period, as wall-clock midnights.
({DateTime from, DateTime to}) reportRangeDates(ReportRange range, DateTime todayWallClock) {
  final today = DateTime.utc(todayWallClock.year, todayWallClock.month, todayWallClock.day);
  switch (range) {
    case ReportRange.last7:
      return (from: today.subtract(const Duration(days: 6)), to: today);
    case ReportRange.last30:
      return (from: today.subtract(const Duration(days: 29)), to: today);
    case ReportRange.next14:
      return (from: today, to: today.add(const Duration(days: 13)));
  }
}

/// Opening minutes of one day; `close <= open` runs past midnight (same rule as `owner_venue_report`).
int openMinutesOf(DayHours h) {
  if (h.closed) return 0;
  return h.closeMinutes > h.openMinutes ? h.closeMinutes - h.openMinutes : 1440 - (h.openMinutes - h.closeMinutes);
}

bool _played(Booking b) =>
    b.status == BookingStatus.confirmed || b.status == BookingStatus.completed || b.status == BookingStatus.noShow;

/// Same report as RPC `owner_venue_report`, computed locally (demo build and tests).
VenueReport buildVenueReport({
  required List<Booking> bookings,
  required List<DayHours> hours,
  required int activePitches,
  required DateTime from,
  required DateTime to,
}) {
  final capacity = <int, int>{for (var d = 1; d <= 7; d++) d: 0};
  final booked = <int, int>{for (var d = 1; d <= 7; d++) d: 0};
  final byDay = {for (final h in hours) h.isoWeekday: h};
  for (var day = from; !day.isAfter(to); day = day.add(const Duration(days: 1))) {
    final h = byDay[day.weekday];
    if (h != null) capacity[day.weekday] = capacity[day.weekday]! + openMinutesOf(h) * activePitches;
  }

  var blocked = 0, revenue = 0, app = 0, manual = 0, series = 0, noShow = 0, cancelled = 0;
  for (final b in bookings) {
    final local = toIstanbul(b.startsAt);
    final date = DateTime.utc(local.year, local.month, local.day);
    if (date.isBefore(from) || date.isAfter(to)) continue;
    final minutes = b.endsAt.difference(b.startsAt).inMinutes;
    final real = b.source == 'app' || b.source == 'manual';
    if (b.source == 'block' && (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed)) {
      blocked += minutes;
    }
    if (real && _played(b)) {
      booked[date.weekday] = booked[date.weekday]! + minutes;
      if (b.source == 'app') app++;
      if (b.source == 'manual') manual++;
    }
    if (real && (b.status == BookingStatus.confirmed || b.status == BookingStatus.completed)) revenue += b.priceKurus;
    if (b.seriesId != null && _played(b)) series++;
    if (b.status == BookingStatus.noShow) noShow++;
    if (real && b.status == BookingStatus.cancelled) cancelled++;
  }

  final days = [
    for (var d = 1; d <= 7; d++) WeekdayLoad(isoWeekday: d, capacityMinutes: capacity[d]!, bookedMinutes: booked[d]!),
  ];
  return VenueReport(
    capacityMinutes: days.fold(0, (s, d) => s + d.capacityMinutes),
    bookedMinutes: days.fold(0, (s, d) => s + d.bookedMinutes),
    blockedMinutes: blocked,
    revenueKurus: revenue,
    appBookings: app,
    manualBookings: manual,
    seriesBookings: series,
    noShow: noShow,
    cancelled: cancelled,
    byWeekday: days,
  );
}

/// UTC instants of a weekly series: the same Istanbul wall-clock time on [weeks] consecutive weeks.
List<DateTime> seriesStarts({required DateTime firstDateWallClock, required int startMinutes, required int weeks}) {
  return [
    for (var i = 0; i < weeks; i++)
      DateTime.utc(firstDateWallClock.year, firstDateWallClock.month, firstDateWallClock.day + 7 * i)
          .add(Duration(minutes: startMinutes))
          .subtract(istanbulOffset),
  ];
}
