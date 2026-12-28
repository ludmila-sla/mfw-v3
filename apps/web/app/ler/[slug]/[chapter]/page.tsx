import type { Metadata } from "next";
import { notFound, redirect } from "next/navigation";
import { AdSlot } from "@/components/AdSlot";
import { Reader } from "@/components/Reader";
import { adFor } from "@/lib/ads";
import { getBook } from "@/lib/books";
import { isMember, readerState } from "@/lib/library";
import { core } from "@/lib/session";

type Props = { params: Promise<{ slug: string; chapter: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  return { title: (await getBook((await params).slug)).book?.title };
}

export default async function ReadPage({ params }: Props) {
  const { slug, chapter: chapterId } = await params;
  const { book, status } = await getBook(slug);
  if (status === 403) redirect(`/livro/${encodeURIComponent(slug)}`);
  if (!book?.chapters.some((c) => c.id === chapterId)) notFound();
  const { data: chapter, response } = await (await core()).GET("/books/{slug}/chapters/{chapterId}", {
    params: { path: { slug, chapterId } },
  });
  if (response.status === 404) notFound();
  if (!chapter) throw new Error("core");

  const member = (await isMember()) ? await readerState(slug) : undefined;

  const ad = await adFor({ placement: "reader", book: slug, chapter: chapterId });

  return <Reader ad={ad && <AdSlot key={`${slug}/${chapterId}`} {...ad} />} key={`${slug}/${chapterId}`} slug={slug} title={book.title} chapter={chapter} chapters={book.chapters} member={member} />;
}
