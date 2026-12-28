"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { text } from "@/lib/form";
import { core } from "@/lib/session";

export async function rate(form: FormData) {
  const slug = text(form, "slug");
  const stars = Number(text(form, "stars"));
  const params = { path: { slug } };
  let done = false;
  try {
    const client = await core();
    const request = stars
      ? client.PUT("/me/ratings/{slug}", { params, body: { stars } })
      : client.DELETE("/me/ratings/{slug}", { params });
    done = (await request).response.ok;
  } catch {
    done = false;
  }
  if (!done) redirect(`/livro/${encodeURIComponent(slug)}?erro=1`);
  revalidatePath(`/livro/${slug}`);
}
