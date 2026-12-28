import type { Metadata } from "next";
import Link from "next/link";
import { BookCover } from "@/components/BookCover";
import { BookForm } from "@/components/BookForms";
import { currentAccount, core } from "@/lib/session";

export const metadata: Metadata = { title: "Estúdio do autor" };

export default async function StudioPage() {
  const { account, unavailable } = await currentAccount();
  if (account?.status !== "active")
    return (
      <section className="section">
        <h1>Estúdio do autor</h1>
        <p>{unavailable ? "Serviço indisponível. Tente novamente em instantes." : "Entre e conclua o cadastro para escrever."}</p>
        <Link className="btn btn-primary" href="/entrar">Entrar</Link>
      </section>
    );
  const client = await core();
  const [{ data: mine }, { data: categories }] = await Promise.all([client.GET("/me/books"), client.GET("/categories")]);
  if (!mine || !categories) throw new Error("core");

  return (
    <section className="section">
      <h1>Estúdio do autor</h1>
      {mine.items.length ? (
        <div className="grid">
          {mine.items.map((book) => (
            <Link key={book.slug} className="book-card" href={`/estudio/${book.slug}`}>
              <BookCover book={book} />
              <h3>{book.title}</h3>
              <div className="muted">{book.chapterCount} capítulos · editar</div>
            </Link>
          ))}
        </div>
      ) : (
        <div className="empty">Você ainda não criou nenhuma obra.</div>
      )}
      <div className="card stack">
        <h2>Nova obra</h2>
        <BookForm categories={categories.items} />
      </div>
    </section>
  );
}
