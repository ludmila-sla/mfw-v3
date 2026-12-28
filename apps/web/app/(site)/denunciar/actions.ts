"use server";

import type { Schemas } from "@mfw/contracts";
import { failure, OFFLINE, text, type FormState } from "@/lib/form";
import { core } from "@/lib/session";
import { uploadImage } from "@/lib/upload";

export async function sendReport(_state: FormState, form: FormData): Promise<FormState> {
  const file = form.get("file");
  const details = text(form, "details");
  try {
    let attachments: string[] = [];
    if (file instanceof File && file.size) {
      const { uploadId, error } = await uploadImage("evidence", file);
      if (!uploadId) return { message: Object.values(error?.fields ?? {})[0] ?? error?.message };
      attachments = [uploadId];
    }
    const { data, error } = await (await core()).POST("/reports", {
      body: {
        targetType: text(form, "targetType") as Schemas["ReportInput"]["targetType"],
        targetId: text(form, "targetId"),
        reason: text(form, "reason") as Schemas["ReportInput"]["reason"],
        details,
        attachments,
      },
    });
    if (!data) {
      const state = failure(error, "Você já denunciou este conteúdo.");
      return { message: state.message ?? Object.values(state.fields ?? {})[0] };
    }
  } catch {
    return OFFLINE;
  }
  return { done: "Denúncia recebida. A análise é feita em até 5 dias." };
}
