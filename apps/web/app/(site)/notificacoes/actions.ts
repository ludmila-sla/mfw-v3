"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { core } from "@/lib/session";

type Client = Awaited<ReturnType<typeof core>>;

async function send(run: (client: Client) => Promise<{ response: Response }>, success: string) {
  let done = false;
  try {
    done = (await run(await core())).response.ok;
  } catch {
    done = false;
  }
  if (!done) redirect("/notificacoes?erro=1");
  revalidatePath("/notificacoes");
  redirect(success);
}

export async function readAll() {
  await send((client) => client.POST("/me/notifications/read"), "/notificacoes");
}

export async function savePreferences(form: FormData) {
  const body = {
    followers: form.has("followers"),
    comments: form.has("comments"),
    likes: form.has("likes"),
    chapters: form.has("chapters"),
    books: form.has("books"),
  };
  await send((client) => client.PUT("/me/notification-preferences", { body }), "/notificacoes?salvo=1");
}
