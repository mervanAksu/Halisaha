'use client';

import { useActionState } from 'react';
import { adminSetPlan, adminUpdateVenue } from '@/actions/admin';
import { FormMessage } from '@/components/form-message';
import { SubmitButton } from '@/components/submit-button';
import { VenueStatusBadge } from '@/components/status-badge';
import type { ActionState } from '@/lib/action-state';
import type { VenuePlan, VenueStatus } from '@/lib/database.types';
import { formatDateTime } from '@/lib/time';

export type AdminVenue = {
  id: string;
  name: string;
  city: string;
  district: string;
  ownerName: string;
  status: VenueStatus;
  commissionBps: number;
  paytrKey: string | null;
  plan: VenuePlan;
  planExpiresAt: string | null;
};

export function AdminVenueCard({ venue }: { venue: AdminVenue }) {
  const [state, action] = useActionState<ActionState, FormData>(adminUpdateVenue, null);
  return (
    <div className="panel-card space-y-4">
    <form action={action} className="space-y-4">
      <input type="hidden" name="venueId" value={venue.id} />
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <h2 className="text-[17px] font-semibold text-primary">{venue.name}</h2>
          <p className="text-sm text-textSecondary">{venue.district}, {venue.city} · {venue.ownerName || 'Sahip bilgisi yok'}</p>
        </div>
        <VenueStatusBadge status={venue.status} />
      </div>
      <div className="grid gap-4 md:grid-cols-3">
        <div>
          <label htmlFor={`status-${venue.id}`} className="label">Durum</label>
          <select id={`status-${venue.id}`} name="status" defaultValue={venue.status} className="input">
            <option value="pending">Onay bekliyor</option>
            <option value="active">Yayında</option>
            <option value="suspended">Askıya alındı</option>
          </select>
          {!venue.paytrKey ? (
            <p className="hint">Anahtar yok: yalnızca kaporası 0 olan sahalarla yayına alınabilir (kaporasız pilot).</p>
          ) : null}
        </div>
        <div>
          <label htmlFor={`pct-${venue.id}`} className="label">Komisyon (% kaporadan)</label>
          <input id={`pct-${venue.id}`} name="commission_pct" inputMode="decimal" defaultValue={String(venue.commissionBps / 100).replace('.', ',')} className="input" />
          <p className="hint">0–50 arası. Veritabanında baz puan olarak saklanır.</p>
        </div>
        <div>
          <label htmlFor={`key-${venue.id}`} className="label">PayTR alt üye işyeri anahtarı</label>
          <input id={`key-${venue.id}`} name="paytr_submerchant_key" autoComplete="off" defaultValue={venue.paytrKey ?? ''} className="input" />
          <p className="hint">Boş bırakılırsa mevcut anahtar değişmez.</p>
        </div>
      </div>
      <FormMessage state={state} />
      <div className="flex flex-wrap gap-2">
        <SubmitButton name="intent" value="save" className="btn-primary">Kaydet</SubmitButton>
        {venue.status !== 'active' ? (
          <SubmitButton name="intent" value="approve" className="btn-accent" pendingLabel="…">Onayla</SubmitButton>
        ) : null}
        {venue.status !== 'suspended' ? (
          <SubmitButton name="intent" value="suspend" className="btn-secondary text-danger" pendingLabel="…">Askıya al</SubmitButton>
        ) : null}
      </div>
    </form>
    <PlanControl venue={venue} />
    </div>
  );
}

function PlanControl({ venue }: { venue: AdminVenue }) {
  const [state, action] = useActionState<ActionState, FormData>(adminSetPlan, null);
  const active = venue.plan === 'pro' && (!venue.planExpiresAt || Date.parse(venue.planExpiresAt) > Date.now());
  return (
    <form action={action} className="space-y-3 border-t border-border pt-4">
      <input type="hidden" name="venueId" value={venue.id} />
      <div className="flex flex-wrap items-center gap-2 text-sm">
        <span className="font-semibold">Paket:</span>
        {active ? <span className="badge bg-volt text-primary">PRO</span> : <span className="badge bg-gray-200 text-textPrimary">ÜCRETSİZ</span>}
        <span className="text-textSecondary">
          {venue.plan === 'pro'
            ? venue.planExpiresAt
              ? `${active ? 'bitiş' : 'süresi doldu'}: ${formatDateTime(venue.planExpiresAt)}`
              : 'süresiz'
            : null}
        </span>
      </div>
      <div className="flex flex-wrap items-end gap-2">
        <SubmitButton name="intent" value="pro90" className="btn-accent btn-sm" pendingLabel="…">90 gün Pro (pilot)</SubmitButton>
        <div>
          <label htmlFor={`until-${venue.id}`} className="label">Pro bitiş tarihi</label>
          <input id={`until-${venue.id}`} name="until" type="date" className="input" />
        </div>
        <SubmitButton name="intent" value="pro_custom" className="btn-secondary btn-sm" pendingLabel="…">Bu tarihe kadar Pro</SubmitButton>
        {venue.plan === 'pro' ? (
          <SubmitButton name="intent" value="free" className="btn-secondary btn-sm text-danger" pendingLabel="…">Ücretsize çevir</SubmitButton>
        ) : null}
      </div>
      <FormMessage state={state} />
    </form>
  );
}
