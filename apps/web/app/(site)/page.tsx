import Link from "next/link";
import { Avatar } from "@/components/Avatar";
import { BookCard } from "@/components/BookCover";
import { ReadingNow } from "@/components/ReadingNow";
import { listBooks } from "@/lib/books";
import { isMember, readingNow } from "@/lib/library";
import { suggestedAuthors } from "@/lib/social";

export default async function Home() {
  const { books, unavailable } = await listBooks();
  const reading = (await isMember()) ? await readingNow() : [];
  const authors = await suggestedAuthors();

  return (
    <>
      <section className="hero">
        <div>
          <h1>Histórias que <em>acendem</em> a noite.</h1>
          <p className="muted">Publique sem exclusividade, acompanhe autores independentes e leia do seu jeito.</p>
          <div className="row">
            <Link className="btn btn-primary" href="/descobrir">Começar a ler</Link>
            <Link className="btn" href="/estudio">Quero escrever</Link>
          </div>
        </div>
        <div className="hero-logo">
          <img src="/brand/logo.png" alt="Logo do MFW: um livro aberto em neon roxo" width={680} height={680} />
        </div>
      </section>

      <ReadingNow items={reading} />

      <section className="section">
        <div className="section-head">
          <h2>Recém-publicadas</h2>
          <Link className="link" href="/descobrir">Ver catálogo</Link>
        </div>
        {books.length ? (
          <div className="grid">{books.slice(0, 12).map((book) => <BookCard key={book.slug} book={book} />)}</div>
        ) : (
          <div className="empty">{unavailable ? "Catálogo indisponível. Tente novamente em instantes." : "Ainda não há obras publicadas."}</div>
        )}
      </section>

      {authors.length > 0 && (
        <section className="section">
          <h2>Autores para seguir</h2>
          <div className="row">
            {authors.map((author) => (
              <Link key={author.username} className="card row" href={`/perfil/${author.username}`}>
                <Avatar name={author.name} src={author.avatarUrl} />
                <span>{author.name}</span>
              </Link>
            ))}
          </div>
        </section>
      )}
    </>
  );
}
