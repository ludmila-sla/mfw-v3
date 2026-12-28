import assert from "node:assert/strict";
import { test } from "node:test";
import { newId } from "../lib/blocks.ts";
import { palette } from "../lib/covers.ts";
import { addToHistory, parseFavorites, parseHistory, toggleFavorite } from "../lib/shelf.ts";

test("favoritos alternam e ignoram dados inválidos", () => {
  assert.deepEqual(toggleFavorite(toggleFavorite([], "a"), "a"), []);
  assert.deepEqual(parseFavorites(["a", 1]), ["a"]);
});

test("histórico não duplica e descarta entradas inválidas", () => {
  const one = addToHistory([], { slug: "a", chapter: "1", at: 1 });
  assert.deepEqual(addToHistory(one, { slug: "a", chapter: "1", at: 2 }), [{ slug: "a", chapter: "1", at: 2 }]);
  assert.deepEqual(parseHistory([{ slug: "a" }, null]), []);
});

test("IDs novos são únicos", () => {
  assert.notEqual(newId(), newId());
});

test("texto branco das capas tem contraste AA", () => {
  for (const color of palette.flat()) {
    const [r, g, b] = [1, 3, 5].map((i) => {
      const c = parseInt(color.slice(i, i + 2), 16) / 255;
      return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    const value = 1.05 / (0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05);
    assert.ok(value >= 4.5, `${color}: ${value.toFixed(2)}`);
  }
});
