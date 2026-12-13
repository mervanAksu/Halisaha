import { EmptyState } from '@/components/empty-state';
import { PageHeader } from '@/components/page-header';
import { ProGate } from '@/components/pro-gate';
import { SeriesCancelButton, SeriesCreateForm, type SeriesPitch } from '@/components/series-forms';
import { WEEKDAYS } from '@/lib/constants';
import { first, getStaffContext, pickVenue, type SearchParams } from '@/lib/context';
import { toTurkishError } from '@/lib/errors';
import { loadPlan } from '@/lib/plan';
import { addDays, formatDateTime, shortTime, todayIstanbul } from '@/lib/time';

export default async function RecurringPage({ searchParams }: { searchParams: SearchParams }) {
  const sp = await searchParams;
  const { supabase, venues } = await getStaffContext();
  const venue = pickVenue(venues, first(sp.venue));
  if (!venue) {
    return <EmptyState title="Henüz bir tesisin yok. Önce tesisini ekle." actionHref="/venues/new" actionLabel="Tesis ekle" />;
  }

  const [plan, seriesRes, pitchesRes] = await Promise.all([
    loadPlan(supabase, venue.id),
    supabase.rpc('owner_list_booking_series', { p_venue_id: venue.id }),
    supabase.from('pitches').select('id, name, slot_minutes').eq('venue_id', venue.id).eq('is_active', true).order('sort_order').order('name'),
  ]);
  if (seriesRes.error) throw new Error(toTurkishError(seriesRes.error));
  if (pitchesRes.error) throw new Error(toTurkishError(pitchesRes.error));

  const series = seriesRes.data ?? [];
  const pitches: SeriesPitch[] = (pitchesRes.data ?? []).map((p) => ({ id: p.id, name: p.name, slotMinutes: p.slot_minutes }));
  const dayName = (iso: number) => WEEKDAYS.find((d) => d.iso === iso)?.label ?? '';

  return (
    <>
      <PageHeader
        title="Sabit Rezervasyonlar"
        subtitle={`${venue.name} · Her hafta aynı saatte oynayan takımlar`}
      />
      <div className="max-w-5xl space-y-6">
        {!plan.hasPro ? (
          <ProGate venueId={venue.id} feature="Sabit rezervasyon" />
        ) : pitches.length === 0 ? (
          <EmptyState title="Önce bir saha ekle." actionHref={`/venues/${venue.id}`} actionLabel="Sahaları düzenle" />
        ) : (
          <SeriesCreateForm pitches={pitches} defaultDate={addDays(todayIstanbul(), 1)} />
        )}

        {series.length === 0 ? (
          plan.hasPro ? <EmptyState title="Henüz sabit rezervasyon yok." /> : null
        ) : (
          <div className="overflow-x-auto rounded-2xl border border-border bg-card">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-border bg-surface text-xs uppercase text-textSecondary">
                <tr>
                  <th scope="col" className="px-4 py-3">Takım</th>
                  <th scope="col" className="px-4 py-3">Gün / saat</th>
                  <th scope="col" className="px-4 py-3">Saha</th>
                  <th scope="col" className="px-4 py-3">Kalan</th>
                  <th scope="col" className="px-4 py-3">Sıradaki maç</th>
                  <th scope="col" className="px-4 py-3">İşlem</th>
                </tr>
              </thead>
              <tbody>
                {series.map((s) => (
                  <tr key={s.id} className="border-b border-border last:border-0 align-top">
                    <td className="px-4 py-3">
                      <div className="font-medium">{s.customer_name}</div>
                      {s.customer_phone ? <div className="text-xs text-textSecondary">{s.customer_phone}</div> : null}
                      {s.note ? <div className="text-xs text-textSecondary">{s.note}</div> : null}
                    </td>
                    <td className="px-4 py-3 whitespace-nowrap">
                      {dayName(s.iso_weekday)} {shortTime(s.local_start)} · {s.duration_minutes} dk
                    </td>
                    <td className="px-4 py-3">{s.pitch_name}</td>
                    <td className="px-4 py-3">
                      {s.cancelled_at ? <span className="badge bg-gray-200 text-textSecondary">Durduruldu</span> : `${s.upcoming} maç`}
                    </td>
                    <td className="px-4 py-3 whitespace-nowrap">{s.next_starts_at ? formatDateTime(s.next_starts_at) : '—'}</td>
                    <td className="px-4 py-3 min-w-[12rem]">
                      {s.cancelled_at ? null : <SeriesCancelButton seriesId={s.id} upcoming={s.upcoming} />}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {plan.hasPro ? (
          <p className="text-xs text-textSecondary">
            Tek bir haftayı iptal etmek için Rezervasyonlar ya da Takvim ekranından o maçı iptal et; seri devam eder.
          </p>
        ) : null}
      </div>
    </>
  );
}
