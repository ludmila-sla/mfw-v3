import type { Schemas } from "@mfw/contracts";
import { core, currentAccount } from "./session";

export async function isMember() {
  return (await currentAccount()).account?.status === "active";
}

export async function readingNow(): Promise<Schemas["Progress"][]> {
  const { data } = await (await core()).GET("/me/progress", { params: { query: { limit: 12 } } });
  return data?.items ?? [];
}

export async function library() {
  const client = await core();
  const [reading, favorites, history, lists] = await Promise.all([
    readingNow(),
    client.GET("/me/favorites", { params: { query: { limit: 100 } } }),
    client.GET("/me/history", { params: { query: { limit: 50 } } }),
    client.GET("/me/lists", { params: { query: { limit: 50 } } }),
  ]);
  if (!favorites.data || !history.data || !lists.data) throw new Error("core");
  return { reading, favorites: favorites.data.items, history: history.data.items, lists: lists.data.items };
}

export async function bookState(slug: string) {
  const client = await core();
  const [favorite, lists] = await Promise.all([
    client.GET("/me/favorites/{slug}", { params: { path: { slug } } }),
    client.GET("/me/lists", { params: { query: { limit: 50 } } }),
  ]);
  return {
    favorite: favorite.data?.favorite ?? false,
    lists: (lists.data?.items ?? []).map(({ id, name }) => ({ id, name })),
  };
}

export async function readerState(slug: string) {
  const client = await core();
  const [position, marks] = await Promise.all([
    client.GET("/me/progress/{slug}", { params: { path: { slug } } }),
    client.GET("/me/bookmarks/{slug}", { params: { path: { slug }, query: { limit: 100 } } }),
  ]);
  return {
    position: position.data && { chapterId: position.data.chapterId, blockId: position.data.blockId, readAt: Date.parse(position.data.readAt) },
    marks: (marks.data?.items ?? []).map(({ chapterId, blockId }) => ({ chapterId, blockId })),
  };
}
