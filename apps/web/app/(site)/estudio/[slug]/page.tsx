import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { BookForm, CoverForm, PublishForm, StateForm } from "@/components/BookForms";
import { Editor } from "@/components/Editor";
import { core, currentAccount } from "@/lib/session";

type Props = { params: Promise<{ slug: string }> };

export const metadata: Metadata = { title: "Editar obra" };

const duration = (seconds: number) =>
  seconds < 3600 ? `${Math.floor(seconds / 60)} min` : `${Math.floor(seconds / 3600)} h ${Math.floor((seconds % 3600) / 60)} min`;

export default async function EditBookPage({ params }: Props) {
  const { slug } = await params;
  if ((await currentAccount()).account?.status !== "active") redirect("/estudio");
  const client = await core();
  const { data: book, response } = await client.GET("/me/books/{slug}", { params: { path: { slug } } });
  if (response.status === 403 || response.status === 404) notFound();
  const { data: categories } = await client.GET("/categories");
  if (!book || !categories) throw new Error("core");
  const { data: stats } = await client.GET("/me/books/{slug}/stats", { params: { path: { slug } } });
  const first = book.chapters[0];
  const initial = first
    ? (await client.GET("/me/books/{slug}/chapters/{chapterId}", { params: { path: { slug, chapterId: first.id } } })).data
    : undefined;

  return (
    <section className="section stack">
      <h1>{book.title}</h1>
      {book.state === "blocked" ? (
        <p role="alert">Obra bloqueada pela moderação. Ela não aparece para leitores.</p>
      ) : (
        <StateForm slug={slug} state={book.state} deleteAt={book.deleteAt} />
      )}
      {book.state !== "deleted" && (
        <>
          {book.state !== "archived" && book.state !== "blocked" && <PublishForm slug={slug} published={book.state === "published"} />}
          <Editor key={slug} slug={slug} chapters={book.chapters} initial={initial} />
          <details className="card">
            <summary>Dados e capa da obra</summary>
            <CoverForm slug={slug} />
            <BookForm categories={categories.items} book={book} />
          </details>
        </>
      )}
      {stats && (
        <details className="card">
          <summary>Estatísticas de leitura</summary>
          {stats.readers === 0 ? (
            <p className="muted">Ainda não há leituras.</p>
          ) : (
            <>
              <p>{stats.readers} {stats.readers === 1 ? "leitor" : "leitores"}, {duration(stats.seconds)} de leitura.</p>
              <ol>
                {stats.chapters.map((chapter) => (
                  <li key={chapter.chapterId}>{chapter.title}: {chapter.readers} {chapter.readers === 1 ? "leitor" : "leitores"}, {duration(chapter.seconds)}</li>
                ))}
              </ol>
            </>
          )}
        </details>
      )}
    </section>
  );
}
