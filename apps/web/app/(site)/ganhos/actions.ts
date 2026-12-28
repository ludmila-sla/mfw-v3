"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { text } from "@/lib/form";
import { cents } from "@/lib/money";
import { financial } from "@/lib/session";

export async function withdraw(form: FormData) {
  const amountCents = cents(text(form, "amount"));
  if (!amountCents) redirect("/ganhos?erro=400");
  let status = 0;
  try {
    const body = { requestId: text(form, "requestId"), amountCents, pixKey: text(form, "pixKey") };
    status = (await (await financial()).POST("/withdrawals", { body })).response.status;
  } catch {
    status = 0;
  }
  if (status !== 201) redirect(`/ganhos?erro=${status}`);
  revalidatePath("/ganhos");
  redirect("/ganhos?feito=1");
}
