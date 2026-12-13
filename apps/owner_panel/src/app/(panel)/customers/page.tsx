import { CustomerBlockControl } from '@/components/customer-block';
import { EmptyState } from '@/components/empty-state';
import { PageHeader } from '@/components/page-header';
import { ProGate } from '@/components/pro-gate';
import { first, getStaffContext, pickVenue, type SearchParams } from '@/lib/context';
import { toTurkishError } from '@/lib/errors';
import { loadPlan } from '@/lib/plan';
import { formatDateTime } from '@/lib/time';

export default async function CustomersPage({ searchParams }: { searchParams: SearchParams }) {
  const sp = await searchParams;
  const { supabase, venues } = await getStaffContext();
  const venue = pickVenue(venues, first(sp.venue));
  if (!venue) {
    return <EmptyState title="Henüz bir tesisin yok. Önce tesisini ekle." actionHref="/venues/new" actionLabel="Tesis ekle" />;
  }

  const plan = await loadPlan(supabase, venue.id);
  const header = <PageHeader title="Müşteriler" subtitle={`${venue.name} · Son 12 ay`} />;
  if (!plan.hasPro) {
    return (
      <>
        {header}
        <ProGate venueId={venue.id} feature="Müşteri listesi ve kara liste" />
      </>
    );
  }

  const { data, error } = await supabase.rpc('owner_customer_stats', { p_venue_id: venue.id });
  if (error) throw new Error(toTurkishError(error));
  const rows = data ?? [];
  const noShowTotal = rows.reduce((n, r) => n + r.no_show, 0);
  const blockedCount = rows.filter((r) => r.blocked).length;

  return (
    <>
      {header}
      <div className="mb-4 grid max-w-3xl gap-4 sm:grid-cols-3">
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Müşteri</p>
          <p className="text-2xl font-bold text-primary">{rows.length}</p>
        </div>
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Gelmeyen maç</p>
          <p className="text-2xl font-bold text-danger">{noShowTotal}</p>
        </div>
        <div className="panel-card p-4">
          <p className="text-xs uppercase text-textSecondary">Kara listede</p>
          <p className="text-2xl font-bold text-primary">{blockedCount}</p>
        </div>
      </div>

      {rows.length === 0 ? (
        <EmptyState title="Son 12 ayda müşteri kaydı yok. Telefon rezervasyonlarını da sisteme girdikçe liste dolar." />
      ) : (
        <div className="overflow-x-auto rounded-2xl border border-border bg-card">
          <table className="w-full text-left text-sm">
            <thead className="border-b border-border bg-surface text-xs uppercase text-textSecondary">
              <tr>
                <th scope="col" className="px-4 py-3">Müşteri</th>
                <th scope="col" className="px-4 py-3">Kaynak</th>
                <th scope="col" className="px-4 py-3">Maç</th>
                <th scope="col" className="px-4 py-3">Geldi</th>
                <th scope="col" className="px-4 py-3">Gelmedi</th>
                <th scope="col" className="px-4 py-3">İptal</th>
                <th scope="col" className="px-4 py-3">Son maç</th>
                <th scope="col" className="px-4 py-3">Kara liste</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((r) => (
                <tr key={r.customer_key} className="border-b border-border last:border-0 align-top">
                  <td className="px-4 py-3">
                    <div className="font-medium">{r.full_name || (r.is_app ? 'Uygulama müşterisi' : '—')}</div>
                    {r.phone ? <div className="text-xs text-textSecondary">{r.phone}</div> : null}
                    {r.blocked ? <span className="badge mt-1 bg-danger text-white">Kara listede</span> : null}
                  </td>
                  <td className="px-4 py-3">{r.is_app ? 'Uygulama' : 'Telefon'}</td>
                  <td className="px-4 py-3">{r.bookings}</td>
                  <td className="px-4 py-3">{r.completed}</td>
                  <td className="px-4 py-3">
                    {r.no_show > 0 ? <span className="font-bold text-danger">{r.no_show}</span> : 0}
                  </td>
                  <td className="px-4 py-3">{r.cancelled}</td>
                  <td className="px-4 py-3 whitespace-nowrap">{r.last_starts_at ? formatDateTime(r.last_starts_at) : '—'}</td>
                  <td className="px-4 py-3 min-w-[12rem]">
                    {r.is_app && r.user_id ? (
                      <CustomerBlockControl venueId={venue.id} userId={r.user_id} blocked={r.blocked} />
                    ) : (
                      <span className="text-xs text-textSecondary">Telefon müşterisini sen kaydediyorsun</span>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <p className="mt-3 max-w-3xl text-xs text-textSecondary">
        Gelmeyen maçlar, Rezervasyonlar ekranında maçtan sonra &quot;Gelmedi&quot; işaretlediklerindir. Uygulama
        müşterisinin adı ve telefonu yalnızca son 180 günde sahanda gerçek bir rezervasyonu varsa görünür (KVKK).
      </p>
    </>
  );
}
