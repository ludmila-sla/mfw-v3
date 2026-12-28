import type { Schemas } from "@mfw/contracts";
import { core } from "./session";

type Kind = "avatar" | "cover" | "evidence";
type Type = "image/jpeg" | "image/png" | "image/webp";

export async function uploadImage(kind: Kind, file: File): Promise<{ uploadId?: string; error?: Schemas["Error"] }> {
  const { data, error } = await (await core()).POST("/me/uploads", {
    body: { kind, contentType: file.type as Type, size: file.size },
  });
  if (!data) return { error };
  const sent = await fetch(data.url, { method: "PUT", headers: data.headers, body: await file.arrayBuffer() });
  if (!sent.ok) throw new Error("upload");
  return { uploadId: data.uploadId };
}
