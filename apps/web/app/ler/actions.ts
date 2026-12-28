"use server";

import type { Schemas } from "@mfw/contracts";
import { core } from "@/lib/session";

export async function loadComments(slug: string, chapterId: string, block?: string, cursor?: string) {
  try {
    const client = await core();
    const { data } = await client.GET("/books/{slug}/chapters/{chapterId}/comments", {
      params: { path: { slug, chapterId }, query: { block, cursor } },
    });
    return data;
  } catch {
    return undefined;
  }
}

export async function postComment(slug: string, chapterId: string, body: Schemas["CommentInput"]) {
  try {
    const client = await core();
    const { response } = await client.POST("/books/{slug}/chapters/{chapterId}/comments", {
      params: { path: { slug, chapterId } },
      body,
    });
    return response.status;
  } catch {
    return 503;
  }
}

export async function deleteComment(commentId: string) {
  try {
    return (await (await core()).DELETE("/comments/{commentId}", { params: { path: { commentId } } })).response.ok;
  } catch {
    return false;
  }
}

export async function setLike(commentId: string, active: boolean) {
  const params = { path: { commentId } };
  try {
    const client = await core();
    const result = active
      ? await client.PUT("/comments/{commentId}/like", { params })
      : await client.DELETE("/comments/{commentId}/like", { params });
    return result.response.ok;
  } catch {
    return false;
  }
}
