import type { Metadata } from "next";
import { Library } from "@/components/Library";
import { Shelf } from "@/components/Shelf";
import { listBooks } from "@/lib/books";
import { isMember } from "@/lib/library";

export const metadata: Metadata = { title: "Biblioteca" };

type Props = { searchParams: Promise<{ erro?: string }> };

export default async function LibraryPage({ searchParams }: Props) {
  const member = await isMember();

  return (
    <>
      <section className="section">
        <h1>Biblioteca</h1>
        {(await searchParams).erro && <p role="alert">Não foi possível salvar. Tente novamente.</p>}
      </section>
      {member ? <Library /> : <Shelf catalog={(await listBooks()).books} />}
    </>
  );
}
