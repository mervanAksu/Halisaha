import Link from 'next/link';
import { PRO_FEATURES } from '@/lib/plan';

/** Shown instead of a Pro page when the venue has no active Pro package. */
export function ProGate({ venueId, feature }: { venueId: string; feature: string }) {
  return (
    <div className="panel-card max-w-2xl space-y-4">
      <div className="flex items-center gap-2">
        <span className="badge bg-volt text-primary">PRO</span>
        <h2 className="text-[17px] font-semibold text-primary">{feature} Pro pakette</h2>
      </div>
      <p className="text-sm text-textSecondary">
        Pro paket sahanı yönetmeyi kolaylaştıran ek araçlar içerir. Temel özellikler (takvim, telefon rezervasyonu,
        online rezervasyon) ücretsiz kalmaya devam eder.
      </p>
      <ul className="space-y-2 text-sm">
        {PRO_FEATURES.map((f) => (
          <li key={f.title}>
            <span className="font-semibold">{f.title}:</span> {f.detail}
          </li>
        ))}
      </ul>
      <Link href={`/plan?venue=${encodeURIComponent(venueId)}`} className="btn-primary">
        Paketleri karşılaştır
      </Link>
    </div>
  );
}
