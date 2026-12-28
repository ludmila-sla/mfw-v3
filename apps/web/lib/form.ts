import type { Schemas } from "@mfw/contracts";

export type FormState = { message?: string; fields?: Record<string, string>; done?: string };

export const OFFLINE: FormState = { message: "Serviço indisponível. Tente novamente em instantes." };

export function failure(error: Schemas["Error"], conflict = error.message): FormState {
  if (error.fields) return { fields: error.fields };
  if (error.code === "conflict") return { message: conflict };
  if (error.code === "rate_limited") return { message: "Muitas tentativas. Aguarde alguns minutos." };
  return { message: error.message };
}

export const text = (form: FormData, name: string) => String(form.get(name) ?? "").trim();
