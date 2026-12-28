import type { Metadata } from "next";
import Link from "next/link";
import { notFound } from "next/navigation";
import { BookCover } from "@/components/BookCover";
import { FavoriteButton } from "@/components/FavoriteButton";
import { ListPicker } from "@/components/ListPicker";
import { ownRating } from "@/lib/activity";
import { getBook } from "@/lib/books";
import { bookState, isMember } from "@/lib/library";
import { rate } from "./actions";

type Props = { params: Promise<{ slug: string }>; searchParams: Promise<{ erro?: string }> };

export async function generateMetadata({ params }: Pick<Props, "params">): Promise<Metadata> {
  return { title: (await getBook((await params).slug)).book?.title };
}

export default async function BookPage({ params, searchParams }: Props) {
  const { book, status } = await getBook((await params).slug);
  if (status === 403)
    return (
      <section className="section">
        <h1>Conteúdo 18+</h1>
        <p>Esta obra é restrita a maiores de 18 anos que ativaram o conteúdo adulto.</p>
        <Link className="link" href="/conta">Preferências da conta</Link>
      </section>
    );
  if (!book) notFound();
  const first = book.chapters[0];
  const member = await isMember();
  const [state, stars] = member ? await Promise.all([bookState(book.slug), ownRating(book.slug)]) : [undefined, null];
  const { erro } = await searchParams;

  return (
    <>
      <section className="book-top">
        <BookCover book={book} />
        <div className="stack">
          <h1>{book.title}</h1>
          <p>por <Link className="link" href={`/perfil/${book.author.username}`}>{book.author.name}</Link></p>
          <div className="row">
            <span className="chip">{book.category}</span>
            {book.tags.map((tag) => <span key={tag} className="chip">{tag}</span>)}
            <span className={book.age === "18+" ? "chip chip-warn" : "chip"}>{book.age}</span>
          </div>
          {book.warnings.length > 0 && (
            <div className="card" role="note"><strong>Avisos de conteúdo:</strong> {book.warnings.join(", ")}</div>
          )}
          <p>{book.synopsis}</p>
          <div className="row">
            {first && <Link className="btn btn-primary" href={`/ler/${book.slug}/${first.id}`}>Ler agora</Link>}
            <FavoriteButton slug={book.slug} saved={state?.favorite} />
            {state && <ListPicker slug={book.slug} lists={state.lists} />}
            <span className="muted">{book.rating ? `${book.rating.toFixed(1)} de 5` : "Sem avaliações"}</span>
          </div>
          {member && (
            <form action={rate} className="row" aria-label="Sua avaliação">
              <input type="hidden" name="slug" value={book.slug} />
              <span>Sua nota:</span>
              {[1, 2, 3, 4, 5].map((value) => (
                <button key={value} className="btn btn-small" name="stars" value={value} aria-pressed={stars === value} aria-label={`Dar nota ${value}`}>
                  {stars !== null && value <= stars ? "★" : "☆"}
                </button>
              ))}
              {stars !== null && <button className="btn btn-small" name="stars" value="0">Remover nota</button>}
            </form>
          )}
          {member && <Link className="link" href={`/denunciar?tipo=book&alvo=${book.slug}`}>Denunciar obra</Link>}
          {erro && <p role="alert">Não foi possível salvar a nota.</p>}
        </div>
      </section>
      <section className="section">
        <h2>Capítulos</h2>
        <ol className="toc card">
          {book.chapters.map((chapter, index) => (
            <li key={chapter.id}>
              <Link href={`/ler/${book.slug}/${chapter.id}`}>
                <span>{index + 1}. {chapter.title}</span>
                <span className="muted">{chapter.minutes} min</span>
              </Link>
            </li>
          ))}
        </ol>
      </section>
    </>
  );
}
