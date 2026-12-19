'use client';

import { useState, useTransition } from 'react';
import { saveVenuePhotos } from '@/actions/venues';
import { PHOTO_LABEL_TEXT, PHOTO_LABEL_KEYS } from '@/lib/photo-labels';
import { FormMessage } from '@/components/form-message';
import type { ActionState } from '@/lib/action-state';
import { createClient } from '@/lib/supabase/client';
import { photoUrl } from '@/lib/storage';

const MAX_PHOTOS = 10;
const MAX_BYTES = 5 * 1024 * 1024;
const EXT_BY_TYPE: Record<string, string> = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };

export function PhotoManager({
  venueId,
  initialPaths,
  initialCover,
  initialLabels,
}: {
  venueId: string;
  initialPaths: string[];
  initialCover: string | null;
  initialLabels: Record<string, string>;
}) {
  const [paths, setPaths] = useState(initialPaths);
  const [cover, setCover] = useState<string | null>(initialCover);
  const [labels, setLabels] = useState<Record<string, string>>(initialLabels ?? {});
  const [state, setState] = useState<ActionState>(null);
  const [pending, startTransition] = useTransition();

  function persist(
    nextPaths: string[],
    nextCover: string | null,
    successMessage: string,
    nextLabels: Record<string, string> = labels,
  ) {
    startTransition(async () => {
      const res = await saveVenuePhotos(venueId, nextCover, nextPaths, nextLabels);
      if (res?.ok) {
        setPaths(nextPaths);
        setCover(nextCover);
        setLabels(nextLabels);
        setState({ ok: true, message: successMessage });
      } else {
        setState(res);
      }
    });
  }

  function onFiles(files: FileList | null) {
    if (!files || files.length === 0) return;
    const list = Array.from(files);
    if (paths.length + list.length > MAX_PHOTOS) {
      setState({ ok: false, message: `En fazla ${MAX_PHOTOS} fotoğraf yükleyebilirsin.` });
      return;
    }
    for (const f of list) {
      if (!EXT_BY_TYPE[f.type]) return setState({ ok: false, message: 'Yalnızca JPG, PNG veya WebP yükleyebilirsin.' });
      if (f.size > MAX_BYTES) return setState({ ok: false, message: 'Her fotoğraf en fazla 5 MB olabilir.' });
    }

    startTransition(async () => {
      const supabase = createClient();
      const uploaded: string[] = [];
      for (const f of list) {
        const path = `${venueId}/${crypto.randomUUID()}.${EXT_BY_TYPE[f.type]}`;
        const { error } = await supabase.storage.from('venue-photos').upload(path, f, { contentType: f.type, upsert: false });
        if (error) {
          setState({ ok: false, message: 'Fotoğraf yüklenemedi. Biraz sonra tekrar dene.' });
          return;
        }
        uploaded.push(path);
      }
      const nextPaths = [...paths, ...uploaded];
      const res = await saveVenuePhotos(venueId, cover ?? nextPaths[0] ?? null, nextPaths, labels);
      if (res?.ok) {
        setPaths(nextPaths);
        setCover(cover ?? nextPaths[0] ?? null);
        setState({ ok: true, message: 'Fotoğraflar yüklendi.' });
      } else {
        setState(res);
      }
    });
  }

  function remove(path: string) {
    const nextPaths = paths.filter((p) => p !== path);
    const nextCover = cover === path ? (nextPaths[0] ?? null) : cover;
    const nextLabels = { ...labels };
    delete nextLabels[path];
    startTransition(async () => {
      const res = await saveVenuePhotos(venueId, nextCover, nextPaths, nextLabels);
      if (!res?.ok) {
        setState(res);
        return;
      }
      await createClient().storage.from('venue-photos').remove([path]);
      setPaths(nextPaths);
      setCover(nextCover);
      setLabels(nextLabels);
      setState({ ok: true, message: 'Fotoğraf silindi.' });
    });
  }

  function setLabel(path: string, label: string) {
    const nextLabels = { ...labels };
    if (label) nextLabels[path] = label;
    else delete nextLabels[path];
    persist(paths, cover, 'Etiket kaydedildi.', nextLabels);
  }

  function move(path: string, delta: -1 | 1) {
    const i = paths.indexOf(path);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= paths.length) return;
    const next = [...paths];
    [next[i], next[j]] = [next[j], next[i]];
    persist(next, cover, 'Sıra güncellendi.');
  }

  return (
    <div className="space-y-4">
      <p className="text-sm text-textSecondary">
        Oyuncular rezervasyon yaparken bu fotoğrafları görür. Dışarıdan görünüm, saha, soyunma odası ve duş fotoğrafı
        eklemen önerilir; her fotoğrafa ne gösterdiğini seç.
      </p>
      {paths.length === 0 ? <p className="text-sm text-textSecondary">Henüz fotoğraf yok.</p> : null}
      <ul className="grid grid-cols-2 gap-4 md:grid-cols-4">
        {paths.map((p) => (
          <li key={p} className="overflow-hidden rounded-xl border border-border">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={photoUrl(p)}
              alt={labels[p] ? PHOTO_LABEL_TEXT[labels[p]] ?? 'Tesis fotoğrafı' : 'Tesis fotoğrafı'}
              className="aspect-video w-full object-cover"
            />
            <div className="p-2 pb-0">
              <label htmlFor={`label-${p}`} className="sr-only">Bu fotoğrafta ne var?</label>
              <select
                id={`label-${p}`}
                className="input"
                value={labels[p] ?? ''}
                disabled={pending}
                onChange={(e) => setLabel(p, e.target.value)}
              >
                <option value="">Ne gösteriyor? (seç)</option>
                {PHOTO_LABEL_KEYS.map((k) => (
                  <option key={k} value={k}>{PHOTO_LABEL_TEXT[k]}</option>
                ))}
              </select>
            </div>
            <div className="flex flex-wrap items-center gap-2 p-2">
              {cover === p ? (
                <span className="badge bg-accentSoft text-primary">Kapak</span>
              ) : (
                <button type="button" disabled={pending} className="btn-secondary btn-sm" onClick={() => persist(paths, p, 'Kapak fotoğrafı güncellendi.')}>
                  Kapak yap
                </button>
              )}
              <button type="button" disabled={pending || paths.indexOf(p) === 0} className="btn-secondary btn-sm" aria-label="Öne al" onClick={() => move(p, -1)}>
                ←
              </button>
              <button type="button" disabled={pending || paths.indexOf(p) === paths.length - 1} className="btn-secondary btn-sm" aria-label="Arkaya al" onClick={() => move(p, 1)}>
                →
              </button>
              <button type="button" disabled={pending} className="btn-secondary btn-sm text-danger" onClick={() => remove(p)}>
                Sil
              </button>
            </div>
          </li>
        ))}
      </ul>
      <div>
        <label htmlFor="photo-upload" className="label">Fotoğraf yükle (JPG, PNG, WebP · en fazla 5 MB)</label>
        <input
          id="photo-upload"
          type="file"
          multiple
          accept="image/jpeg,image/png,image/webp"
          disabled={pending}
          onChange={(e) => {
            onFiles(e.target.files);
            e.target.value = '';
          }}
          className="text-sm"
        />
      </div>
      {pending ? <p role="status" className="text-sm text-textSecondary">İşleniyor…</p> : null}
      <FormMessage state={state} />
    </div>
  );
}
