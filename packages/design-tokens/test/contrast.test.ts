import assert from "node:assert/strict";
import { test } from "node:test";
import { themeNames, themes, type Palette } from "../src/index.ts";

const luminance = (hex: string) => {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const c = parseInt(hex.slice(i, i + 2), 16) / 255;
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
};

const ratio = (a: string, b: string) => {
  const [hi, lo] = [luminance(a), luminance(b)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
};

const pairs: [keyof Palette, keyof Palette][] = [
  ["text", "bg"],
  ["text", "surface"],
  ["text", "surfaceAlt"],
  ["muted", "bg"],
  ["muted", "surface"],
  ["muted", "surfaceAlt"],
  ["primary", "bg"],
  ["primary", "surface"],
  ["accent", "bg"],
  ["onPrimary", "primary"],
];

for (const name of themeNames) {
  test(`contraste AA no tema ${name}`, () => {
    for (const [fg, bg] of pairs) {
      const value = ratio(themes[name][fg], themes[name][bg]);
      assert.ok(value >= 4.5, `${fg} sobre ${bg}: ${value.toFixed(2)}`);
    }
  });

  test(`borda de campo com 3:1 no tema ${name}`, () => {
    for (const bg of ["bg", "surface"] as const) {
      const value = ratio(themes[name].field, themes[name][bg]);
      assert.ok(value >= 3, `field sobre ${bg}: ${value.toFixed(2)}`);
    }
  });
}
