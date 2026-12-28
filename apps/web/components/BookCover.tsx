import Link from "next/link";
import type { Schemas } from "@mfw/contracts";
import { coverColors } from "@/lib/covers";

export function BookCover({ book }: { book: Schemas["BookSummary"] }) {
  const [from, to] = coverColors(book.slug);
  if (book.coverUrl)
    return (
      <div className="cover" style={{ padding: 0 }} aria-hidden="true">
        <img src={book.coverUrl} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
      </div>
    );
  return (
    <div className="cover" style={{ background: `linear-gradient(160deg, ${from}, ${to})` }} aria-hidden="true">
      <span>{book.category}</span>
      <strong>{book.title}</strong>
      <span>{book.author.name}</span>
    </div>
  );
}

export function BookCard({ book }: { book: Schemas["BookSummary"] }) {
  return (
    <Link href={`/livro/${book.slug}`} className="book-card">
      <BookCover book={book} />
      <h3>{book.title}</h3>
      <div className="muted">{book.author.name}</div>
      <div className="muted">{book.rating ? `${book.rating.toFixed(1)} de 5` : "Sem avaliações"} · {book.age}</div>
    </Link>
  );
}
