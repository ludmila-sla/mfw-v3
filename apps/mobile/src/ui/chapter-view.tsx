import type { Schemas } from "@mfw/contracts";
import { useEffect, useRef, type ReactNode } from "react";
import { AppState, ScrollView, Text, View, type ScrollViewInstance } from "react-native";
import { readingPosition } from "../lib/reading";
import { Label } from "./kit";
import { useTheme } from "./theme";

export function ChapterView(props: {
  chapter: Schemas["Chapter"];
  blockId?: string;
  onActivity: () => void;
  onPosition: (position: { blockId: string; percent: number }) => void;
  children?: ReactNode;
}) {
  const { chapter, blockId } = props;
  const theme = useTheme();
  const scroller = useRef<ScrollViewInstance>(null);
  const tops = useRef(new Map<string, number>());
  const view = useRef({ scroll: 0, viewport: 0, height: 0, body: 0 });
  const restored = useRef(!blockId);
  const pending = useRef<{ timer?: ReturnType<typeof setTimeout>; save?: () => void }>({});

  function flush() {
    clearTimeout(pending.current.timer);
    pending.current.save?.();
    pending.current.save = undefined;
  }

  function track() {
    const ordered = chapter.blocks.flatMap((block) => {
      const top = tops.current.get(block.id);
      return top === undefined ? [] : [{ id: block.id, top: top + view.current.body }];
    });
    const { blockId: current, percent } = readingPosition(ordered, view.current.scroll, view.current.viewport, view.current.height);
    if (!current) return;
    const save = props.onPosition;
    clearTimeout(pending.current.timer);
    pending.current.save = () => save({ blockId: current, percent });
    pending.current.timer = setTimeout(flush, 2000);
  }

  useEffect(() => {
    const watch = AppState.addEventListener("change", (next) => next !== "active" && flush());
    return () => {
      watch.remove();
      flush();
    };
  }, []);

  function restore() {
    const top = blockId ? tops.current.get(blockId) : undefined;
    if (restored.current || top === undefined || !view.current.body) return;
    restored.current = true;
    scroller.current?.scrollTo({ y: top + view.current.body, animated: false });
  }

  return (
    <ScrollView
      ref={scroller}
      style={{ flex: 1, backgroundColor: theme.bg }}
      contentContainerStyle={{ padding: 20, gap: 18 }}
      keyboardShouldPersistTaps="handled"
      scrollEventThrottle={200}
      onTouchStart={props.onActivity}
      onLayout={(event) => (view.current.viewport = event.nativeEvent.layout.height)}
      onContentSizeChange={(_, height) => (view.current.height = height)}
      onScroll={(event) => {
        props.onActivity();
        view.current.scroll = event.nativeEvent.contentOffset.y;
        track();
      }}
    >
      <Label title>{chapter.title}</Label>
      <View
        style={{ gap: 16 }}
        onLayout={(event) => {
          view.current.body = event.nativeEvent.layout.y;
          restore();
        }}
      >
        {chapter.blocks.map((block) => (
          <Text
            key={block.id}
            style={{ color: theme.text, fontFamily: "serif", fontSize: 19, lineHeight: 32 }}
            onLayout={(event) => {
              tops.current.set(block.id, event.nativeEvent.layout.y);
              restore();
            }}
          >
            {block.text}
          </Text>
        ))}
      </View>
      {props.children}
    </ScrollView>
  );
}
