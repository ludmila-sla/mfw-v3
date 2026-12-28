"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import type { Schemas } from "@mfw/contracts";
import { core } from "@/lib/session";

type Client = Awaited<ReturnType<typeof core>>;

async function send(run: (client: Client) => Promise<{ response: Response }>) {
  let status = 0;
  try {
    status = (await run(await core())).response.status;
  } catch {
    status = 0;
  }
  if (status < 200 || status >= 300) redirect(`/admin?erro=${status}`);
  revalidatePath("/admin");
  redirect("/admin?feito=1");
}

const text = (form: FormData, name: string) => String(form.get(name) ?? "").trim();

export async function decideReport(form: FormData) {
  const body = {
    decision: text(form, "decision") as Schemas["ReportDecision"]["decision"],
    note: text(form, "note"),
  };
  await send((client) => client.POST("/admin/reports/{report}/decision", { params: { path: { report: text(form, "report") } }, body }));
}

export async function decideCase(form: FormData) {
  const params = { path: { case: text(form, "case") } };
  const rationale = text(form, "rationale");
  await send((client) => {
    if (form.get("kind") === "appeal") {
      const outcome = text(form, "outcome") as Schemas["AppealDecision"]["outcome"];
      return client.POST("/admin/cases/{case}/appeal-decision", { params, body: { outcome, rationale } });
    }
    const outcome = text(form, "outcome") as Schemas["CaseDecision"]["outcome"];
    const measures = form.getAll("measures") as Schemas["CaseDecision"]["measures"];
    return client.POST("/admin/cases/{case}/decision", { params, body: { outcome, rationale, measures } });
  });
}

export async function changeSettings(form: FormData) {
  const value = (name: string) => Number(text(form, name));
  await send((client) =>
    client.PUT("/admin/settings", {
      body: {
        reading_heartbeat_seconds: value("reading_heartbeat_seconds"),
        reading_idle_seconds: value("reading_idle_seconds"),
        reading_daily_limit_seconds: value("reading_daily_limit_seconds"),
        ad_every_chapters: value("ad_every_chapters"),
      },
    }),
  );
}

export async function moderateBook(form: FormData) {
  const params = { path: { slug: text(form, "slug") } };
  const reason = text(form, "reason");
  const intent = text(form, "intent");
  await send((client) => {
    if (intent === "block") return client.PUT("/admin/books/{slug}/block", { params, body: { reason } });
    if (intent === "unblock") return client.DELETE("/admin/books/{slug}/block", { params });
    const age = text(form, "age") as Schemas["AgeRevision"]["age"];
    return client.PUT("/admin/books/{slug}/age", { params, body: { age, reason } });
  });
}

export async function moderateUser(form: FormData) {
  const username = text(form, "username");
  const intent = text(form, "intent");
  const params = { path: { username } };
  await send((client) => {
    if (intent === "suspend") return client.PUT("/admin/users/{username}/suspension", { params, body: { reason: text(form, "reason") } });
    if (intent === "reinstate") return client.DELETE("/admin/users/{username}/suspension", { params });
    const [verb, role] = intent.split(":") as [string, "moderator" | "admin"];
    const path = { username, role };
    return verb === "grant"
      ? client.PUT("/admin/users/{username}/roles/{role}", { params: { path } })
      : client.DELETE("/admin/users/{username}/roles/{role}", { params: { path } });
  });
}

export async function changeCategory(form: FormData) {
  const name = text(form, "name");
  await send((client) =>
    text(form, "intent") === "add"
      ? client.POST("/admin/categories", { body: { name } })
      : client.DELETE("/admin/categories/{name}", { params: { path: { name } } }),
  );
}
