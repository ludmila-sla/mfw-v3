import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { cpSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

const root = join(import.meta.dirname, "..");

test("src/generated corresponde ao OpenAPI", (t) => {
  const copy = mkdtempSync(join(tmpdir(), "mfw-contracts-"));
  t.after(() => rmSync(copy, { recursive: true, force: true }));
  for (const name of ["openapi", "redocly.yaml"]) cpSync(join(root, name), join(copy, name), { recursive: true });
  execFileSync(join(root, "node_modules/.bin/openapi-typescript"), ["--redocly", "redocly.yaml"], { cwd: copy, stdio: "pipe" });
  for (const file of ["src/generated/core.ts", "src/generated/events.ts", "src/generated/financial.ts"])
    assert.equal(readFileSync(join(root, file), "utf8"), readFileSync(join(copy, file), "utf8"), `${file}: rode pnpm generate`);
});
