import type { Schemas } from "@mfw/contracts";
import { core } from "./session";

export async function suggestedAuthors(): Promise<Schemas["Author"][]> {
  try {
    return (await (await core()).GET("/authors")).data?.items ?? [];
  } catch {
    return [];
  }
}

export async function relationWith(username: string) {
  return (await (await core()).GET("/me/relations/{username}", { params: { path: { username } } })).data;
}

export async function blockedAccounts(): Promise<Schemas["Author"][]> {
  const { data } = await (await core()).GET("/me/blocks");
  if (!data) throw new Error("core");
  return data.items;
}
