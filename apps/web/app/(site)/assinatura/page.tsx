import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { cancelSubscription, subscribe } from "@/app/(site)/assinatura/actions";
import { day } from "@/lib/cases";
import { money } from "@/lib/money";
import { currentAccount, financial } from "@/lib/session";

export const metadata: Metadata = { title: "Assinatura" };

type Props = { searchParams: Promise<{ erro?: string }> };

export default async function SubscriptionPage({ searchParams }: Props) {
  if ((await currentAccount()).account?.status !== "active") redirect("/entrar");
  const { erro } = await searchParams;
  const data = await financial().then((client) => client.GET("/subscription")).then((reply) => reply.data, () => undefined);

  return (
    <section className="section card account stack">
      <h1>Assinatura</h1>
      {erro && <p role="alert">Não foi possível concluir. Tente novamente em instantes.</p>}
      {!data ? (
        <p role="alert">Serviço indisponível. Tente novamente em instantes.</p>
      ) : (
        <>
          {data.premiumUntil !== null && data.status !== "inactive" ? (
            <p>
              {data.status === "active" ? "Assinatura ativa" : "Assinatura cancelada"}. Acesso premium até {day(new Date(data.premiumUntil).toISOString())}.
            </p>
          ) : (
            <p>Você não tem assinatura ativa.</p>
          )}
          {data.priceCents !== null && <p className="muted">Plano: {money(data.priceCents)}.</p>}
          {data.status === "active" ? (
            <form action={cancelSubscription}>
              <button className="btn">Cancelar assinatura</button>
            </form>
          ) : data.priceCents !== null ? (
            <form action={subscribe}>
              <button className="btn btn-primary">Assinar</button>
            </form>
          ) : (
            <p className="muted">A assinatura ainda não está disponível.</p>
          )}
        </>
      )}
    </section>
  );
}
