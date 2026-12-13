import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_widget.dart';
import '../domain/owner_models.dart';
import '../domain/owner_pro_models.dart';
import 'owner_account_button.dart';
import 'owner_common.dart';
import 'owner_customers_screen.dart';
import 'owner_pro_providers.dart';
import 'owner_report_screen.dart';
import 'owner_series_screen.dart';

/// "İşletme" tab: the venue's package and the Pro tools (ADR-13). The same screens exist in the web
/// panel (Paketim, Sabit Rezervasyonlar, Müşteriler, Raporlar).
class OwnerProScreen extends ConsumerWidget {
  const OwnerProScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(S.proTitle), actions: const [OwnerAccountButton()]),
      body: OwnerVenueScope(
        builder: (context, venue, switcher) {
          final plan = ref.watch(ownerPlanProvider(venue.id));
          return AsyncValueWidget<OwnerPlan>(
            value: plan,
            onRetry: () => ref.invalidate(ownerPlanProvider(venue.id)),
            data: (p) => ListView(
              padding: const EdgeInsets.only(bottom: AppSpacing.xl),
              children: [
                switcher,
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.l),
                  child: _PlanCard(plan: p),
                ),
                _ToolTile(
                  icon: Icons.event_repeat,
                  title: S.proSeriesTitle,
                  body: S.proSeriesBody,
                  locked: !p.hasPro,
                  trailing: p.hasPro ? _SeriesCount(venueId: venue.id) : null,
                  onTap: () => _open(context, ref, p, venue, (v) => OwnerSeriesScreen(venue: v)),
                ),
                _ToolTile(
                  icon: Icons.groups_outlined,
                  title: S.proCustomersTitle,
                  body: S.proCustomersBody,
                  locked: !p.hasPro,
                  onTap: () => _open(context, ref, p, venue, (v) => OwnerCustomersScreen(venue: v)),
                ),
                _ToolTile(
                  icon: Icons.insights_outlined,
                  title: S.proReportTitle,
                  body: S.proReportBody,
                  locked: !p.hasPro,
                  onTap: () => _open(context, ref, p, venue, (v) => OwnerReportScreen(venue: v)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Opens a Pro page, or explains the package when the venue has no active Pro.
  /// Series stay listable after Pro ends (they can still be stopped), so that page always opens.
  void _open(
    BuildContext context,
    WidgetRef ref,
    OwnerPlan plan,
    OwnerVenue venue,
    Widget Function(OwnerVenue venue) page,
  ) {
    final built = page(venue);
    if (!plan.hasPro && built is! OwnerSeriesScreen) {
      showProUpsell(context);
      return;
    }
    final theme = Theme.of(context);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Theme(data: theme, child: built)));
  }
}

/// Bottom sheet describing the Pro package (shown when a locked tool is tapped).
Future<void> showProUpsell(BuildContext context) {
  final theme = Theme.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(S.proUpsellTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.m),
          for (final (title, body) in const [
            (S.proSeriesTitle, S.proSeriesBody),
            (S.proCustomersTitle, S.proCustomersBody),
            (S.proReportTitle, S.proReportBody),
          ]) ...[
            Text(title, style: theme.textTheme.titleMedium),
            Text(body, style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.m),
          ],
          Text(S.proFreeTitle, style: theme.textTheme.titleMedium),
          Text(S.proFreeList, style: theme.textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.l),
          const _OfferBox(text: S.proPilotOffer),
        ],
      ),
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});

  final OwnerPlan plan;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    final String text;
    if (plan.hasPro) {
      text = plan.expiresAt == null ? S.proActiveForever : '${S.proActiveUntil} ${formatIstanbulDate(plan.expiresAt!)}';
    } else {
      text = plan.expired ? S.proExpired : S.proFreeIntro;
    }
    return Container(
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: plan.hasPro ? t.brand : t.border, width: plan.hasPro ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PlanBadge(pro: plan.hasPro),
          const SizedBox(height: AppSpacing.s),
          Text(text, style: theme.textTheme.bodyMedium),
          if (!plan.hasPro) ...[
            const SizedBox(height: AppSpacing.m),
            const _OfferBox(text: S.proPilotOffer),
          ],
        ],
      ),
    );
  }
}

/// "PRO" on volt, or "ÜCRETSİZ" on grey.
class PlanBadge extends StatelessWidget {
  const PlanBadge({super.key, required this.pro});

  final bool pro;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s, vertical: 2),
      decoration: BoxDecoration(
        color: pro ? t.highlight : t.disabledSlot,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        pro ? S.proBadge : S.freeBadge,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: pro ? t.onHighlight : t.onDisabledSlot,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _OfferBox extends StatelessWidget {
  const _OfferBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.m),
      decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(AppRadius.card)),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: t.textPrimary)),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.body,
    required this.locked,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool locked;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.m),
      child: Material(
        color: t.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.l),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: t.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: t.brand),
                const SizedBox(width: AppSpacing.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(child: Text(title, style: theme.textTheme.titleMedium)),
                          if (locked) ...[
                            const SizedBox(width: AppSpacing.s),
                            const PlanBadge(pro: true),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(body, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.s),
                trailing ?? Icon(locked ? Icons.lock_outline : Icons.chevron_right, color: t.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SeriesCount extends ConsumerWidget {
  const _SeriesCount({required this.venueId});

  final String venueId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(ownerSeriesProvider(venueId)).valueOrNull?.where((s) => !s.stopped).length;
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(count?.toString() ?? '–', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: t.brand)),
        Text(S.proActiveSeries, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
