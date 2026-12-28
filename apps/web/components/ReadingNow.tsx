import Link from "next/link";
import type { Schemas } from "@mfw/contracts";

export function ReadingNow({ items }: { items: Schemas["Progress"][] }) {
  if (!items.length) return null;
  return (
    <section className="section">
      <h2>Continue lendo</h2>
      <ol className="toc card">
        {items.map((item) => (
          <li key={item.book.slug}>
            <Link href={`/ler/${item.book.slug}/${item.chapterId}`}>
              <span>{item.book.title}{item.chapterNumber && `, capítulo ${item.chapterNumber}`}</span>
              <span className="muted">{item.percent}%</span>
            </Link>
          </li>
        ))}
      </ol>
    </section>
  );
}
