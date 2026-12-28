import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { BookCard } from "@/components/BookCover";
import { core } from "@/lib/session";

export const metadata: Metadata = { title: "Lista de leitura" };

type Props = { params: Promise<{ id: string }> };

export default async function ListPage({ params }: Props) {
  const { data, response } = await (await core()).GET("/lists/{listId}", {
    params: { path: { listId: (await params).id } },
  });
  if (response.status === 404) notFound();
  if (!data) throw new Error("core");

  return (
    <section className="section">
      <h1>{data.name}</h1>
      <p className="muted">
        Lista {data.public ? "pública" : "privada"} de <Link className="link" href={`/perfil/${data.owner.username}`}>{data.owner.name}</Link>
      </p>
      {data.books.length ? (
        <div className="grid">{data.books.map((book) => <BookCard key={book.slug} book={book} />)}</div>
      ) : (
        <div className="empty">Nenhuma obra nesta lista.</div>
      )}
    </section>
  );
}
