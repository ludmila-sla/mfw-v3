export type Block = { id: string; text: string };
export type DraftChapter = { id: string; title: string; blocks: Block[] };

export const newId = () =>
  Array.from(crypto.getRandomValues(new Uint8Array(16)), (byte) => byte.toString(16).padStart(2, "0")).join("");

export const updateBlock = (blocks: Block[], id: string, text: string) =>
  blocks.map((block) => (block.id === id ? { ...block, text } : block));

export const removeBlock = (blocks: Block[], id: string) => blocks.filter((block) => block.id !== id);

export function move<T extends { id: string }>(list: T[], id: string, delta: -1 | 1): T[] {
  const from = list.findIndex((item) => item.id === id);
  const to = from + delta;
  if (from < 0 || to < 0 || to >= list.length) return list;
  const next = [...list];
  [next[from], next[to]] = [next[to], next[from]];
  return next;
}

export const isEmptyChapter = (chapter: DraftChapter) => chapter.blocks.every((block) => !block.text.trim());

const isBlock = (v: any) => typeof v?.id === "string" && typeof v?.text === "string";

export function parseStored(value: unknown): Pick<DraftChapter, "title" | "blocks"> & { version: number } | null {
  const draft = value as any;
  const valid = typeof draft?.title === "string" && Number.isInteger(draft?.version) && Array.isArray(draft?.blocks) && draft.blocks.every(isBlock);
  return valid ? { title: draft.title, blocks: draft.blocks, version: draft.version } : null;
}
