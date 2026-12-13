'use client';

import { useActionState, useState } from 'react';
import { blockCustomer, unblockCustomer } from '@/actions/pro';
import { FormMessage } from '@/components/form-message';
import { SubmitButton } from '@/components/submit-button';
import type { ActionState } from '@/lib/action-state';

export function CustomerBlockControl({ venueId, userId, blocked }: { venueId: string; userId: string; blocked: boolean }) {
  const [blockState, blockAction] = useActionState<ActionState, FormData>(blockCustomer, null);
  const [unblockState, unblockAction] = useActionState<ActionState, FormData>(unblockCustomer, null);
  const [confirming, setConfirming] = useState(false);

  if (blocked) {
    return (
      <div className="space-y-2">
        <form action={unblockAction}>
          <input type="hidden" name="venueId" value={venueId} />
          <input type="hidden" name="userId" value={userId} />
          <SubmitButton className="btn-secondary btn-sm" pendingLabel="…">Kara listeden çıkar</SubmitButton>
        </form>
        <FormMessage state={unblockState} />
      </div>
    );
  }

  return (
    <div className="space-y-2">
      {!confirming ? (
        <button type="button" className="btn-secondary btn-sm text-danger" onClick={() => setConfirming(true)}>
          Kara listeye al
        </button>
      ) : (
        <form action={blockAction} className="space-y-2 rounded-xl border border-danger/30 bg-danger/5 p-3">
          <input type="hidden" name="venueId" value={venueId} />
          <input type="hidden" name="userId" value={userId} />
          <p className="text-sm">
            Bu müşteri sahanda uygulamadan rezervasyon yapamaz. Mevcut rezervasyonları iptal edilmez.
          </p>
          <label htmlFor={`reason-${userId}`} className="label">Neden (yalnızca sen görürsün)</label>
          <input id={`reason-${userId}`} name="reason" maxLength={300} className="input" placeholder="Ör. iki kez haber vermeden gelmedi" />
          <div className="flex gap-2">
            <SubmitButton className="btn-danger btn-sm" pendingLabel="…">Kara listeye al</SubmitButton>
            <button type="button" className="btn-secondary btn-sm" onClick={() => setConfirming(false)}>Vazgeç</button>
          </div>
        </form>
      )}
      <FormMessage state={blockState} />
    </div>
  );
}
