import { router, Stack, useLocalSearchParams } from "expo-router";
import { useAccount } from "../../../lib/account";
import { api } from "../../../lib/api";
import { useReadingTime } from "../../../lib/use-reading-time";
import { ChapterView } from "../../../ui/chapter-view";
import { Comments } from "../../../ui/comments";
import { Button, Label, Loading, Screen } from "../../../ui/kit";
import { useLoad } from "../../../ui/use-load";

export default function ReaderRoute() {
  const params = useLocalSearchParams<{ slug: string; chapterId: string; blockId?: string }>();
  return <Reader key={`${params.slug}/${params.chapterId}`} {...params} />;
}

function Reader({ slug, chapterId, blockId }: { slug: string; chapterId: string; blockId?: string }) {
  const { state } = useAccount();
  const member = state.status === "signedIn" && state.account.status === "active";
  const chapter = useLoad(() => api.GET("/books/{slug}/chapters/{chapterId}", { params: { path: { slug, chapterId } } }), [slug, chapterId, state.status]);
  const book = useLoad(() => api.GET("/books/{slug}", { params: { path: { slug } } }), [slug, state.status]);
  const touched = useReadingTime(slug, chapterId, member && Boolean(chapter.data));

  if (chapter.error)
    return (
      <Screen>
        <Label>{chapter.error}</Label>
        <Button label="Tentar de novo" onPress={chapter.retry} />
      </Screen>
    );
  if (!chapter.data) return <Screen><Loading /></Screen>;

  const chapters = book.data?.chapters ?? [];
  const next = chapters[chapters.findIndex((item) => item.id === chapterId) + 1];

  return (
    <ChapterView
      chapter={chapter.data}
      blockId={blockId}
      onActivity={touched}
      onPosition={(position) => {
        if (!member) return;
        const body = { chapterId, ...position, readAt: new Date().toISOString() };
        void api.PUT("/me/progress/{slug}", { params: { path: { slug } }, body }).catch(() => undefined);
      }}
    >
      <Stack.Screen options={{ title: chapter.data.title }} />
      {next && <Button label="Próximo capítulo" onPress={() => router.replace({ pathname: "/ler/[slug]/[chapterId]", params: { slug, chapterId: next.id } })} />}
      <Comments slug={slug} chapterId={chapterId} member={member} />
    </ChapterView>
  );
}
