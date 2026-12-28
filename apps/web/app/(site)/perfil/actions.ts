"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { text } from "@/lib/form";
import { core } from "@/lib/session";

type Client = Awaited<ReturnType<typeof core>>;

async function change(form: FormData, run: (client: Client, params: { path: { username: string } }) => Promise<{ response: Response }>) {
  const username = text(form, "username");
  let done = false;
  try {
    done = (await run(await core(), { path: { username } })).response.ok;
  } catch {
    done = false;
  }
  if (!done) redirect(`/perfil/${encodeURIComponent(username)}?erro=1`);
  revalidatePath(`/perfil/${username}`);
  revalidatePath("/conta");
}

export async function follow(form: FormData) {
  await change(form, (client, params) => client.PUT("/me/following/{username}", { params }));
}

export async function unfollow(form: FormData) {
  await change(form, (client, params) => client.DELETE("/me/following/{username}", { params }));
}

export async function block(form: FormData) {
  await change(form, (client, params) => client.PUT("/me/blocks/{username}", { params }));
}

export async function unblock(form: FormData) {
  await change(form, (client, params) => client.DELETE("/me/blocks/{username}", { params }));
}
