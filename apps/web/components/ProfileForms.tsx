"use client";

import { useActionState } from "react";
import { removeAvatar, saveAvatar, saveProfile } from "@/app/(site)/conta/actions";
import type { FormState } from "@/lib/form";

const initial: FormState = {};

export function ProfileForm({ username, name, bio }: { username: string; name: string; bio: string }) {
  const [state, action, pending] = useActionState(saveProfile, initial);
  return (
    <form action={action}>
      <input type="hidden" name="username" value={username} />
      <label className="field">
        Nome
        <input className="input" name="name" defaultValue={name} maxLength={80} required />
        {state.fields?.name && <span role="alert">{state.fields.name}</span>}
      </label>
      <label className="field">
        Biografia
        <textarea className="input" name="bio" defaultValue={bio} maxLength={500} rows={4} />
        {state.fields?.bio && <span role="alert">{state.fields.bio}</span>}
      </label>
      <p role="alert">{state.message}</p>
      <p role="status">{state.done}</p>
      <button className="btn btn-primary" disabled={pending}>Salvar perfil</button>
    </form>
  );
}

export function AvatarForm({ hasAvatar }: { hasAvatar: boolean }) {
  const [state, action, pending] = useActionState(saveAvatar, initial);
  return (
    <>
      <form action={action}>
        <label className="field">
          Foto (JPEG, PNG ou WebP, até 5 MB)
          <input className="input" type="file" name="file" accept="image/jpeg,image/png,image/webp" required />
        </label>
        <p role="alert">{state.message}</p>
        <p role="status">{state.done}</p>
        <button className="btn" disabled={pending}>Enviar foto</button>
      </form>
      {hasAvatar && (
        <form action={removeAvatar}>
          <button className="btn btn-small">Remover foto</button>
        </form>
      )}
    </>
  );
}
