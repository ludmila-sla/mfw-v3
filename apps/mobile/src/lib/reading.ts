type ChapterRef = { id: string; blockIds: string[] };

export type Position = { chapterId: string; blockId: string | null };

export function resume(chapters: ChapterRef[], progress?: { chapterId: string; blockId: string } | null): Position | null {
  const saved = progress && chapters.find((chapter) => chapter.id === progress.chapterId || chapter.blockIds.includes(progress.blockId));
  if (saved) return { chapterId: saved.id, blockId: saved.blockIds.includes(progress.blockId) ? progress.blockId : null };
  return chapters[0] ? { chapterId: chapters[0].id, blockId: null } : null;
}

export function readingPosition(tops: { id: string; top: number }[], scroll: number, viewport: number, height: number) {
  const current = tops.findLast((block) => block.top <= scroll + 24) ?? tops[0];
  const percent = height > 0 ? Math.min(100, Math.max(0, Math.round(((scroll + viewport) / height) * 100))) : 0;
  return { blockId: current?.id, percent };
}
