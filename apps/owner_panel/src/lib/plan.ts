import type { createClient } from '@/lib/supabase/server';
import type { VenuePlan } from '@/lib/database.types';
import { toTurkishError } from '@/lib/errors';

type Client = Awaited<ReturnType<typeof createClient>>;

export type PlanInfo = { plan: VenuePlan; expiresAt: string | null; hasPro: boolean };

/** Plan of a venue (ADR-13). Plan columns are not readable directly; owner_get_plan checks access. */
export async function loadPlan(supabase: Client, venueId: string): Promise<PlanInfo> {
  const { data, error } = await supabase.rpc('owner_get_plan', { p_venue_id: venueId });
  if (error) throw new Error(toTurkishError(error));
  const row = data?.[0];
  return {
    plan: row?.plan ?? 'free',
    expiresAt: row?.plan_expires_at ?? null,
    hasPro: row?.has_pro ?? false,
  };
}

export type Feature = { title: string; detail: string };

/** What every venue gets. Shown on the plan page and to venue owners during the pilot. */
export const FREE_FEATURES: Feature[] = [
  { title: 'Uygulamada listelenme', detail: 'Oyuncular sahanı ilçe ilçe bulur, boş saatleri görür.' },
  { title: 'Online rezervasyon', detail: 'Gece yarısı bile telefon açmadan rezervasyon gelir.' },
  { title: 'Takvim', detail: 'Bütün sahaların tek ekranda: dolu, boş, kapalı saatler.' },
  { title: 'Telefon rezervasyonu girme', detail: 'Telefonla gelenler de aynı takvimde. Çift rezervasyon olmaz.' },
  { title: 'Saat kapatma', detail: 'Bakım, turnuva, okul saatleri için saati kapat.' },
  { title: 'Geldi / gelmedi', detail: 'Maçtan sonra işaretle, kayıt tutulsun.' },
];

/** What the Pro package adds. */
export const PRO_FEATURES: Feature[] = [
  {
    title: 'Sabit rezervasyonlar',
    detail: 'Her hafta aynı saatte oynayan takımı bir kez gir, 26 haftaya kadar takvime otomatik işlensin.',
  },
  {
    title: 'Müşteri listesi',
    detail: 'Kim kaç kez geldi, kaç kez gelmedi, en son ne zaman oynadı. Telefonları tek yerde.',
  },
  {
    title: 'Kara liste',
    detail: 'Habersiz gelmeyen müşteriyi online rezervasyona kapat. Saha boş kalmasın.',
  },
  {
    title: 'Doluluk ve ciro raporu',
    detail: 'Hangi gün ve saatler boş kalıyor, bu ay tahmini ciro ne, kaç maç gelmedi.',
  },
];

export const PRO_ROUTES = ['/recurring', '/customers', '/reports'];
