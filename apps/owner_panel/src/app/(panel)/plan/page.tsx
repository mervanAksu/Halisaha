import Link from 'next/link';
import { EmptyState } from '@/components/empty-state';
import { PageHeader } from '@/components/page-header';
import { first, getStaffContext, pickVenue, type SearchParams } from '@/lib/context';
import { FREE_FEATURES, PRO_FEATURES, loadPlan } from '@/lib/plan';
import { formatDateTime } from '@/lib/time';

export default async function PlanPage({ searchParams }: { searchParams: SearchParams }) {
  const sp = await searchParams;
  const { supabase, venues } = await getStaffContext();
  const venue = pickVenue(venues, first(sp.venue));
  if (!venue) {
    return <EmptyState title="Henüz bir tesisin yok. Önce tesisini ekle." actionHref="/venues/new" actionLabel="Tesis ekle" />;
  }
  const plan = await loadPlan(supabase, venue.id);
  const q = `?venue=${encodeURIComponent(venue.id)}`;
  const expired = plan.plan === 'pro' && !plan.hasPro;

  return (
    <>
      <PageHeader title="Paketim" subtitle={venue.name} />

      <section className="panel-card mb-6 max-w-4xl" aria-labelledby="current-plan">
        <h2 id="current-plan" className="text-[17px] font-semibold text-primary">Şu anki paket</h2>
        <div className="mt-3 flex flex-wrap items-center gap-3">
          {plan.hasPro ? (
            <span className="badge bg-volt text-primary">PRO</span>
          ) : (
            <span className="badge bg-gray-200 text-textPrimary">ÜCRETSİZ</span>
          )}
          <span className="text-sm text-textSecondary">
            {plan.hasPro
              ? plan.expiresAt
                ? `Pro paket ${formatDateTime(plan.expiresAt)} tarihine kadar açık.`
                : 'Pro paket süresiz açık.'
              : expired
                ? 'Pro paketinin süresi doldu. Sabit rezervasyonların takvimde kalır; yeni seri açmak, müşteri listesi ve raporlar için paketi yenile.'
                : 'Temel özellikleri ücretsiz kullanıyorsun.'}
          </span>
        </div>
        {plan.hasPro ? (
          <div className="mt-4 flex flex-wrap gap-2">
            <Link href={`/recurring${q}`} className="btn-secondary btn-sm">Sabit rezervasyonlar</Link>
            <Link href={`/customers${q}`} className="btn-secondary btn-sm">Müşteriler</Link>
            <Link href={`/reports${q}`} className="btn-secondary btn-sm">Raporlar</Link>
          </div>
        ) : null}
      </section>

      <div className="grid max-w-4xl gap-4 md:grid-cols-2">
        <section className="panel-card" aria-labelledby="free-plan">
          <h2 id="free-plan" className="text-[17px] font-semibold text-primary">Ücretsiz</h2>
          <p className="mt-1 text-sm text-textSecondary">Her saha için, süresiz.</p>
          <ul className="mt-4 space-y-3 text-sm">
            {FREE_FEATURES.map((f) => (
              <li key={f.title}>
                <span aria-hidden="true">✓ </span>
                <span className="font-semibold">{f.title}</span>
                <div className="text-textSecondary">{f.detail}</div>
              </li>
            ))}
          </ul>
        </section>
        <section className="panel-card border-2 border-primary" aria-labelledby="pro-plan">
          <div className="flex items-center gap-2">
            <h2 id="pro-plan" className="text-[17px] font-semibold text-primary">Pro</h2>
            <span className="badge bg-volt text-primary">AYLIK</span>
          </div>
          <p className="mt-1 text-sm text-textSecondary">Ücretsiz paketteki her şey, artı:</p>
          <ul className="mt-4 space-y-3 text-sm">
            {PRO_FEATURES.map((f) => (
              <li key={f.title}>
                <span aria-hidden="true">★ </span>
                <span className="font-semibold">{f.title}</span>
                <div className="text-textSecondary">{f.detail}</div>
              </li>
            ))}
          </ul>
          <p className="mt-4 rounded-xl bg-accentSoft p-3 text-sm">
            Pilot döneminde Pro paket ücretsiz açılır. Açtırmak veya fiyat bilgisi almak için saha temsilcinle görüş.
          </p>
        </section>
      </div>
    </>
  );
}
