export type ReaderPrefs = {
  size: number;
  family: "serif" | "sans" | "mono";
  leading: number;
  margin: number;
  width: number;
  theme: "site" | "dark" | "light" | "sepia";
};

export const defaultPrefs: ReaderPrefs = { size: 19, family: "serif", leading: 1.7, margin: 20, width: 680, theme: "site" };

export const limits = {
  size: [14, 30],
  leading: [1.3, 2.2],
  margin: [8, 64],
  width: [420, 900],
} as const;

export function parsePrefs(value: unknown): ReaderPrefs {
  const input = (typeof value === "object" && value !== null ? value : {}) as Record<string, unknown>;
  const num = (key: keyof typeof limits) => {
    const v = input[key];
    if (typeof v !== "number" || !Number.isFinite(v)) return defaultPrefs[key];
    return Math.min(limits[key][1], Math.max(limits[key][0], v));
  };
  const pick = <T extends string>(v: unknown, options: readonly T[], fallback: T) =>
    options.includes(v as T) ? (v as T) : fallback;
  return {
    size: num("size"),
    leading: num("leading"),
    margin: num("margin"),
    width: num("width"),
    family: pick(input.family, ["serif", "sans", "mono"], defaultPrefs.family),
    theme: pick(input.theme, ["site", "dark", "light", "sepia"], defaultPrefs.theme),
  };
}
