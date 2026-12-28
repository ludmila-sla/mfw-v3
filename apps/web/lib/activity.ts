import type { Schemas } from "@mfw/contracts";
import { core } from "./session";

export async function notifications(cursor?: string): Promise<Schemas["NotificationPage"]> {
  const { data } = await (await core()).GET("/me/notifications", { params: { query: { cursor } } });
  if (!data) throw new Error("core");
  return data;
}

export async function notificationPreferences(): Promise<Schemas["NotificationPreferences"]> {
  const { data } = await (await core()).GET("/me/notification-preferences");
  if (!data) throw new Error("core");
  return data;
}

export async function feed(cursor?: string): Promise<Schemas["FeedPage"]> {
  const { data } = await (await core()).GET("/me/feed", { params: { query: { cursor } } });
  if (!data) throw new Error("core");
  return data;
}

export async function ownRating(slug: string) {
  return (await (await core()).GET("/me/ratings/{slug}", { params: { path: { slug } } })).data?.stars ?? null;
}
