export const palette = [
  ["#4c1d95", "#c026d3"],
  ["#111827", "#585be0"],
  ["#831843", "#8b3fd9"],
  ["#0f0f12", "#7f1d5f"],
  ["#164e63", "#7c3aed"],
  ["#3f2a56", "#7451b5"],
] as const;

export function coverColors(slug: string) {
  let hash = 0;
  for (const char of slug) hash = (hash * 31 + char.charCodeAt(0)) >>> 0;
  return palette[hash % palette.length];
}
