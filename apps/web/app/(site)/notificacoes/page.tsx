import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import type { Schemas } from "@mfw/contracts";
import { notificationPreferences, notifications } from "@/lib/activity";
import { isMember } from "@/lib/library";
import { core } from "@/lib/session";
import { readAll, savePreferences } from "./actions";

export const metadata: Metadata = { title: "Notificações" };

type Props = { searchParams: Promise<{ cursor?: string; erro?: string; salvo?: string }> };

const preferences = [
  ["followers", "Novos seguidores"],
  ["comments", "Comentários e respostas"],
  ["likes", "Curtidas nos comentários"],
  ["chapters", "Capítulos de livros favoritos"],
  ["books", "Livros de quem você segue"],
] as const;

function describe({ type, actor, book, chapter }: Schemas["Notification"]) {
  const title = book?.title ?? "um livro";
  switch (type) {
    case "follower": return `${actor.name} começou a seguir você`;
    case "comment": return `${actor.name} comentou em ${title}`;
    case "reply": return `${actor.name} respondeu seu comentário em ${title}`;
    case "like": return `${actor.name} curtiu seu comentário em ${title}`;
    case "chapter": return `Novo capítulo em ${title}${chapter ? `: ${chapter.title}` : ""}`;
    case "book": return `${actor.name} publicou ${title}`;
  }
}

function target({ actor, book, chapter }: Schemas["Notification"]) {
  if (!book) return `/perfil/${actor.username}`;
  return chapter ? `/ler/${book.slug}/${chapter.id}` : `/livro/${book.slug}`;
}

export default async function NotificationsPage({ searchParams }: Props) {
  if (!(await isMember())) redirect("/entrar");
  const { cursor, erro, salvo } = await searchParams;
  const [page, chosen, cases] = await Promise.all([notifications(cursor), notificationPreferences(), (await core()).GET("/me/cases")]);
  const pending = cases.data?.items.some((item) => item.status !== "closed");

  return (
    <>
      <section className="section stack">
        <h1>Notificações</h1>
        {erro && <p role="alert">Não foi possível salvar.</p>}
        {pending && <p role="alert">Há um processo de moderação sobre uma obra sua. <Link className="link" href="/processos">Ver processo</Link></p>}
        <div className="row">
          <span className="muted">{page.unread === 1 ? "1 não lida" : `${page.unread} não lidas`}</span>
          {page.unread > 0 && (
            <form action={readAll}><button className="btn btn-small">Marcar todas como lidas</button></form>
          )}
        </div>
        {page.items.length === 0 ? (
          <p className="muted">Nenhuma notificação.</p>
        ) : (
          <ul className="toc card">
            {page.items.map((item) => (
              <li key={item.id}>
                <Link href={target(item)}>
                  <span>{item.read ? describe(item) : <strong>{describe(item)}</strong>}</span>
                  <time className="muted" dateTime={item.createdAt}>{new Date(item.createdAt).toLocaleDateString("pt-BR")}</time>
                </Link>
              </li>
            ))}
          </ul>
        )}
        {page.nextCursor && <Link className="btn" href={`/notificacoes?cursor=${encodeURIComponent(page.nextCursor)}`}>Mais antigas</Link>}
      </section>
      <section className="section">
        <h2>Preferências</h2>
        <form action={savePreferences} className="card stack">
          {preferences.map(([name, label]) => (
            <label key={name} className="row">
              <input type="checkbox" name={name} defaultChecked={chosen[name]} /> {label}
            </label>
          ))}
          <button className="btn btn-primary">Salvar preferências</button>
          {salvo && <p role="status">Preferências salvas.</p>}
        </form>
      </section>
    </>
  );
}
