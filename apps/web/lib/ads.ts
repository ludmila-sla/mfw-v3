import { core } from "./session";

export type Ad = { client: string; slot: string };

type Query = { placement: "reader" | "search"; book?: string; chapter?: string };

export async function adFor(query: Query): Promise<Ad | undefined> {
  const client = process.env.MFW_ADSENSE_CLIENT;
  const slot = process.env.MFW_ADSENSE_SLOT;
  if (!client || !slot) return undefined;
  try {
    const { data } = await (await core()).GET("/ads", { params: { query }, signal: AbortSignal.timeout(1500) });
    return data?.show ? { client, slot } : undefined;
  } catch {
    return undefined;
  }
}
