"use client";

import { useActionState } from "react";
import { sendReport } from "@/app/(site)/denunciar/actions";
import type { FormState } from "@/lib/form";

const initial: FormState = {};

const reasons = [
  ["spam", "Spam"],
  ["harassment", "Assédio"],
  ["hate", "Discurso de ódio"],
  ["sexual", "Conteúdo sexual indevido"],
  ["violence", "Violência"],
  ["plagiarism", "Plágio"],
  ["illegal", "Conteúdo ilegal"],
  ["other", "Outro"],
] as const;

export function ReportForm({ targetType, targetId }: { targetType: string; targetId: string }) {
  const [state, action, pending] = useActionState(sendReport, initial);
  if (state.done) return <p role="status">{state.done}</p>;
  return (
    <form action={action} className="card">
      <input type="hidden" name="targetType" value={targetType} />
      <input type="hidden" name="targetId" value={targetId} />
      <label className="field">
        Motivo
        <select className="input" name="reason">
          {reasons.map(([value, label]) => <option key={value} value={value}>{label}</option>)}
        </select>
      </label>
      <label className="field">
        Detalhes (opcional)
        <textarea className="input" name="details" maxLength={1000} rows={4} />
      </label>
      <label className="field">
        Imagem como evidência (opcional, até 5 MB)
        <input className="input" type="file" name="file" accept="image/jpeg,image/png,image/webp" />
      </label>
      <p role="alert">{state.message}</p>
      <button className="btn btn-primary" disabled={pending}>Enviar denúncia</button>
    </form>
  );
}
