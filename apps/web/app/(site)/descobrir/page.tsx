import type { Metadata } from "next";
import { AdSlot } from "@/components/AdSlot";
import { Catalog } from "@/components/Catalog";
import { adFor } from "@/lib/ads";
import { searchBooks } from "@/lib/books";

export const metadata: Metadata = { title: "Descobrir" };

type Props = { searchParams: Promise<Record<string, string | string[] | undefined>> };

const single = (value: string | string[] | undefined, max: number) =>
  typeof value === "string" && value.trim() ? value.trim().slice(0, max) : undefined;

export default async function DiscoverPage({ searchParams }: Props) {
  const params = await searchParams;
  const query = { q: single(params.q, 100), category: single(params.categoria, 50), cursor: single(params.cursor, 200) };
  const [result, ad] = await Promise.all([searchBooks(query), adFor({ placement: "search" })]);

  return (
    <section className="section">
      <h1>Descobrir</h1>
      {result ? <Catalog {...result} q={query.q} category={query.category} /> : <div className="empty">Catálogo indisponível. Tente novamente em instantes.</div>}
      {ad && result && <AdSlot {...ad} />}
    </section>
  );
}
