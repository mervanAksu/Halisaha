import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_widget.dart';
import '../domain/owner_models.dart';
import '../domain/owner_pro_models.dart';
import 'owner_pro_providers.dart';

/// "Raporlar": occupancy, estimated revenue and no-shows of a period (Pro).
class OwnerReportScreen extends ConsumerStatefulWidget {
  const OwnerReportScreen({super.key, required this.venue});

  final OwnerVenue venue;

  @override
  ConsumerState<OwnerReportScreen> createState() => _OwnerReportScreenState();
}

class _OwnerReportScreenState extends ConsumerState<OwnerReportScreen> {
  ReportRange _range = ReportRange.last30;

  static String _label(ReportRange r) => switch (r) {
        ReportRange.last7 => S.reportLast7,
        ReportRange.last30 => S.reportLast30,
        ReportRange.next14 => S.reportNext14,
      };

  @override
  Widget build(BuildContext context) {
    final key = (venueId: widget.venue.id, range: _range);
    final report = ref.watch(ownerReportProvider(key));
    return Scaffold(
      appBar: AppBar(title: const Text(S.proReportTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.xs,
            children: [
              for (final r in ReportRange.values)
                ChoiceChip(label: Text(_label(r)), selected: r == _range, onSelected: (_) => setState(() => _range = r)),
            ],
          ),
          const SizedBox(height: AppSpacing.l),
          AsyncValueWidget<VenueReport>(
            value: report,
            onRetry: () => ref.invalidate(ownerReportProvider(key)),
            data: (r) => _ReportBody(report: r),
          ),
        ],
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.report});

  final VenueReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final t = context.tokens;
    final theme = Theme.of(context);
    final split = S.reportSplit
        .replaceAll('{app}', '${r.appBookings}')
        .replaceAll('{manual}', '${r.manualBookings}')
        .replaceAll('{series}', '${r.seriesBookings}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Kpi(
                label: S.reportOccupancy,
                value: '%${r.percent}',
                hint: '${(r.bookedMinutes / 60).round()} / ${(r.capacityMinutes / 60).round()} ${S.reportHours}',
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(child: _Kpi(label: S.reportRevenue, value: formatTry(r.revenueKurus))),
          ],
        ),
        const SizedBox(height: AppSpacing.s),
        Row(
          children: [
            Expanded(child: _Kpi(label: S.reportMatches, value: '${r.matches}', hint: split)),
            const SizedBox(width: AppSpacing.s),
            Expanded(child: _Kpi(label: S.reportNoShow, value: '${r.noShow} / ${r.cancelled}', danger: r.noShow > 0)),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        Text(S.reportByWeekday, style: theme.textTheme.titleMedium),
        Text(S.reportByWeekdayHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.m),
        for (final d in r.byWeekday)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.s),
            child: Row(
              children: [
                SizedBox(width: 92, child: Text(S.weekdayNames[d.isoWeekday - 1], style: theme.textTheme.bodySmall)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: d.capacityMinutes == 0 ? 0 : d.percent / 100,
                      minHeight: 12,
                      backgroundColor: t.disabledSlot,
                      color: t.brand,
                    ),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text('%${d.percent}', textAlign: TextAlign.right, style: theme.textTheme.labelLarge),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.s),
        Text(S.reportRevenueNote, style: theme.textTheme.bodySmall?.copyWith(color: t.textSecondary)),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, this.hint, this.danger = false});

  final String label;
  final String value;
  final String? hint;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(), style: theme.textTheme.labelSmall?.copyWith(color: t.textSecondary)),
          const SizedBox(height: AppSpacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: numericStyle(context, size: 26, weight: FontWeight.w700, color: danger ? t.danger : t.brand)),
          ),
          if (hint != null) Text(hint!, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
