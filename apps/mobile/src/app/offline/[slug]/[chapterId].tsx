import { Stack, useLocalSearchParams } from "expo-router";
import { randomUUID } from "expo-crypto";
import { useEffect, useRef, useState } from "react";
import { AppState } from "react-native";
import { createActiveTime } from "../../../lib/active-time";
import { offline } from "../../../lib/offline";
import { ChapterView } from "../../../ui/chapter-view";
import { Label, Loading, Screen } from "../../../ui/kit";

export default function OfflineReader() {
  const { slug, chapterId } = useLocalSearchParams<{ slug: string; chapterId: string }>();
  const [saved, setSaved] = useState<Awaited<ReturnType<typeof offline.read>>>();
  const meter = useRef<ReturnType<typeof createActiveTime>>(null);

  useEffect(() => void offline.read(slug, chapterId).then(setSaved, () => setSaved(null)), [slug, chapterId]);

  useEffect(() => {
    if (!saved) return;
    const time = createActiveTime({ now: Date.now, id: randomUUID });
    meter.current = time;
    const record = (visible: boolean) => {
      const event = time.tick(visible);
      if (event.activeSeconds > 0) void offline.record({ ...event, slug, chapterId });
    };
    const timer = setInterval(() => record(AppState.currentState === "active"), 30_000);
    const watch = AppState.addEventListener("change", (next) => (next === "active" ? time.resume() : record(true)));
    return () => {
      clearInterval(timer);
      watch.remove();
      record(AppState.currentState === "active");
    };
  }, [saved, slug, chapterId]);

  if (saved === undefined) return <Screen><Loading /></Screen>;
  if (!saved) return <Screen><Label>Capítulo indisponível sem conexão. Conecte-se para renovar.</Label></Screen>;

  return (
    <ChapterView
      chapter={saved.chapter}
      blockId={saved.progress?.chapterId === chapterId ? saved.progress.blockId : undefined}
      onActivity={() => meter.current?.touch()}
      onPosition={(position) => void offline.remember(slug, { chapterId, ...position, readAt: new Date().toISOString() })}
    >
      <Stack.Screen options={{ title: saved.chapter.title }} />
    </ChapterView>
  );
}
