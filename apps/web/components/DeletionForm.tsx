"use client";

import { useActionState } from "react";
import { cancelDeletion, requestDeletion } from "@/app/(site)/conta/actions";
import type { FormState } from "@/lib/form";

const initial: FormState = {};

export function DeletionForm({ deleteAt }: { deleteAt?: string | null }) {
  const [requested, request, requesting] = useActionState(requestDeletion, initial);
  const [canceled, cancel, canceling] = useActionState(cancelDeletion, initial);
  return deleteAt ? (
    <form action={cancel} className="stack">
      <p role="status">Sua conta será excluída em {new Date(deleteAt).toLocaleDateString("pt-BR", { timeZone: "America/Sao_Paulo" })}.</p>
      <p role="alert">{canceled.message}</p>
      <button className="btn" disabled={canceling}>Cancelar exclusão</button>
    </form>
  ) : (
    <form action={request} className="stack">
      <p className="muted">A conta, o perfil e suas obras são apagados em 30 dias. A renovação da assinatura é cancelada agora.</p>
      <label className="row">
        <input type="checkbox" name="confirm" required /> Quero excluir minha conta
      </label>
      <p role="alert">{requested.message}</p>
      <button className="btn" disabled={requesting}>Excluir conta</button>
    </form>
  );
}
