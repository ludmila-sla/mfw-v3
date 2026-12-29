import type { Schemas } from "@mfw/contracts";
import { useState } from "react";
import { View } from "react-native";
import { api } from "../lib/api";
import { Button, Card, Field, Label, Loading } from "./kit";
import { useLoad } from "./use-load";

export function Comments({ slug, chapterId, member }: { slug: string; chapterId: string; member: boolean }) {
  const path = { slug, chapterId };
  const page = useLoad(() => api.GET("/books/{slug}/chapters/{chapterId}/comments", { params: { path } }), [slug, chapterId, member]);
  const [text, setText] = useState("");
  const [spoiler, setSpoiler] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function act(action: () => Promise<{ error?: { message: string } }>) {
    setBusy(true);
    try {
      const { error } = await action();
      setMessage(error?.message ?? null);
      if (!error) page.retry();
      return !error;
    } catch {
      setMessage("Sem conexão com o serviço.");
      return false;
    } finally {
      setBusy(false);
    }
  }

  return (
    <View style={{ gap: 12 }}>
      <Label title>Comentários</Label>
      {member && (
        <>
          <Field label="Seu comentário" multiline maxLength={2000} value={text} onChangeText={setText} />
          <Button quiet label={spoiler ? "Contém spoiler: sim" : "Contém spoiler: não"} onPress={() => setSpoiler(!spoiler)} />
          <Button
            label="Comentar"
            disabled={busy || !text.trim()}
            onPress={async () => {
              if (await act(() => api.POST("/books/{slug}/chapters/{chapterId}/comments", { params: { path }, body: { text: text.trim(), spoiler } }))) setText("");
            }}
          />
        </>
      )}
      {message && <Label accessibilityLiveRegion="polite">{message}</Label>}
      {page.error && <Button quiet label={`${page.error} Tentar de novo`} onPress={page.retry} />}
      {!page.data && !page.error && <Loading />}
      {page.data?.items.map((comment) => (
        <Item key={comment.id} comment={comment} member={member} busy={busy} act={act} />
      ))}
    </View>
  );
}

function Item({ comment, member, busy, act }: { comment: Schemas["Comment"]; member: boolean; busy: boolean; act: (action: () => Promise<{ error?: { message: string } }>) => void }) {
  const [shown, setShown] = useState(!comment.spoiler);
  const params = { path: { commentId: comment.id } };

  return (
    <Card>
      <Label muted>{`${comment.author.name}${comment.byBookAuthor ? " (autor)" : ""}`}</Label>
      {shown ? <Label>{comment.text}</Label> : <Button quiet label="Mostrar spoiler" onPress={() => setShown(true)} />}
      {member && (
        <Button
          quiet
          disabled={busy}
          label={`${comment.liked ? "Descurtir" : "Curtir"} (${comment.likes})`}
          onPress={() => act(() => (comment.liked ? api.DELETE("/comments/{commentId}/like", { params }) : api.PUT("/comments/{commentId}/like", { params })))}
        />
      )}
      {comment.canDelete && <Button quiet disabled={busy} label="Apagar" onPress={() => act(() => api.DELETE("/comments/{commentId}", { params }))} />}
      {comment.replies?.map((reply) => (
        <Item key={reply.id} comment={reply} member={member} busy={busy} act={act} />
      ))}
    </Card>
  );
}
