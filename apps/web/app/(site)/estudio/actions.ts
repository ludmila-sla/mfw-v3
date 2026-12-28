"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import type { Schemas } from "@mfw/contracts";
import { failure, OFFLINE, text, type FormState } from "@/lib/form";
import { core } from "@/lib/session";
import { uploadImage } from "@/lib/upload";

export type ChapterReply = { chapter?: Schemas["DraftChapter"]; message?: string };

const STALE = "Este conteúdo mudou em outra sessão. Recarregue a página antes de salvar.";

const list = (form: FormData, name: string) =>
  text(form, name).split(",").map((item) => item.trim()).filter(Boolean);

const describe = (error: Schemas["Error"]) =>
  error.code === "conflict" ? STALE : (Object.values(error.fields ?? {})[0] ?? error.message);

const metadata = (form: FormData) => ({
  title: text(form, "title"),
  synopsis: text(form, "synopsis"),
  category: text(form, "category"),
  tags: list(form, "tags"),
  age: text(form, "age") as Schemas["AgeRating"],
  warnings: list(form, "warnings"),
});

export async function createBook(_state: FormState, form: FormData): Promise<FormState> {
  let slug: string;
  try {
    const { data, error } = await (await core()).POST("/me/books", { body: metadata(form) });
    if (!data) return failure(error!);
    slug = data.slug;
  } catch {
    return OFFLINE;
  }
  redirect(`/estudio/${slug}`);
}

export async function updateBook(_state: FormState, form: FormData): Promise<FormState> {
  const slug = text(form, "slug");
  try {
    const { error } = await (await core()).PUT("/me/books/{slug}", {
      params: { path: { slug } },
      body: { ...metadata(form), version: Number(text(form, "version")) },
    });
    if (error) return failure(error, STALE);
  } catch {
    return OFFLINE;
  }
  revalidatePath(`/estudio/${slug}`);
  return { done: "Dados salvos." };
}

export async function saveCover(_state: FormState, form: FormData): Promise<FormState> {
  const slug = text(form, "slug");
  const file = form.get("file");
  if (!(file instanceof File) || !file.size) return { message: "Escolha uma imagem." };
  try {
    const { uploadId, error } = await uploadImage("cover", file);
    if (!uploadId) return { message: describe(error!) };
    const reply = await (await core()).PUT("/me/books/{slug}/cover", { params: { path: { slug } }, body: { uploadId } });
    if (reply.error) return { message: describe(reply.error) };
  } catch {
    return OFFLINE;
  }
  revalidatePath(`/estudio/${slug}`);
  return { done: "Capa atualizada." };
}

export async function publishBook(_state: FormState, form: FormData): Promise<FormState> {
  const slug = text(form, "slug");
  try {
    const { error } = await (await core()).POST("/me/books/{slug}/publish", { params: { path: { slug } } });
    if (error) return { message: describe(error) };
  } catch {
    return OFFLINE;
  }
  revalidatePath(`/estudio/${slug}`);
  return { done: "Obra publicada." };
}

export async function changeState(_state: FormState, form: FormData): Promise<FormState> {
  const slug = text(form, "slug");
  const params = { path: { slug } };
  try {
    const client = await core();
    const intent = text(form, "intent");
    const { error } =
      intent === "archive" ? await client.PUT("/me/books/{slug}/archive", { params })
      : intent === "unarchive" ? await client.DELETE("/me/books/{slug}/archive", { params })
      : intent === "delete" ? await client.PUT("/me/books/{slug}/deletion", { params })
      : await client.DELETE("/me/books/{slug}/deletion", { params });
    if (error) return { message: describe(error) };
  } catch {
    return OFFLINE;
  }
  revalidatePath(`/estudio/${slug}`);
  return {};
}

export async function addChapter(slug: string): Promise<ChapterReply> {
  try {
    const { data, error } = await (await core()).POST("/me/books/{slug}/chapters", {
      params: { path: { slug } },
      body: { title: "Novo capítulo" },
    });
    if (!data) return { message: describe(error!) };
    revalidatePath(`/estudio/${slug}`);
    return { chapter: data };
  } catch {
    return { message: OFFLINE.message };
  }
}

export async function openChapter(slug: string, chapterId: string): Promise<ChapterReply> {
  try {
    const { data, error } = await (await core()).GET("/me/books/{slug}/chapters/{chapterId}", {
      params: { path: { slug, chapterId } },
    });
    return data ? { chapter: data } : { message: describe(error!) };
  } catch {
    return { message: OFFLINE.message };
  }
}

export async function saveChapter(slug: string, chapterId: string, body: Schemas["ChapterInput"], publish: boolean): Promise<ChapterReply> {
  try {
    const client = await core();
    const params = { path: { slug, chapterId } };
    const saved = await client.PUT("/me/books/{slug}/chapters/{chapterId}", { params, body });
    if (!saved.data) return { message: describe(saved.error!) };
    if (!publish) return { chapter: saved.data };
    const published = await client.PUT("/me/books/{slug}/chapters/{chapterId}/publication", { params });
    revalidatePath(`/estudio/${slug}`);
    return published.data ? { chapter: published.data } : { chapter: saved.data, message: describe(published.error!) };
  } catch {
    return { message: OFFLINE.message };
  }
}

export async function deleteChapter(slug: string, chapterId: string): Promise<{ message?: string }> {
  try {
    const { error } = await (await core()).DELETE("/me/books/{slug}/chapters/{chapterId}", {
      params: { path: { slug, chapterId } },
    });
    if (error) return { message: describe(error) };
    revalidatePath(`/estudio/${slug}`);
    return {};
  } catch {
    return { message: OFFLINE.message };
  }
}

export async function orderChapters(slug: string, chapterIds: string[]): Promise<{ message?: string }> {
  try {
    const client = await core();
    const params = { path: { slug } };
    const current = await client.GET("/me/books/{slug}", { params });
    if (!current.data) return { message: describe(current.error!) };
    const { error } = await client.PUT("/me/books/{slug}/order", { params, body: { chapterIds, version: current.data.version } });
    if (error) return { message: describe(error) };
    revalidatePath(`/estudio/${slug}`);
    return {};
  } catch {
    return { message: OFFLINE.message };
  }
}
