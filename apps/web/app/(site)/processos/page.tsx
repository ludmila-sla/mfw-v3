import type { Metadata } from "next";
import { redirect } from "next/navigation";
import type { Schemas } from "@mfw/contracts";
import { sendStatement } from "@/app/(site)/processos/actions";
import { caseStatus, day, measureLabels } from "@/lib/cases";
import { core, currentAccount } from "@/lib/session";

export const metadata: Metadata = { title: "Processos de moderação" };

type Props = { searchParams: Promise<{ erro?: string; feito?: string }> };

const open = (item: Schemas["Case"]) => {
  const now = new Date().toISOString();
  if (item.status === "awaiting_response" && item.responseDueAt > now) return { kind: "response", label: "Sua manifestação", button: "Enviar manifestação" };
  if (item.status === "decided" && item.outcome === "upheld" && (item.appealDueAt ?? "") > now) return { kind: "appeal", label: "Seu recurso", button: "Enviar recurso" };
  return undefined;
};

export default async function CasesPage({ searchParams }: Props) {
  if ((await currentAccount()).account?.status !== "active") redirect("/entrar");
  const { erro, feito } = await searchParams;
  const { data } = await (await core()).GET("/me/cases");
  if (!data) throw new Error("core");

  return (
    <section className="section stack">
      <h1>Processos de moderação</h1>
      {erro && <p role="alert">Não foi possível enviar. O prazo pode ter encerrado.</p>}
      {feito && <p role="status">Enviado.</p>}
      {data.items.length === 0 && <p className="muted">Nenhum processo.</p>}
      {data.items.map((item) => {
        const action = open(item);
        return (
          <article key={item.id} className="card stack">
            <h2>{item.title}</h2>
            <p className="chip">{caseStatus[item.status]}</p>
            <p>Denúncia de plágio: {item.allegation}</p>
            {item.status === "awaiting_response" && <p>Manifeste-se até {day(item.responseDueAt)}.</p>}
            {item.response && <p>Sua manifestação: {item.response}</p>}
            {item.outcome && (
              <p>
                {item.outcome === "upheld" ? "Denúncia procedente" : "Denúncia improcedente"}: {item.appealRationale ?? item.rationale}
                {item.outcome === "upheld" && item.measures?.length ? ` Medidas: ${item.measures.map((name) => measureLabels[name as keyof typeof measureLabels]).join(", ")}.` : ""}
              </p>
            )}
            {item.appeal && <p>Seu recurso: {item.appeal}</p>}
            {action && (
              <form action={sendStatement} className="stack">
                <input type="hidden" name="case" value={item.id} />
                <input type="hidden" name="kind" value={action.kind} />
                {item.appealDueAt && <p>Recurso até {day(item.appealDueAt)}.</p>}
                <label className="field">{action.label}
                  <textarea name="text" required maxLength={4000} rows={6} />
                </label>
                <button className="btn btn-primary">{action.button}</button>
              </form>
            )}
          </article>
        );
      })}
    </section>
  );
}
