import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { closePeriod, releasePeriod } from "@/app/(site)/admin/financeiro/actions";
import { money } from "@/lib/money";
import { currentAccount, financial } from "@/lib/session";

export const metadata: Metadata = { title: "Fechamento mensal" };

type Props = { searchParams: Promise<{ erro?: string; feito?: string }> };

const errors: Record<string, string> = {
  "400": "Informe um mês encerrado e a receita de anúncios.",
  "403": "Você não tem permissão para essa ação.",
  "404": "Mês não fechado.",
  "409": "O mês já foi fechado com outra receita.",
  "503": "Fechamento indisponível: percentuais não configurados ou serviço fora do ar.",
};

export default async function PeriodsPage({ searchParams }: Props) {
  const { account } = await currentAccount();
  if (account?.status !== "active") redirect("/entrar");
  if (!account.roles.includes("admin")) notFound();
  const { erro, feito } = await searchParams;
  const data = await financial().then((client) => client.GET("/admin/periods")).then((reply) => reply.data, () => undefined);

  return (
    <section className="section stack">
      <h1>Fechamento mensal</h1>
      {erro !== undefined && <p role="alert">{errors[erro] ?? "Não foi possível concluir. Tente novamente."}</p>}
      {feito && <p role="status">Ação registrada.</p>}
      <form action={closePeriod} className="card stack">
        <label className="field">Mês (AAAA-MM)
          <input name="month" required pattern="[0-9]{4}-(0[1-9]|1[0-2])" maxLength={7} />
        </label>
        <label className="field">Receita de anúncios (R$)
          <input name="adRevenue" required inputMode="decimal" maxLength={14} />
        </label>
        <button className="btn btn-primary">Fechar mês</button>
      </form>
      {!data && <p role="alert">Serviço indisponível. Tente novamente em instantes.</p>}
      {data?.items.map((period) => (
        <article key={period.month} className="card stack">
          <h2>{period.month}</h2>
          <p>Fundo {money(period.fundCents)}: assinaturas {money(period.subscriptionRevenueCents)}, anúncios {money(period.adRevenueCents)}.</p>
          {period.released ? (
            <p className="muted">Liberado.</p>
          ) : (
            <form action={releasePeriod}>
              <input type="hidden" name="month" value={period.month} />
              <button className="btn" aria-label={`Liberar ${period.month}`}>Liberar valores</button>
            </form>
          )}
        </article>
      ))}
    </section>
  );
}
