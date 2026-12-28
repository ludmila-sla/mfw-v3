"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { core } from "@/lib/session";

export async function sendStatement(form: FormData) {
  const params = { path: { case: String(form.get("case")) } };
  const body = { text: String(form.get("text") ?? "").trim() };
  let done = false;
  try {
    const client = await core();
    const { response } = form.get("kind") === "appeal"
      ? await client.POST("/me/cases/{case}/appeal", { params, body })
      : await client.POST("/me/cases/{case}/response", { params, body });
    done = response.ok;
  } catch {
    done = false;
  }
  if (!done) redirect("/processos?erro=1");
  revalidatePath("/processos");
  redirect("/processos?feito=1");
}
