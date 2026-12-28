"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import type { Schemas } from "@mfw/contracts";
import { text } from "@/lib/form";
import { core } from "@/lib/session";

type Client = Awaited<ReturnType<typeof core>>;

async function attempt(run: (client: Client) => Promise<{ response: Response }>) {
  try {
    return (await run(await core())).response.ok;
  } catch {
    return false;
  }
}

async function submit(run: (client: Client) => Promise<{ response: Response }>) {
  if (!(await attempt(run))) redirect("/biblioteca?erro=1");
  revalidatePath("/biblioteca");
}

export async function saveProgress(slug: string, body: Schemas["ProgressInput"]) {
  return attempt((client) => client.PUT("/me/progress/{slug}", { params: { path: { slug } }, body }));
}

export async function setFavorite(slug: string, active: boolean) {
  const params = { path: { slug } };
  return attempt((client) =>
    active ? client.PUT("/me/favorites/{slug}", { params }) : client.DELETE("/me/favorites/{slug}", { params }),
  );
}

export async function setBookmark(slug: string, chapterId: string, blockId: string, active: boolean) {
  const params = { path: { slug, chapterId, blockId } };
  return attempt((client) =>
    active
      ? client.PUT("/me/bookmarks/{slug}/{chapterId}/{blockId}", { params })
      : client.DELETE("/me/bookmarks/{slug}/{chapterId}/{blockId}", { params }),
  );
}

export async function addToList(listId: string, slug: string) {
  return attempt((client) => client.PUT("/me/lists/{listId}/books/{slug}", { params: { path: { listId, slug } } }));
}

const listInput = (form: FormData) => ({ name: text(form, "name"), public: form.get("public") === "on" });

export async function createList(form: FormData) {
  await submit((client) => client.POST("/me/lists", { body: listInput(form) }));
}

export async function updateList(form: FormData) {
  const listId = text(form, "listId");
  await submit((client) => client.PUT("/me/lists/{listId}", { params: { path: { listId } }, body: listInput(form) }));
}

export async function deleteList(form: FormData) {
  const listId = text(form, "listId");
  await submit((client) => client.DELETE("/me/lists/{listId}", { params: { path: { listId } } }));
}

export async function removeFromList(form: FormData) {
  const listId = text(form, "listId");
  const slug = text(form, "slug");
  await submit((client) => client.DELETE("/me/lists/{listId}/books/{slug}", { params: { path: { listId, slug } } }));
  revalidatePath(`/lista/${listId}`);
}

export async function startReading(slug: string, chapterId: string) {
  try {
    return (await (await core()).POST("/me/reading/sessions", { body: { slug, chapterId } })).data;
  } catch {
    return undefined;
  }
}

export async function sendHeartbeat(body: Schemas["ReadingBeat"]) {
  try {
    return (await (await core()).POST("/me/reading/heartbeats", { body })).response.status;
  } catch {
    return 0;
  }
}
