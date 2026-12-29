"use server";

import { revalidatePath } from "next/cache";
import { failure, OFFLINE, text, type FormState } from "@/lib/form";
import { core } from "@/lib/session";
import { uploadImage } from "@/lib/upload";

export async function saveProfile(_state: FormState, form: FormData): Promise<FormState> {
  try {
    const { error } = await (await core()).PUT("/authors/{username}/profile", {
      params: { path: { username: text(form, "username") } },
      body: { name: text(form, "name"), bio: text(form, "bio") },
    });
    if (error) return failure(error);
  } catch {
    return OFFLINE;
  }
  revalidatePath("/conta");
  return { done: "Perfil salvo." };
}

export async function saveAvatar(_state: FormState, form: FormData): Promise<FormState> {
  const file = form.get("file");
  if (!(file instanceof File) || !file.size) return { message: "Escolha uma imagem." };
  try {
    const { uploadId, error } = await uploadImage("avatar", file);
    if (!uploadId) return { message: Object.values(error?.fields ?? {})[0] ?? error?.message };
    const reply = await (await core()).PUT("/me/avatar", { body: { uploadId } });
    if (reply.error) return { message: Object.values(reply.error.fields ?? {})[0] ?? reply.error.message };
  } catch {
    return OFFLINE;
  }
  revalidatePath("/conta");
  return { done: "Foto atualizada." };
}

export async function removeAvatar(): Promise<void> {
  await (await core()).DELETE("/me/avatar");
  revalidatePath("/conta");
}

export async function saveAdultContent(form: FormData): Promise<void> {
  await (await core()).PUT("/me/adult-content", { body: { enabled: form.has("enabled") } });
  revalidatePath("/conta");
}

export async function requestDeletion(_state: FormState, form: FormData): Promise<FormState> {
  if (!form.has("confirm")) return { message: "Marque a confirmação para excluir a conta." };
  try {
    const { error } = await (await core()).POST("/me/deletion");
    if (error) return failure(error);
  } catch {
    return OFFLINE;
  }
  revalidatePath("/conta");
  return {};
}

export async function cancelDeletion(): Promise<FormState> {
  try {
    const { error } = await (await core()).DELETE("/me/deletion");
    if (error) return failure(error, "Não foi possível cancelar: o prazo já terminou.");
  } catch {
    return OFFLINE;
  }
  revalidatePath("/conta");
  return {};
}
