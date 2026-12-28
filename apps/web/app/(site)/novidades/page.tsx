import type { Metadata } from "next";
import Link from "next/link";
import { redirect } from "next/navigation";
import { feed } from "@/lib/activity";
import { isMember } from "@/lib/library";

export const metadata: Metadata = { title: "Novidades" };

type Props = { searchParams: Promise<{ cursor?: string }> };

export default async function NewsPage({ searchParams }: Props) {
  if (!(await isMember())) redirect("/entrar");
  const page = await feed((await searchParams).cursor);

  return (
    <section className="section stack">
      <h1>Novidades</h1>
      <Link className="btn btn-small" href="/notificacoes">Notificações</Link>
      {page.items.length === 0 ? (
        <p className="muted">Siga autores para acompanhar o que eles publicam.</p>
      ) : (
        <ul className="toc card">
          {page.items.map(({ type, createdAt, book, chapter }) => (
            <li key={`${type}-${book.slug}-${chapter?.id ?? ""}`}>
              <Link href={chapter ? `/ler/${book.slug}/${chapter.id}` : `/livro/${book.slug}`}>
                <span>{book.author.name} publicou {chapter ? `"${chapter.title}" em ${book.title}` : book.title}</span>
                <time className="muted" dateTime={createdAt}>{new Date(createdAt).toLocaleDateString("pt-BR")}</time>
              </Link>
            </li>
          ))}
        </ul>
      )}
      {page.nextCursor && <Link className="btn" href={`/novidades?cursor=${encodeURIComponent(page.nextCursor)}`}>Mais antigas</Link>}
    </section>
  );
}
