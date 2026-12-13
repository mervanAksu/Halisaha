'use client';

import Link from 'next/link';
import { usePathname, useSearchParams } from 'next/navigation';

const LINKS = [
  { href: '/calendar', label: 'Takvim' },
  { href: '/bookings', label: 'Rezervasyonlar' },
  { href: '/recurring', label: 'Sabit Rezervasyonlar', pro: true },
  { href: '/customers', label: 'Müşteriler', pro: true },
  { href: '/reports', label: 'Raporlar', pro: true },
  { href: '/venues', label: 'Tesislerim' },
  { href: '/payout', label: 'Ödeme Bilgileri' },
  { href: '/security', label: 'Güvenlik' },
  { href: '/plan', label: 'Paketim' },
];

const ADMIN_LINKS = [
  { href: '/admin/venues', label: 'Saha Onayları' },
  { href: '/admin/owners', label: 'İşletmeci Ekle' },
  { href: '/admin/refunds', label: 'İadeler' },
  { href: '/admin/payouts', label: 'IBAN Doğrulama' },
  { href: '/admin/audit', label: 'Denetim Kaydı' },
];

export function Sidebar({ isAdmin }: { isAdmin: boolean }) {
  const pathname = usePathname();
  const venue = useSearchParams().get('venue');

  const render = (items: { href: string; label: string; pro?: boolean }[]) =>
    items.map((l) => {
      const active = pathname === l.href || pathname.startsWith(`${l.href}/`);
      const href = venue ? `${l.href}?venue=${encodeURIComponent(venue)}` : l.href;
      return (
        <li key={l.href}>
          <Link
            href={href}
            aria-current={active ? 'page' : undefined}
            className={`block rounded-xl px-3 py-2 text-sm font-medium ${
              active ? 'bg-white/15 text-white' : 'text-white/75 hover:bg-white/10 hover:text-white'
            }`}
          >
            {l.label}
            {l.pro ? (
              <span className="ml-2 rounded-full bg-volt px-1.5 py-px text-[10px] font-bold text-primary">PRO</span>
            ) : null}
          </Link>
        </li>
      );
    });

  return (
    <nav aria-label="Ana menü" className="flex w-56 shrink-0 flex-col gap-6 bg-primary p-4 text-white">
      <div className="flex items-center gap-1 px-3 py-2 text-xl font-extrabold italic tracking-wide">
        RÖVANŞ<span aria-hidden="true" className="inline-block h-2 w-2 rounded-full bg-volt ring-2 ring-primary" />
      </div>
      <ul className="space-y-1">{render(LINKS)}</ul>
      {isAdmin ? (
        <div>
          <p className="mb-2 px-3 text-xs font-semibold uppercase tracking-wide text-white/50">Yönetici</p>
          <ul className="space-y-1">{render(ADMIN_LINKS)}</ul>
        </div>
      ) : null}
    </nav>
  );
}
