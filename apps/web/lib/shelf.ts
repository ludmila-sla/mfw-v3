export const FAVORITES_KEY = "mfw:favorites";
export const HISTORY_KEY = "mfw:history";

export type HistoryEntry = { slug: string; chapter: string; at: number; number?: number };

export const parseFavorites = (value: unknown): string[] =>
  Array.isArray(value) ? value.filter((v) => typeof v === "string") : [];

export const toggleFavorite = (list: string[], slug: string) =>
  list.includes(slug) ? list.filter((s) => s !== slug) : [slug, ...list];

export const parseHistory = (value: unknown): HistoryEntry[] =>
  Array.isArray(value)
    ? value.filter((v: any) => typeof v?.slug === "string" && typeof v?.chapter === "string" && Number.isFinite(v?.at))
    : [];

export const addToHistory = (list: HistoryEntry[], entry: HistoryEntry) =>
  [entry, ...list.filter((e) => e.slug !== entry.slug || e.chapter !== entry.chapter)].slice(0, 50);
