import Link from 'next/link';
import { EmptyState } from '@/components/empty-state';
import { PageHeader } from '@/components/page-header';
import { ProGate } from '@/components/pro-gate';
import { WEEKDAYS } from '@/lib/constants';
import { first, getStaffContext, pickVenue, type SearchParams } from '@/lib/context';
import { toTurkishError } from '@/lib/errors';
import { formatTry } from '@/lib/money';
import { loadPlan } from '@/lib/plan';
import { addDays, isDateString, todayIstanbul } from '@/lib/time';

type Report = {
  capacity_minutes: number;
  booked_minutes: number;
  blocked_minutes: number;
  revenue_kurus: number;
  deposit_kurus: number;
  app_bookings: number;
  manual_bookings: number;
  series_bookings: number;
  no_show: number;
  cancelled: number;
  by_weekday: { iso_weekday: number; capacity_minutes: number; booked_minutes: number }[];
};

function pct(part: number, whole: number): number {
  return whole > 0 ? Math.round((part / whole) * 100) : 0;
}

export default async function ReportsPage({ searchParams }: { searchParams: SearchParams }) {
  const sp = await searchParams;
  const { supabase, venues } = await getStaffContext();
  const venue = pickVenue(venues, first(sp.venue));
  if (!venue) {
    return <EmptyState title="Henüz bir tesisin yok. Önce tesisini ekle." actionHref="/venues/new" actionLabel="Tesis ekle" />;
  }

  const plan = await loadPlan(supabase, venue.id);
  const header = <PageHeader title="Raporlar" subtitle={venue.name} />;
  if (!plan.hasPro) {
    return (
      <>
        {header}
        <ProGate venueId={venue.id} feature="Doluluk ve ciro raporu" />
      </>
    );
  }

  const today = todayIstanbul();
  const fromP = first(sp.from);
  const toP = first(sp.to);
  let from = isDateString(fromP) ? fromP : addDays(today, -29);
  let to = isDateString(toP) ? toP : today;
  if (to < from) [from, to] = [to, from];
  if (Date.parse(to) - Date.parse(from) > 92 * 86_400_000) from = addDays(to, -92);

  const { data, error } = await supabase.rpc('owner_venue_report', { p_venue_id: venue.id, p_from: from, p_to: to });
  if (error) throw new Error(toTurkishError(error));
  const r = data as unknown as Report;
  const occupancy = pct(r.booked_minutes, r.capacity_minutes);
  const q = (f: string, t: string) => `/reports?venue=${encodeURIComponent(venue.id)}&from=${f}&to=${t}`;
  const maxCap = Math.max(1, ...r.by_weekday.map((d) => d.capacity_minutes));

  return (
    <>
      {header}
      <form method="get" action="/reports" className="panel-card mb-4 flex max-w-4xl flex-wrap items-end gap-4">
        <input type="hidden" name="venue" value={venue.id} />
        <div>
          <label htmlFor="from" className="label">Başlangıç</label>
          <input id="from" name="from" type="date" defaultValue={from} className="input" />
        </div>
        <div>
          <label htmlFor="to" className="label">Bitiş</label>
          <input id="to" name="to" type="date" defaultValue={to} className="input" />
        </div>
        <button type="submit" className="btn-primary">Göster</button>
        <div className="flex flex-wrap gap-2 text-sm">
          <Link className="btn-secondary btn-sm" href={q(addDays(today, -6), today)}>Son 7 gün</Link>
          <Link className="btn-secondary btn-sm" href={q(addDays(today, -29), today)}>Son 30 gün</Link>
          <Link className="btn-secondary btn-sm" href={q(today, addDays(today, 13))}>Önümüzdeki 2 hafta</Link>
        </div>
      </form>
      <p className="mb-4 max-w-4xl text-xs text-textSecondary">En fazla 93 günlük aralık gösterilir.</p>

      <div className="mb-6 grid max-w-4xl gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Doluluk</p>
          <p className="text-2xl font-bold text-primary">%{occupancy}</p>
          <p className="hint">{Math.round(r.booked_minutes / 60)} / {Math.round(r.capacity_minutes / 60)} saat</p>
        </div>
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Tahmini ciro</p>
          <p className="text-2xl font-bold text-primary">{formatTry(r.revenue_kurus)}</p>
          <p className="hint">Onaylı ve oynanmış maçların saha ücreti</p>
        </div>
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Maç</p>
          <p className="text-2xl font-bold text-primary">{r.app_bookings + r.manual_bookings}</p>
          <p className="hint">Uygulama {r.app_bookings} · Telefon {r.manual_bookings} · Sabit {r.series_bookings}</p>
        </div>
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Gelmedi / iptal</p>
          <p className="text-2xl font-bold text-danger">{r.no_show} / {r.cancelled}</p>
          <p className="hint">Gelmeyen maç = boş kalan saha</p>
        </div>
      </div>

      <section className="panel-card max-w-4xl" aria-labelledby="by-weekday">
        <h2 id="by-weekday" className="text-[17px] font-semibold text-primary">Günlere göre doluluk</h2>
        <p className="hint">Boş kalan günler kampanya veya indirim için fırsattır.</p>
        <ul className="mt-4 space-y-3">
          {r.by_weekday.map((d) => {
            const p = pct(d.booked_minutes, d.capacity_minutes);
            return (
              <li key={d.iso_weekday} className="grid grid-cols-[6.5rem_1fr_3.5rem] items-center gap-3 text-sm">
                <span>{WEEKDAYS.find((w) => w.iso === d.iso_weekday)?.label}</span>
                <span className="h-4 rounded-full bg-surface" style={{ width: `${Math.max(4, (d.capacity_minutes / maxCap) * 100)}%` }}>
                  <span className="block h-4 rounded-full bg-accent" style={{ width: `${p}%` }} />
                </span>
                <span className="text-right font-semibold">%{p}</span>
              </li>
            );
          })}
        </ul>
        {r.blocked_minutes > 0 ? (
          <p className="hint mt-4">Ayrıca {Math.round(r.blocked_minutes / 60)} saat kapatılmış (dolu sayılmaz).</p>
        ) : null}
      </section>
      <p className="mt-3 max-w-4xl text-xs text-textSecondary">
        Ciro tahminidir: sahada ödenen kısım sistemde tutulmaz, saha ücreti üzerinden hesaplanır. Telefon rezervasyonlarını
        sisteme girdikçe rapor gerçeğe yaklaşır.
      </p>
    </>
  );
}
