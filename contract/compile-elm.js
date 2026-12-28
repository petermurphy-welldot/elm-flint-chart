import { execFileSync } from "node:child_process";
import { mkdtempSync, renameSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import path from "node:path";

/** Compiles a module of contract/src and loads it into Node. */
export function compileElm(name) {
  const out = mkdtempSync(path.join(tmpdir(), "elm-flint-chart-"));
  try {
    execFileSync("elm", ["make", `src/${name}.elm`, `--output=${out}/elm.js`], {
      cwd: import.meta.dirname,
      stdio: ["ignore", "ignore", "inherit"],
    });
    // This package is ESM, and Elm's output isn't.
    renameSync(`${out}/elm.js`, `${out}/elm.cjs`);
    return createRequire(import.meta.url)(`${out}/elm.cjs`).Elm[name];
  } finally {
    rmSync(out, { recursive: true });
  }
}
