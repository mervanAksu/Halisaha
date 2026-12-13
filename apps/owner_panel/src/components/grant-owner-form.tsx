'use client';

import { useActionState } from 'react';
import { adminGrantOwner } from '@/actions/admin';
import { FormMessage } from '@/components/form-message';
import { SubmitButton } from '@/components/submit-button';
import type { ActionState } from '@/lib/action-state';

export function GrantOwnerForm() {
  const [state, action] = useActionState<ActionState, FormData>(adminGrantOwner, null);
  return (
    <form action={action} className="panel-card max-w-2xl space-y-4">
      <div>
        <label htmlFor="email" className="label">İşletmecinin e-postası</label>
        <input id="email" name="email" type="email" required autoComplete="off" className="input" placeholder="isletme@ornek.com" />
        <p className="hint">Hesap önceden oluşturulmuş olmalı (aşağıdaki 1. adım).</p>
      </div>
      <FormMessage state={state} />
      <SubmitButton pendingLabel="Yetki veriliyor…">İşletmeci yetkisi ver</SubmitButton>
    </form>
  );
}
