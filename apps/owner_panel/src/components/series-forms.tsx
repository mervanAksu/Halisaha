'use client';

import { useActionState, useState } from 'react';
import { cancelSeries, createSeries } from '@/actions/pro';
import { FormMessage } from '@/components/form-message';
import { SubmitButton } from '@/components/submit-button';
import type { ActionState } from '@/lib/action-state';

export type SeriesPitch = { id: string; name: string; slotMinutes: number };

export function SeriesCreateForm({ pitches, defaultDate }: { pitches: SeriesPitch[]; defaultDate: string }) {
  const [state, action] = useActionState<ActionState, FormData>(createSeries, null);
  const [pitchId, setPitchId] = useState(pitches[0]?.id ?? '');
  const slot = pitches.find((p) => p.id === pitchId)?.slotMinutes ?? 60;

  return (
    <form action={action} className="panel-card space-y-4" aria-labelledby="new-series">
      <div>
        <h2 id="new-series" className="text-[17px] font-semibold text-primary">Yeni sabit rezervasyon</h2>
        <p className="hint">
          Her hafta aynı gün ve saatte oynayan takımı bir kez gir. Seçtiğin hafta sayısı kadar maç takvime işlenir;
          o saati dolu olan haftalar atlanır ve sana söylenir.
        </p>
      </div>
      <div className="grid gap-4 md:grid-cols-3">
        <div>
          <label htmlFor="pitchId" className="label">Saha</label>
          <select id="pitchId" name="pitchId" className="input" value={pitchId} onChange={(e) => setPitchId(e.target.value)}>
            {pitches.map((p) => (
              <option key={p.id} value={p.id}>{p.name}</option>
            ))}
          </select>
        </div>
        <div>
          <label htmlFor="firstDate" className="label">İlk maç günü</label>
          <input id="firstDate" name="firstDate" type="date" required defaultValue={defaultDate} className="input" />
          <p className="hint">Haftanın günü bu tarihten alınır.</p>
        </div>
        <div>
          <label htmlFor="time" className="label">Başlangıç saati</label>
          <input id="time" name="time" type="time" required defaultValue="21:00" step={1800} className="input" />
        </div>
        <div>
          <label htmlFor="duration" className="label">Süre</label>
          <select id="duration" name="duration" className="input" key={slot} defaultValue={String(slot)}>
            <option value="60">60 dakika</option>
            <option value="90">90 dakika</option>
            <option value="120">120 dakika</option>
          </select>
        </div>
        <div>
          <label htmlFor="weeks" className="label">Kaç hafta</label>
          <input id="weeks" name="weeks" type="number" min={1} max={26} required defaultValue={12} className="input" />
          <p className="hint">En fazla 26 hafta (6 ay). Bitince yenisini açarsın.</p>
        </div>
        <div>
          <label htmlFor="customerName" className="label">Takım / müşteri adı</label>
          <input id="customerName" name="customerName" required maxLength={80} placeholder="Ör. Salı Akşamcıları – Ahmet" className="input" />
        </div>
        <div>
          <label htmlFor="customerPhone" className="label">Telefon (isteğe bağlı)</label>
          <input id="customerPhone" name="customerPhone" type="tel" maxLength={20} className="input" />
        </div>
        <div className="md:col-span-2">
          <label htmlFor="note" className="label">Not (isteğe bağlı)</label>
          <input id="note" name="note" maxLength={500} placeholder="Ör. ücret ay sonunda toplu" className="input" />
        </div>
      </div>
      <FormMessage state={state} />
      <SubmitButton pendingLabel="Takvime işleniyor…">Takvime işle</SubmitButton>
    </form>
  );
}

export function SeriesCancelButton({ seriesId, upcoming }: { seriesId: string; upcoming: number }) {
  const [state, action] = useActionState<ActionState, FormData>(cancelSeries, null);
  const [confirming, setConfirming] = useState(false);
  if (upcoming === 0 && !state) return null;
  return (
    <div className="space-y-2">
      {!confirming ? (
        <button type="button" className="btn-secondary btn-sm text-danger" onClick={() => setConfirming(true)}>
          Seriyi durdur
        </button>
      ) : (
        <form action={action} className="space-y-2 rounded-xl border border-danger/30 bg-danger/5 p-3">
          <input type="hidden" name="seriesId" value={seriesId} />
          <p className="text-sm">Gelecekteki {upcoming} maç iptal edilir. Geçmiş maçlar kayıtta kalır.</p>
          <div className="flex gap-2">
            <SubmitButton className="btn-danger btn-sm" pendingLabel="Durduruluyor…">Evet, durdur</SubmitButton>
            <button type="button" className="btn-secondary btn-sm" onClick={() => setConfirming(false)}>Vazgeç</button>
          </div>
        </form>
      )}
      <FormMessage state={state} />
    </div>
  );
}
