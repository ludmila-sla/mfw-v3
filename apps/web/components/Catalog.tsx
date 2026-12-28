"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef } from "react";
import { BookCard } from "@/components/BookCover";
import type { Schemas } from "@mfw/contracts";

type Props = {
  books: Schemas["BookSummary"][];
  categories: string[];
  nextCursor: string | null;
  q?: string;
  category?: string;
};

const target = (q?: string, categoria?: string, cursor?: string) => ({
  pathname: "/descobrir",
  query: { ...(q && { q }), ...(categoria && { categoria }), ...(cursor && { cursor }) },
});

export function Catalog({ books, categories, nextCursor, q, category }: Props) {
  const router = useRouter();
  const timer = useRef(0);
  const count = books.length === 1 ? "1 obra" : `${books.length} obras`;

  useEffect(() => () => window.clearTimeout(timer.current), []);

  const search = (value: string) => {
    window.clearTimeout(timer.current);
    timer.current = window.setTimeout(() => {
      const query = new URLSearchParams({ ...(value.trim() && { q: value.trim() }), ...(category && { categoria: category }) });
      router.replace(`/descobrir?${query}`, { scroll: false });
    }, 300);
  };

  return (
    <div className="stack">
      <form className="row" action="/descobrir" role="search">
        <input className="input" type="search" name="q" maxLength={100} aria-label="Buscar livros" placeholder="Buscar por título, autor ou tag" defaultValue={q} onChange={(e) => search(e.target.value)} />
        {category && <input type="hidden" name="categoria" value={category} />}
        <button className="btn btn-primary">Buscar</button>
      </form>
      <nav className="row" aria-label="Categorias">
        {[undefined, ...categories].map((name) => (
          <Link key={name ?? "todas"} className="chip" aria-current={category === name ? "page" : undefined} href={target(q, name)}>
            {name ?? "Todas"}
          </Link>
        ))}
      </nav>
      <p className="muted" role="status">{nextCursor ? `Mais de ${count}` : count}</p>
      {books.length ? (
        <div className="grid">{books.map((book) => <BookCard key={book.slug} book={book} />)}</div>
      ) : (
        <div className="empty">Nenhuma obra encontrada. Tente outro termo.</div>
      )}
      {nextCursor && <Link className="btn" href={target(q, category, nextCursor)}>Mais resultados</Link>}
    </div>
  );
}
