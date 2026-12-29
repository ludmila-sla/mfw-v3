import { router, Stack, useLocalSearchParams } from "expo-router";
import { useState } from "react";
import { useAccount } from "../../lib/account";
import { api } from "../../lib/api";
import { offline } from "../../lib/offline";
import { resume } from "../../lib/reading";
import { Button, Card, Label, Loading, Screen } from "../../ui/kit";
import { useLoad } from "../../ui/use-load";

export default function BookScreen() {
  const { slug } = useLocalSearchParams<{ slug: string }>();
  const { state } = useAccount();
  const member = state.status === "signedIn" && state.account.status === "active";
  const book = useLoad(() => api.GET("/books/{slug}", { params: { path: { slug } } }), [slug, state.status]);
  const username = book.data?.author.username;
  const relation = useLoad(async () => (member && username ? api.GET("/me/relations/{username}", { params: { path: { username } } }) : { data: undefined }), [member, username]);
  const [message, setMessage] = useState<string | null>(null);

  if (book.error)
    return (
      <Screen>
        <Label>{book.error}</Label>
        <Button label="Tentar de novo" onPress={book.retry} />
      </Screen>
    );
  if (!book.data) return <Screen><Loading /></Screen>;
  const { data } = book;

  const read = (chapterId: string, blockId?: string | null) =>
    router.push({ pathname: "/ler/[slug]/[chapterId]", params: { slug, chapterId, ...(blockId && { blockId }) } });

  async function start() {
    const saved = member ? await api.GET("/me/progress/{slug}", { params: { path: { slug } } }).catch(() => undefined) : undefined;
    const position = resume(data.chapters, saved?.data);
    if (position) read(position.chapterId, position.blockId);
  }

  const premium = state.status === "signedIn" && (state.account.premiumUntil ?? 0) > Date.now();

  async function download(chapterId: string, title: string) {
    setMessage("Baixando...");
    try {
      const chapter = await api.GET("/books/{slug}/chapters/{chapterId}", { params: { path: { slug, chapterId } } });
      if (!chapter.data) return setMessage(chapter.error.message);
      const status = await offline.download({ slug, chapterId, bookTitle: data.title, title }, chapter.data);
      setMessage(status === 200 ? "Capítulo salvo para leitura offline." : status === 409 ? "Limite de aparelhos atingido." : "Leitura offline é um benefício de assinantes.");
    } catch {
      setMessage("Não foi possível baixar o capítulo.");
    }
  }

  async function toggleFollow(following: boolean) {
    const params = { path: { username: data.author.username } };
    try {
      const { error } = following ? await api.DELETE("/me/following/{username}", { params }) : await api.PUT("/me/following/{username}", { params });
      setMessage(error?.message ?? null);
      relation.retry();
    } catch {
      setMessage("Sem conexão com o serviço.");
    }
  }

  return (
    <Screen>
      <Stack.Screen options={{ title: data.title }} />
      <Label title>{data.title}</Label>
      <Label muted>{`${data.author.name}, ${data.category}`}</Label>
      {data.warnings.length > 0 && <Label muted>{`Avisos: ${data.warnings.join(", ")}`}</Label>}
      <Label>{data.synopsis}</Label>
      {data.chapters.length > 0 && <Button label="Ler" onPress={start} />}
      {relation.data && <Button quiet label={relation.data.following ? "Deixar de seguir" : "Seguir autor"} onPress={() => toggleFollow(relation.data!.following)} />}
      {message && <Label>{message}</Label>}
      <Label title>Capítulos</Label>
      {data.chapters.map((chapter, index) => (
        <Card key={chapter.id} label={chapter.title} onPress={() => read(chapter.id)}>
          <Label>{`${index + 1}. ${chapter.title}`}</Label>
          <Label muted>{`${chapter.minutes} min`}</Label>
          {premium && <Button quiet label="Baixar" onPress={() => download(chapter.id, chapter.title)} />}
        </Card>
      ))}
    </Screen>
  );
}
