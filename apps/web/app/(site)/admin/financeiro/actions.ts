"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { text } from "@/lib/form";
import { cents } from "@/lib/money";
import { financial } from "@/lib/session";

type Client = Awaited<ReturnType<typeof financial>>;

async function send(run: (client: Client) => Promise<{ response: Response }>) {
  let status = 0;
  try {
    status = (await run(await financial())).response.status;
  } catch {
    status = 0;
  }
  if (status < 200 || status >= 300) redirect(`/admin/financeiro?erro=${status}`);
  revalidatePath("/admin/financeiro");
  redirect("/admin/financeiro?feito=1");
}

export async function closePeriod(form: FormData) {
  const adRevenueCents = cents(text(form, "adRevenue"));
  if (adRevenueCents === undefined) redirect("/admin/financeiro?erro=400");
  const params = { path: { month: text(form, "month") } };
  await send((client) => client.POST("/admin/periods/{month}/close", { params, body: { adRevenueCents } }));
}

export async function releasePeriod(form: FormData) {
  const params = { path: { month: text(form, "month") } };
  await send((client) => client.POST("/admin/periods/{month}/release", { params }));
}
