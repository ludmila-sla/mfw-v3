import { router, useFocusEffect } from "expo-router";
import { useCallback, useState } from "react";
import { offline } from "../../lib/offline";
import { Card, Label, Screen } from "../../ui/kit";

export default function Downloads() {
  const [saved, setSaved] = useState<Awaited<ReturnType<typeof offline.list>>>();
  useFocusEffect(useCallback(() => void offline.list().then(setSaved, () => setSaved({ chapters: [], expired: false, expiresAt: 0 })), []));

  return (
    <Screen>
      {saved?.chapters.length === 0 && <Label muted>Nenhum capítulo baixado.</Label>}
      {saved?.expired && <Label>A autorização venceu. Conecte-se para renovar.</Label>}
      {saved?.chapters.map((item) => (
        <Card key={`${item.slug}/${item.chapterId}`} label={item.title} onPress={saved.expired ? undefined : () => router.push({ pathname: "/offline/[slug]/[chapterId]", params: { slug: item.slug, chapterId: item.chapterId } })}>
          <Label>{item.title}</Label>
          <Label muted>{item.bookTitle}</Label>
        </Card>
      ))}
    </Screen>
  );
}
