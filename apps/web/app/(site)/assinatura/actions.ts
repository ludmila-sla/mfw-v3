"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { financial } from "@/lib/session";

export async function subscribe() {
  let url: string | undefined;
  try {
    url = (await (await financial()).POST("/subscription")).data?.checkoutUrl;
  } catch {
    url = undefined;
  }
  redirect(url?.startsWith("https://") ? url : "/assinatura?erro=1");
}

export async function cancelSubscription() {
  let done = false;
  try {
    done = (await (await financial()).DELETE("/subscription")).response.ok;
  } catch {
    done = false;
  }
  if (!done) redirect("/assinatura?erro=1");
  revalidatePath("/assinatura");
  redirect("/assinatura");
}
