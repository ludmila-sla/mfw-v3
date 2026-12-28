import { randomUUID } from "node:crypto";
import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { withdraw } from "@/app/(site)/ganhos/actions";
import { day } from "@/lib/cases";
import { money } from "@/lib/money";
import { currentAccount, financial } from "@/lib/session";

export const metadata: Metadata = { title: "Ganhos" };

type Props = { searchParams: Promise<{ erro?: string; feito?: string }> };

const errors: Record<string, string> = {
  "400": "Informe um valor e uma chave PIX válidos.",
  "403": "Saques exigem conta ativa, sem suspensão, de maior de 18 anos.",
  "409": "Saldo insuficiente ou pedido já registrado.",
};
const statuses = { requested: "Em processamento", paid: "Pago", failed: "Recusado, valor devolvido" };

async function load() {
  try {
    const client = await financial();
    const [earnings, withdrawals] = await Promise.all([client.GET("/earnings"), client.GET("/withdrawals")]);
    return earnings.data && withdrawals.data ? { earnings: earnings.data, withdrawals: withdrawals.data.items } : undefined;
  } catch {
    return undefined;
  }
}

export default async function EarningsPage({ searchParams }: Props) {
  if ((await currentAccount()).account?.status !== "active") redirect("/entrar");
  const { erro, feito } = await searchParams;
  const data = await load();

  return (
    <section className="section stack">
      <h1>Ganhos</h1>
      {erro !== undefined && <p role="alert">{errors[erro] ?? "Não foi possível concluir. Tente novamente em instantes."}</p>}
      {feito && <p role="status">Saque registrado.</p>}
      {!data ? (
        <p role="alert">Serviço indisponível. Tente novamente em instantes.</p>
      ) : (
        <>
          <p>Disponível: <strong>{money(data.earnings.availableCents)}</strong></p>
          <p className="muted">Pendente de liberação: {money(data.earnings.pendingCents)}</p>

          <h2>Por mês</h2>
          {data.earnings.periods.length === 0 && <p className="muted">Nenhum mês fechado.</p>}
          <ul>
            {data.earnings.periods.map((period) => (
              <li key={period.month}>
                {period.month}: {money(period.amountCents)}, {Math.round(period.milliseconds / 60000)} min de leitura{period.released ? "" : " (pendente)"}
              </li>
            ))}
          </ul>

          {data.earnings.availableCents > 0 && (
            <form action={withdraw} className="card stack">
              <h2>Sacar por PIX</h2>
              <input type="hidden" name="requestId" value={randomUUID()} />
              <label className="field">Valor (R$)
                <input name="amount" required inputMode="decimal" maxLength={14} />
              </label>
              <label className="field">Chave PIX
                <input name="pixKey" required minLength={5} maxLength={140} />
              </label>
              <button className="btn btn-primary">Solicitar saque</button>
            </form>
          )}

          <h2>Saques</h2>
          {data.withdrawals.length === 0 && <p className="muted">Nenhum saque.</p>}
          <ul>
            {data.withdrawals.map((item) => (
              <li key={item.id}>
                {day(new Date(item.createdAt).toISOString())}: {money(item.amountCents)} para {item.pixKey} — {statuses[item.status]}
              </li>
            ))}
          </ul>
        </>
      )}
    </section>
  );
}
