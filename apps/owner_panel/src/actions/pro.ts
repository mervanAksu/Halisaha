'use server';

import { revalidatePath } from 'next/cache';
import { actionClient } from '@/lib/context';
import { fail, ok, type ActionState } from '@/lib/action-state';
import { toTurkishError } from '@/lib/errors';
import { optStr, str } from '@/lib/form';
import { isDateString, toTimestamptz } from '@/lib/time';

const TIME_RE = /^([01]\d|2[0-3]):[0-5]\d$/;

function refreshBookings() {
  revalidatePath('/calendar');
  revalidatePath('/bookings');
  revalidatePath('/recurring');
}

type SeriesResult = { series_id: string; created: number; skipped: { starts_at: string; reason: string }[] };

export async function createSeries(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));

  const pitchId = str(formData, 'pitchId');
  const date = str(formData, 'firstDate');
  const time = str(formData, 'time');
  const duration = Number(str(formData, 'duration'));
  const weeks = Number(str(formData, 'weeks'));
  const name = str(formData, 'customerName');
  const phone = optStr(formData, 'customerPhone');
  const note = optStr(formData, 'note');

  if (!pitchId) return fail('Saha seç.');
  if (!isDateString(date) || !TIME_RE.test(time)) return fail('İlk maçın tarihini ve saatini gir.');
  if (![60, 90, 120].includes(duration)) return fail('Süre 60, 90 veya 120 dakika olmalı.');
  if (!Number.isInteger(weeks) || weeks < 1 || weeks > 26) return fail(toTurkishError({ message: 'invalid_weeks' }));
  if (!name) return fail(toTurkishError({ message: 'customer_name_required' }));
  if (name.length > 80) return fail('Müşteri adı en fazla 80 karakter olabilir.');
  if (phone && phone.length > 20) return fail('Telefon en fazla 20 karakter olabilir.');
  if (note && note.length > 500) return fail('Not en fazla 500 karakter olabilir.');

  const { data, error } = await client.supabase.rpc('owner_create_booking_series', {
    p_pitch_id: pitchId,
    p_first_starts_at: toTimestamptz(date, time),
    p_duration_minutes: duration,
    p_weeks: weeks,
    p_customer_name: name,
    p_customer_phone: phone,
    p_note: note,
  });
  if (error) return fail(toTurkishError(error));

  refreshBookings();
  const r = data as unknown as SeriesResult;
  const skipped = r.skipped?.length ?? 0;
  return ok(
    skipped === 0
      ? `${r.created} haftalık sabit rezervasyon takvime işlendi.`
      : `${r.created} hafta takvime işlendi. ${skipped} hafta o saat dolu ya da geçmiş olduğu için atlandı.`,
  );
}

export async function cancelSeries(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));
  const seriesId = str(formData, 'seriesId');
  if (!seriesId) return fail(toTurkishError({ message: 'forbidden' }));

  const { data, error } = await client.supabase.rpc('owner_cancel_booking_series', {
    p_series_id: seriesId,
    p_reason: optStr(formData, 'reason'),
  });
  if (error) return fail(toTurkishError(error));

  refreshBookings();
  return ok(`Seri durduruldu, ${data ?? 0} gelecek maç iptal edildi.`);
}

export async function blockCustomer(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));
  const venueId = str(formData, 'venueId');
  const userId = str(formData, 'userId');
  const reason = optStr(formData, 'reason');
  if (!venueId || !userId) return fail(toTurkishError({ message: 'forbidden' }));
  if (reason && reason.length > 300) return fail('Neden en fazla 300 karakter olabilir.');

  const { error } = await client.supabase.rpc('owner_block_customer', {
    p_venue_id: venueId,
    p_user_id: userId,
    p_reason: reason,
  });
  if (error) return fail(toTurkishError(error));
  revalidatePath('/customers');
  return ok('Müşteri kara listeye alındı. Bu sahada online rezervasyon yapamaz.');
}

export async function unblockCustomer(_prev: ActionState, formData: FormData): Promise<ActionState> {
  const client = await actionClient();
  if (!client) return fail(toTurkishError({ message: 'not_authenticated' }));
  const venueId = str(formData, 'venueId');
  const userId = str(formData, 'userId');
  if (!venueId || !userId) return fail(toTurkishError({ message: 'forbidden' }));

  const { error } = await client.supabase.rpc('owner_unblock_customer', { p_venue_id: venueId, p_user_id: userId });
  if (error) return fail(toTurkishError(error));
  revalidatePath('/customers');
  return ok('Kara listeden çıkarıldı.');
}
