"use server";

import { cookies } from "next/headers";
import { revalidatePath } from "next/cache";
import type { Schemas } from "@mfw/contracts";
import { core, SESSION_COOKIE } from "@/lib/session";

export type FormState = { message?: string; fields?: Record<string, string>; sent?: boolean; phone?: string };

const OFFLINE: FormState = { message: "Serviço indisponível. Tente novamente em instantes." };

function failure(error: Schemas["Error"], conflict: string): FormState {
  if (error.fields) return { fields: error.fields };
  if (error.code === "conflict") return { message: conflict };
  if (error.code === "rate_limited") return { message: "Muitas tentativas. Aguarde alguns minutos." };
  return { message: error.message };
}

const text = (form: FormData, name: string) => String(form.get(name) ?? "").trim();

export async function login(idToken: string): Promise<FormState> {
  try {
    const { data, error } = await (await core()).POST("/auth/google", { body: { idToken } });
    if (!data) return failure(error, error.message);
    (await cookies()).set(SESSION_COOKIE, data.token, {
      httpOnly: true,
      sameSite: "lax",
      secure: process.env.NODE_ENV === "production",
      path: "/",
      maxAge: data.expiresIn,
    });
  } catch {
    return OFFLINE;
  }
  revalidatePath("/entrar");
  return {};
}

export async function sendCode(state: FormState, form: FormData): Promise<FormState> {
  const phone = text(form, "phone").replace(/[\s()-]/g, "");
  try {
    const { error } = await (await core()).POST("/me/phone", { body: { phone } });
    if (error) return { ...failure(error, "Sua conta já tem um celular verificado."), phone, sent: state.sent };
    return { sent: true, phone };
  } catch {
    return { ...OFFLINE, phone, sent: state.sent };
  }
}

export async function verifyCode(_state: FormState, form: FormData): Promise<FormState> {
  try {
    const { error } = await (await core()).POST("/me/phone/verify", { body: { code: text(form, "code") } });
    if (error) return failure(error, "Este celular já está em uso por outra conta.");
  } catch {
    return OFFLINE;
  }
  revalidatePath("/entrar");
  return {};
}

export async function register(_state: FormState, form: FormData): Promise<FormState> {
  const body = { username: text(form, "username"), name: text(form, "name"), birthDate: text(form, "birthDate") };
  try {
    const { error } = await (await core()).POST("/me/registration", { body });
    if (error) return failure(error, "Este nome de usuário já está em uso.");
  } catch {
    return OFFLINE;
  }
  revalidatePath("/entrar");
  return {};
}

export async function logout(): Promise<void> {
  try {
    await (await core()).DELETE("/auth/session");
  } finally {
    (await cookies()).delete(SESSION_COOKIE);
    revalidatePath("/entrar");
  }
}
