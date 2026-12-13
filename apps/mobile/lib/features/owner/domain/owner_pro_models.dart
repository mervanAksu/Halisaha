import '../../../core/utils/json_utils.dart';

/// Package of a venue (ADR-13), from RPC `owner_get_plan`.
class OwnerPlan {
  const OwnerPlan({required this.isPro, required this.hasPro, this.expiresAt});

  factory OwnerPlan.fromJson(Map<String, dynamic> json) => OwnerPlan(
        isPro: json['plan'] == 'pro',
        hasPro: json['has_pro'] == true,
        expiresAt: parseUtcOrNull(json['plan_expires_at']),
      );

  static const OwnerPlan free = OwnerPlan(isPro: false, hasPro: false);

  /// The stored plan is `pro` (it may have expired).
  final bool isPro;

  /// Pro features are usable right now.
  final bool hasPro;
  final DateTime? expiresAt;

  bool get expired => isPro && !hasPro;
}

/// A weekly recurring booking ("sabit rezervasyon"), from RPC `owner_list_booking_series`.
class BookingSeries {
  const BookingSeries({
    required this.id,
    required this.pitchId,
    required this.pitchName,
    required this.customerName,
    required this.isoWeekday,
    required this.localStartMinutes,
    required this.durationMinutes,
    required this.weeks,
    required this.upcoming,
    this.customerPhone,
    this.note,
    this.cancelledAt,
    this.nextStartsAt,
  });

  factory BookingSeries.fromJson(Map<String, dynamic> json) {
    final start = (json['local_start'] as String).split(':');
    return BookingSeries(
      id: json['id'] as String,
      pitchId: json['pitch_id'] as String,
      pitchName: (json['pitch_name'] as String?) ?? '',
      customerName: (json['customer_name'] as String?) ?? '',
      customerPhone: json['customer_phone'] as String?,
      note: json['note'] as String?,
      isoWeekday: asInt(json['iso_weekday']),
      localStartMinutes: int.parse(start[0]) * 60 + int.parse(start[1]),
      durationMinutes: asInt(json['duration_minutes']),
      weeks: asInt(json['weeks']),
      upcoming: asInt(json['upcoming']),
      cancelledAt: parseUtcOrNull(json['cancelled_at']),
      nextStartsAt: parseUtcOrNull(json['next_starts_at']),
    );
  }

  final String id;
  final String pitchId;
  final String pitchName;
  final String customerName;
  final String? customerPhone;
  final String? note;
  final int isoWeekday;

  /// Istanbul wall-clock start, minutes after midnight.
  final int localStartMinutes;
  final int durationMinutes;
  final int weeks;

  /// Confirmed future matches left in the series.
  final int upcoming;
  final DateTime? cancelledAt;
  final DateTime? nextStartsAt;

  bool get stopped => cancelledAt != null;
}

/// Result of RPC `owner_create_booking_series`.
class SeriesResult {
  const SeriesResult({required this.created, required this.skipped});

  factory SeriesResult.fromJson(Map<String, dynamic> json) => SeriesResult(
        created: asInt(json['created']),
        skipped: (json['skipped'] as List<dynamic>? ?? const <dynamic>[]).length,
      );

  final int created;

  /// Weeks left out because the slot was taken or already past.
  final int skipped;
}

/// One customer of a venue over the last 12 months, from RPC `owner_customer_stats`.
class CustomerStat {
  const CustomerStat({
    required this.key,
    required this.isApp,
    required this.bookings,
    required this.completed,
    required this.noShow,
    required this.cancelled,
    required this.blocked,
    this.userId,
    this.fullName,
    this.phone,
    this.lastStartsAt,
  });

  factory CustomerStat.fromJson(Map<String, dynamic> json) => CustomerStat(
        key: json['customer_key'] as String,
        userId: json['user_id'] as String?,
        fullName: json['full_name'] as String?,
        phone: json['phone'] as String?,
        isApp: json['is_app'] == true,
        bookings: asInt(json['bookings']),
        completed: asInt(json['completed']),
        noShow: asInt(json['no_show']),
        cancelled: asInt(json['cancelled']),
        lastStartsAt: parseUtcOrNull(json['last_starts_at']),
        blocked: json['blocked'] == true,
      );

  final String key;
  final String? userId;

  /// Null for an app customer the KVKK rule hides (no real booking here in the last 180 days).
  final String? fullName;
  final String? phone;
  final bool isApp;
  final int bookings;
  final int completed;
  final int noShow;
  final int cancelled;
  final DateTime? lastStartsAt;
  final bool blocked;

  /// Only app customers can be put on the blocklist.
  bool get canBlock => isApp && userId != null;

  CustomerStat withBlocked(bool value) => CustomerStat(
        key: key,
        userId: userId,
        fullName: fullName,
        phone: phone,
        isApp: isApp,
        bookings: bookings,
        completed: completed,
        noShow: noShow,
        cancelled: cancelled,
        lastStartsAt: lastStartsAt,
        blocked: value,
      );
}

/// Occupancy of one ISO weekday in a report.
class WeekdayLoad {
  const WeekdayLoad({required this.isoWeekday, required this.capacityMinutes, required this.bookedMinutes});

  final int isoWeekday;
  final int capacityMinutes;
  final int bookedMinutes;

  int get percent => occupancyPercent(bookedMinutes, capacityMinutes);
}

/// Occupancy / revenue report of a venue, from RPC `owner_venue_report`.
class VenueReport {
  const VenueReport({
    required this.capacityMinutes,
    required this.bookedMinutes,
    required this.blockedMinutes,
    required this.revenueKurus,
    required this.appBookings,
    required this.manualBookings,
    required this.seriesBookings,
    required this.noShow,
    required this.cancelled,
    required this.byWeekday,
  });

  factory VenueReport.fromJson(Map<String, dynamic> json) => VenueReport(
        capacityMinutes: asInt(json['capacity_minutes']),
        bookedMinutes: asInt(json['booked_minutes']),
        blockedMinutes: asInt(json['blocked_minutes']),
        revenueKurus: asInt(json['revenue_kurus']),
        appBookings: asInt(json['app_bookings']),
        manualBookings: asInt(json['manual_bookings']),
        seriesBookings: asInt(json['series_bookings']),
        noShow: asInt(json['no_show']),
        cancelled: asInt(json['cancelled']),
        byWeekday: [
          for (final d in (json['by_weekday'] as List<dynamic>? ?? const <dynamic>[]))
            WeekdayLoad(
              isoWeekday: asInt((d as Map)['iso_weekday']),
              capacityMinutes: asInt(d['capacity_minutes']),
              bookedMinutes: asInt(d['booked_minutes']),
            ),
        ],
      );

  final int capacityMinutes;
  final int bookedMinutes;
  final int blockedMinutes;

  /// Full price of confirmed + played bookings: an estimate, the rest is paid at the venue.
  final int revenueKurus;
  final int appBookings;
  final int manualBookings;
  final int seriesBookings;
  final int noShow;
  final int cancelled;
  final List<WeekdayLoad> byWeekday;

  int get percent => occupancyPercent(bookedMinutes, capacityMinutes);
  int get matches => appBookings + manualBookings;
}

/// Rounded share in percent; 0 when there is no capacity.
int occupancyPercent(int part, int whole) => whole <= 0 ? 0 : (part * 100 / whole).round();

/// Report periods offered in the app.
enum ReportRange { last7, last30, next14 }
