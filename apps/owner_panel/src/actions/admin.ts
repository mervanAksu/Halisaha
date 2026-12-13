'use server';

import { revalidatePath } from 'next/cache';
import { actionClient } from '@/lib/context';
import { fail, ok, type ActionState } from '@/lib/action-state';
import { toTurkishError } from '@/lib/errors';
import { optStr, parseNumber, str } from '@/lib/form';
import type { VenueStatus } from '@/lib/database.types';
import { isDateString } from '@/lib/time';

const STATUSES: VenueStatus[] = ['pending', 'active', 'suspended'];

export async function adminUpdateVenue(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));

  const venueId = str(formData, 'venueId');
  const intent = str(formData, 'intent');
  let status: VenueStatus | undefined;
  if (intent === 'approve') status = 'active';
  else if (intent === 'suspend') status = 'suspended';
  else {
    const s = str(formData, 'status');
    status = STATUSES.find((x) => x === s);
  }

  let commissionBps: number | undefined;
  const pct = str(formData, 'commission_pct');
  if (pct !== '') {
    const n = parseNumber(pct);
    if (n === null || n < 0 || n > 50) return fail('Komisyon oranı % 0 ile % 50 arasında olmalı.');
    commissionBps = Math.round(n * 100);
  }
  // admin_update_venue uses coalesce(): an empty key leaves the stored key unchanged.
  const key = optStr(formData, 'paytr_submerchant_key');

  const { error } = await client.supabase.rpc('admin_update_venue', {
    p_venue_id: venueId,
    p_status: status,
    p_commission_bps: commissionBps,
    p_paytr_submerchant_key: key,
  });
  if (error) return fail(toTurkishError(error));

  revalidatePath('/admin/venues');
  revalidatePath('/', 'layout');
  return ok('Tesis güncellendi.');
}

export async function verifyPayout(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));

  const venueId = str(formData, 'venueId');
  if (!venueId) return fail(toTurkishError({ message: 'forbidden' }));

  const { error } = await client.supabase.rpc('admin_verify_payout', { p_venue_id: venueId });
  if (error) return fail(toTurkishError(error));

  revalidatePath('/admin/payouts');
  return ok('IBAN doğrulandı.');
}

const DAY_MS = 86_400_000;

/** Sets a venue's package (ADR-13). intent: pro90 | pro_custom | free. */
export async function adminSetPlan(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));

  const venueId = str(formData, 'venueId');
  const intent = str(formData, 'intent');
  if (!venueId) return fail(toTurkishError({ message: 'venue_not_found' }));

  let plan: 'free' | 'pro' = 'pro';
  let expiresAt: string | undefined;
  if (intent === 'free') {
    plan = 'free';
  } else if (intent === 'pro90') {
    expiresAt = new Date(Date.now() + 90 * DAY_MS).toISOString();
  } else if (intent === 'pro_custom') {
    const until = str(formData, 'until');
    if (!isDateString(until)) return fail('Bitiş tarihini seç.');
    expiresAt = new Date(`${until}T23:59:59+03:00`).toISOString();
  } else if (intent !== 'pro_unlimited') {
    return fail(toTurkishError({ message: 'invalid_plan' }));
  }

  const { error } = await client.supabase.rpc('admin_set_venue_plan', {
    p_venue_id: venueId,
    p_plan: plan,
    p_expires_at: expiresAt,
  });
  if (error) return fail(toTurkishError(error));

  revalidatePath('/admin/venues');
  revalidatePath('/', 'layout');
  return ok(plan === 'free' ? 'Paket Ücretsiz yapıldı.' : 'Pro paket açıldı.');
}

/** Gives the owner role to an existing account by e-mail (onboarding without SQL). */
export async function adminGrantOwner(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));

  const email = str(formData, 'email').toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254) return fail('Geçerli bir e-posta gir.');

  const { data, error } = await client.supabase.rpc('admin_grant_owner', { p_email: email });
  if (error) return fail(toTurkishError(error));
  const row = data?.[0];
  if (row?.role === 'admin') return ok('Bu hesap zaten yönetici; değişiklik yapılmadı.');
  return ok(`${row?.full_name || email} artık işletmeci. Panele bu e-posta ve şifresiyle girip tesisini ekleyebilir.`);
}
