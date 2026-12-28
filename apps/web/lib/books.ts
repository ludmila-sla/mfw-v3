import { cache } from "react";
import type { Schemas } from "@mfw/contracts";
import { core } from "./session";

export async function listBooks(author?: string): Promise<{ books: Schemas["BookSummary"][]; unavailable?: boolean }> {
  try {
    const { data } = await (await core()).GET("/books", { params: { query: { author, limit: 100 } } });
    return data ? { books: data.items } : { books: [], unavailable: true };
  } catch {
    return { books: [], unavailable: true };
  }
}

export async function searchBooks(query: { q?: string; category?: string; cursor?: string }) {
  try {
    const client = await core();
    const [page, categories] = await Promise.all([
      client.GET("/books", { params: { query: { ...query, limit: 24 } } }),
      client.GET("/categories"),
    ]);
    if (!page.data) return undefined;
    return { books: page.data.items, nextCursor: page.data.nextCursor, categories: categories.data?.items ?? [] };
  } catch {
    return undefined;
  }
}

export const getBook = cache(async (slug: string) => {
  const { data, response } = await (await core()).GET("/books/{slug}", { params: { path: { slug } } });
  if (!data && response.status !== 403 && response.status !== 404) throw new Error("core");
  return { book: data, status: response.status };
});
