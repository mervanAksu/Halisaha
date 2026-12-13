import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/formatters.dart';
import '../domain/owner_pro_logic.dart';
import '../domain/owner_pro_models.dart';
import 'owner_providers.dart';

final ownerPlanProvider = FutureProvider.autoDispose.family<OwnerPlan, String>((ref, venueId) {
  return ref.watch(ownerRepositoryProvider).fetchPlan(venueId);
});

final ownerSeriesProvider = FutureProvider.autoDispose.family<List<BookingSeries>, String>((ref, venueId) {
  return ref.watch(ownerRepositoryProvider).fetchSeries(venueId);
});

final ownerCustomerStatsProvider = FutureProvider.autoDispose.family<List<CustomerStat>, String>((ref, venueId) {
  return ref.watch(ownerRepositoryProvider).fetchCustomerStats(venueId);
});

typedef OwnerReportKey = ({String venueId, ReportRange range});

final ownerReportProvider = FutureProvider.autoDispose.family<VenueReport, OwnerReportKey>((ref, key) {
  final dates = reportRangeDates(key.range, istanbulToday());
  return ref.watch(ownerRepositoryProvider).fetchReport(venueId: key.venueId, from: dates.from, to: dates.to);
});

/// Writes of the Pro screens. Each refreshes what shows the changed data, calendar included.
class OwnerProActions {
  OwnerProActions(this._ref);

  final Ref _ref;

  void _refreshCalendar() {
    _ref.invalidate(ownerDayBookingsProvider);
    _ref.invalidate(ownerUpcomingProvider);
    _ref.invalidate(ownerSeriesProvider);
    _ref.invalidate(ownerReportProvider);
  }

  Future<SeriesResult> createSeries({
    required String pitchId,
    required DateTime firstStartsAt,
    required int durationMinutes,
    required int weeks,
    required String customerName,
    String? customerPhone,
    String? note,
  }) async {
    final result = await _ref.read(ownerRepositoryProvider).createSeries(
          pitchId: pitchId,
          firstStartsAt: firstStartsAt,
          durationMinutes: durationMinutes,
          weeks: weeks,
          customerName: customerName,
          customerPhone: customerPhone,
          note: note,
        );
    _refreshCalendar();
    _ref.invalidate(ownerCustomerStatsProvider);
    return result;
  }

  Future<int> cancelSeries(String seriesId) async {
    final count = await _ref.read(ownerRepositoryProvider).cancelSeries(seriesId);
    _refreshCalendar();
    return count;
  }

  Future<void> setBlocked({required String venueId, required String userId, required bool blocked, String? reason}) async {
    await _ref
        .read(ownerRepositoryProvider)
        .setCustomerBlocked(venueId: venueId, userId: userId, blocked: blocked, reason: reason);
    _ref.invalidate(ownerCustomerStatsProvider(venueId));
  }
}

final ownerProActionsProvider = Provider<OwnerProActions>((ref) => OwnerProActions(ref));
