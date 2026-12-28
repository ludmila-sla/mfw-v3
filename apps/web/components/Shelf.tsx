"use client";

import Link from "next/link";
import { useEffect, useState } from "react";
import { BookCard } from "@/components/BookCover";
import type { Schemas } from "@mfw/contracts";
import { FAVORITES_KEY, HISTORY_KEY, parseFavorites, parseHistory, type HistoryEntry } from "@/lib/shelf";
import { readStored } from "@/lib/storage";

export function Shelf({ catalog }: { catalog: Schemas["BookSummary"][] }) {
  const findBook = (slug: string) => catalog.find((book) => book.slug === slug);
  const [favorites, setFavorites] = useState<string[]>([]);
  const [history, setHistory] = useState<HistoryEntry[]>([]);

  useEffect(() => {
    setFavorites(parseFavorites(readStored(FAVORITES_KEY)));
    setHistory(parseHistory(readStored(HISTORY_KEY)));
  }, []);

  const books = favorites.flatMap((slug) => findBook(slug) ?? []);
  const entries = history.flatMap((entry) => {
    const book = findBook(entry.slug);
    return book ? [{ ...entry, title: book.title }] : [];
  });

  return (
    <>
      <section className="section">
        <h2>Favoritos</h2>
        {books.length ? (
          <div className="grid">{books.map((book) => <BookCard key={book.slug} book={book} />)}</div>
        ) : (
          <div className="empty">Nenhum favorito ainda.</div>
        )}
      </section>
      <section className="section">
        <h2>Histórico</h2>
        {entries.length ? (
          <ol className="toc card">
            {entries.map((entry) => (
              <li key={`${entry.slug}/${entry.chapter}`}>
                <Link href={`/ler/${entry.slug}/${entry.chapter}`}>
                  <span>{entry.title}, capítulo {entry.number ?? entry.chapter}</span>
                  <span className="muted">{new Date(entry.at).toLocaleDateString("pt-BR")}</span>
                </Link>
              </li>
            ))}
          </ol>
        ) : (
          <div className="empty">Nenhuma leitura registrada.</div>
        )}
      </section>
    </>
  );
}
