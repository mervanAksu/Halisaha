import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/l10n/strings.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/app_input.dart';
import '../../../core/widgets/async_value_widget.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/primary_button.dart';
import '../../venues/domain/pitch.dart';
import '../domain/owner_models.dart';
import '../domain/owner_pro_models.dart';
import 'owner_pro_providers.dart';
import 'owner_providers.dart';

/// "Sabit rezervasyonlar": weekly fixed teams (Pro). Listing and stopping work after Pro ends.
class OwnerSeriesScreen extends ConsumerWidget {
  const OwnerSeriesScreen({super.key, required this.venue});

  final OwnerVenue venue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final series = ref.watch(ownerSeriesProvider(venue.id));
    final hasPro = ref.watch(ownerPlanProvider(venue.id)).valueOrNull?.hasPro ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text(S.proSeriesTitle)),
      floatingActionButton: hasPro
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(context),
              icon: const Icon(Icons.add),
              label: const Text(S.seriesAdd),
            )
          : null,
      body: AsyncValueWidget<List<BookingSeries>>(
        value: series,
        onRetry: () => ref.invalidate(ownerSeriesProvider(venue.id)),
        data: (list) => list.isEmpty
            ? const EmptyState(icon: Icons.event_repeat, message: S.seriesEmpty)
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(AppSpacing.l, AppSpacing.l, AppSpacing.l, 96),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.s),
                itemBuilder: (context, i) => _SeriesCard(series: list[i]),
              ),
      ),
    );
  }

  void _openForm(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SeriesForm(venue: venue),
    );
  }
}

String seriesWhenLabel(BookingSeries s) =>
    '${S.weekdayNames[s.isoWeekday - 1]} ${DayHours.hhmm(s.localStartMinutes)} · ${s.durationMinutes} ${S.minutesShort}';

class _SeriesCard extends ConsumerStatefulWidget {
  const _SeriesCard({required this.series});

  final BookingSeries series;

  @override
  ConsumerState<_SeriesCard> createState() => _SeriesCardState();
}

class _SeriesCardState extends ConsumerState<_SeriesCard> {
  bool _busy = false;

  Future<void> _stop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(S.seriesStop),
        content: const Text(S.seriesStopConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text(S.cancelDismiss)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(S.seriesStop)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref.read(ownerProActionsProvider).cancelSeries(widget.series.id);
      messenger.showSnackBar(const SnackBar(content: Text(S.seriesStoppedDone)));
    } on AppException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.series;
    final t = context.tokens;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.l),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(s.customerName, style: theme.textTheme.titleMedium)),
              if (s.stopped)
                Text(S.seriesStopped, style: theme.textTheme.labelMedium?.copyWith(color: t.textSecondary))
              else
                Text('${s.upcoming} ${S.seriesLeft}', style: theme.textTheme.labelMedium?.copyWith(color: t.brand)),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(seriesWhenLabel(s), style: numericStyle(context, size: 20, weight: FontWeight.w700, color: t.brand)),
          Text(
            [s.pitchName, if ((s.customerPhone ?? '').isNotEmpty) formatPhoneDisplay(s.customerPhone)].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          if ((s.note ?? '').isNotEmpty) Text(s.note!, style: theme.textTheme.bodySmall),
          if (!s.stopped && s.nextStartsAt != null)
            Text('${S.seriesNext} ${formatIstanbulDateWithWeekday(s.nextStartsAt!)}', style: theme.textTheme.bodySmall),
          if (!s.stopped && s.upcoming > 0) ...[
            const SizedBox(height: AppSpacing.s),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _stop,
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text(S.seriesStop),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SeriesForm extends ConsumerStatefulWidget {
  const _SeriesForm({required this.venue});

  final OwnerVenue venue;

  @override
  ConsumerState<_SeriesForm> createState() => _SeriesFormState();
}

class _SeriesFormState extends ConsumerState<_SeriesForm> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _note = TextEditingController();
  String? _pitchId;
  late DateTime _date = istanbulToday().add(const Duration(days: 1));
  TimeOfDay _time = const TimeOfDay(hour: 21, minute: 0);
  int? _duration;
  int _weeks = 12;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = istanbulToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _date = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save(List<Pitch> pitches) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final pitch = pitches.firstWhere((p) => p.id == _pitchId, orElse: () => pitches.first);
    final national = normalizeTrPhoneInput(_phone.text);
    final firstStartsAt =
        DateTime.utc(_date.year, _date.month, _date.day, _time.hour, _time.minute).subtract(istanbulOffset);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(ownerProActionsProvider).createSeries(
            pitchId: pitch.id,
            firstStartsAt: firstStartsAt,
            durationMinutes: _duration ?? pitch.slotMinutes,
            weeks: _weeks,
            customerName: _name.text.trim(),
            customerPhone: national == null ? null : toE164Tr(national),
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      navigator.pop();
      messenger.showSnackBar(SnackBar(
        content: Text(result.skipped == 0
            ? '${result.created} haftalık sabit rezervasyon takvime işlendi.'
            : '${result.created} hafta takvime işlendi. ${result.skipped} hafta o saat dolu olduğu için atlandı.'),
      ));
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = context.tokens;
    final pitchesAsync = ref.watch(ownerPitchesProvider(widget.venue.id));
    return Padding(
      padding: EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.l + MediaQuery.viewInsetsOf(context).bottom),
      child: AsyncValueWidget<List<Pitch>>(
        value: pitchesAsync,
        onRetry: () => ref.invalidate(ownerPitchesProvider(widget.venue.id)),
        data: (all) {
          final pitches = all.where((p) => p.isActive).toList();
          if (pitches.isEmpty) return const EmptyState(icon: Icons.sports_soccer_outlined, message: S.ownerNoPitches);
          final pitch = pitches.firstWhere((p) => p.id == _pitchId, orElse: () => pitches.first);
          final duration = _duration ?? pitch.slotMinutes;
          return SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(S.seriesFormTitle, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: AppSpacing.xs),
                  Text(S.seriesFormHint, style: theme.textTheme.bodySmall),
                  const SizedBox(height: AppSpacing.l),
                  DropdownButtonFormField<String>(
                    value: pitch.id,
                    decoration: appInputDecoration(context, label: S.pitch),
                    items: [for (final p in pitches) DropdownMenuItem(value: p.id, child: Text(p.name))],
                    onChanged: (v) => setState(() {
                      _pitchId = v;
                      _duration = null;
                    }),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text('${S.weekdayNames[_date.weekday - 1]}, ${_date.day}.${_date.month}'),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickTime,
                          icon: const Icon(Icons.schedule),
                          label: Text(DayHours.hhmm(_time.hour * 60 + _time.minute)),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text('${S.seriesFirstDay} · ${S.seriesStartTime}', style: theme.textTheme.bodySmall),
                  ),
                  const SizedBox(height: AppSpacing.m),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: duration,
                          decoration: appInputDecoration(context, label: S.seriesDuration),
                          items: [
                            for (final m in const [60, 90, 120])
                              DropdownMenuItem(value: m, child: Text('$m ${S.minutesShort}')),
                          ],
                          onChanged: (v) => setState(() => _duration = v),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: _weeks,
                          decoration: appInputDecoration(context, label: S.seriesWeeks),
                          items: [for (var w = 1; w <= 26; w++) DropdownMenuItem(value: w, child: Text('$w'))],
                          onChanged: (v) => setState(() => _weeks = v ?? _weeks),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.m),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    maxLength: 80,
                    decoration: appInputDecoration(context, label: S.seriesTeam, hint: S.seriesTeamHint, counterText: ''),
                    validator: (v) => (v ?? '').trim().isEmpty ? S.errCustomerNameRequired : null,
                  ),
                  const SizedBox(height: AppSpacing.m),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: appInputDecoration(
                      context,
                      label: S.seriesPhone,
                      hint: S.phoneHint,
                      prefixText: '${S.phonePrefix} ',
                    ),
                    validator: (v) {
                      final text = (v ?? '').trim();
                      if (text.isEmpty) return null;
                      return normalizeTrPhoneInput(text) == null ? S.phoneInvalid : null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.m),
                  TextFormField(
                    controller: _note,
                    maxLength: 500,
                    decoration: appInputDecoration(context, label: S.seriesNote, counterText: ''),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.s),
                    Text(_error!, style: theme.textTheme.bodySmall?.copyWith(color: t.danger)),
                  ],
                  const SizedBox(height: AppSpacing.l),
                  PrimaryButton(label: S.seriesSave, loading: _busy, onPressed: _busy ? null : () => _save(pitches)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
