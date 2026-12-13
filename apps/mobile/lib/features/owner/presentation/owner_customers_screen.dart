import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/async_value_widget.dart';
import '../../../core/widgets/empty_state.dart';
import '../domain/owner_models.dart';
import '../domain/owner_pro_models.dart';
import 'owner_pro_providers.dart';

/// "Müşteriler": last 12 months of customers with no-shows and the blocklist (Pro).
class OwnerCustomersScreen extends ConsumerWidget {
  const OwnerCustomersScreen({super.key, required this.venue});

  final OwnerVenue venue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(ownerCustomerStatsProvider(venue.id));
    return Scaffold(
      appBar: AppBar(title: const Text(S.proCustomersTitle)),
      body: AsyncValueWidget<List<CustomerStat>>(
        value: stats,
        onRetry: () => ref.invalidate(ownerCustomerStatsProvider(venue.id)),
        data: (list) {
          if (list.isEmpty) return const EmptyState(icon: Icons.groups_outlined, message: S.customersEmpty);
          final noShows = list.fold<int>(0, (n, c) => n + c.noShow);
          final blocked = list.where((c) => c.blocked).length;
          return ListView(
            padding: const EdgeInsets.all(AppSpacing.l),
            children: [
              Row(
                children: [
                  Expanded(child: _Stat(label: S.customersCount, value: '${list.length}')),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(child: _Stat(label: S.customersNoShowTotal, value: '$noShows', danger: noShows > 0)),
                  const SizedBox(width: AppSpacing.s),
                  Expanded(child: _Stat(label: S.customersBlockedCount, value: '$blocked')),
                ],
              ),
              const SizedBox(height: AppSpacing.l),
              for (final c in list) ...[
                _CustomerTile(venueId: venue.id, customer: c),
                const SizedBox(height: AppSpacing.s),
              ],
              const SizedBox(height: AppSpacing.s),
              Text(S.customersKvkkNote, style: Theme.of(context).textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.danger = false});

  final String label;
  final String value;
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
          Text(value, style: theme.textTheme.headlineSmall?.copyWith(color: danger ? t.danger : t.brand)),
          Text(label, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

String customerDisplayName(CustomerStat c) {
  final name = (c.fullName ?? '').trim();
  if (name.isNotEmpty) return name;
  return c.isApp ? S.customerHidden : formatPhoneDisplay(c.phone);
}

String customerCountsLabel(CustomerStat c) => [
      '${c.bookings} ${S.customerMatches}',
      '${c.completed} ${S.customerAttended}',
      '${c.noShow} ${S.customerNoShow}',
      if (c.cancelled > 0) '${c.cancelled} ${S.customerCancelledLabel}',
    ].join(' · ');

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.venueId, required this.customer});

  final String venueId;
  final CustomerStat customer;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final c = customer;
    return Material(
      color: t.card,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          useSafeArea: true,
          builder: (_) => _CustomerSheet(venueId: venueId, customer: c),
        ),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.m),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: c.blocked ? t.danger : t.border),
          ),
          child: Row(
            children: [
              Icon(c.isApp ? Icons.phone_iphone : Icons.call_outlined, color: t.textSecondary),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(customerDisplayName(c), style: theme.textTheme.titleSmall),
                    Text(customerCountsLabel(c), style: theme.textTheme.bodySmall),
                    if (c.blocked)
                      Text(S.customerBlockedBadge, style: theme.textTheme.labelSmall?.copyWith(color: t.danger)),
                  ],
                ),
              ),
              if (c.noShow > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: 2),
                  decoration: BoxDecoration(color: t.dangerSoft, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    '${c.noShow} ${S.customerNoShow}',
                    style: theme.textTheme.labelSmall?.copyWith(color: t.danger, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerSheet extends ConsumerStatefulWidget {
  const _CustomerSheet({required this.venueId, required this.customer});

  final String venueId;
  final CustomerStat customer;

  @override
  ConsumerState<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends ConsumerState<_CustomerSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _toggle() async {
    final c = widget.customer;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(ownerProActionsProvider)
          .setBlocked(venueId: widget.venueId, userId: c.userId!, blocked: !c.blocked);
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(c.blocked ? S.customerUnblockedDone : S.customerBlockedDone)));
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final t = context.tokens;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(customerDisplayName(c), style: theme.textTheme.headlineSmall),
          if ((c.phone ?? '').isNotEmpty) Text(formatPhoneDisplay(c.phone), style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.s),
          Text('${c.isApp ? S.customerApp : S.customerPhoneSource} · ${customerCountsLabel(c)}',
              style: theme.textTheme.bodySmall),
          if (c.lastStartsAt != null)
            Text('${S.customerLast} ${formatIstanbulDateTime(c.lastStartsAt!)}', style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.l),
          if (c.canBlock) ...[
            if (!c.blocked) Text(S.customerBlockConfirm, style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.s),
            c.blocked
                ? OutlinedButton(onPressed: _busy ? null : _toggle, child: const Text(S.customerUnblock))
                : FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: t.danger, foregroundColor: t.onDanger),
                    onPressed: _busy ? null : _toggle,
                    child: const Text(S.customerBlock),
                  ),
          ] else
            Text(S.customerPhoneOnlyHint, style: theme.textTheme.bodySmall),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.s),
            Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: t.danger)),
          ],
        ],
      ),
    );
  }
}
