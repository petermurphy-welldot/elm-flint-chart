import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { validateChart } from "flint-chart/validate";
import { assembleVegaLite } from "flint-chart/vegalite";

const out = mkdtempSync(path.join(tmpdir(), "elm-flint-chart-"));
const compiled = path.join(out, "specs.cjs");
execFileSync("elm", ["make", "src/Specs.elm", `--output=${out}/specs.js`], {
  cwd: import.meta.dirname,
  stdio: ["ignore", "ignore", "inherit"],
});
execFileSync("mv", [`${out}/specs.js`, compiled]);

const { Elm } = createRequire(import.meta.url)(compiled);
const specs = await new Promise((resolve) =>
  Elm.Specs.init().ports.specs.subscribe(resolve),
);
rmSync(out, { recursive: true });

for (const [name, spec] of Object.entries(specs)) {
  test(`Flint accepts: ${name}`, () => {
    const result = validateChart(spec, "vegalite");
    assert.deepEqual(result.errors, []);
    // `info` is advice about the data; a warning means a name was not understood.
    assert.deepEqual(
      result.warnings.filter((warning) => warning.severity !== "info"),
      [],
    );
  });
}

// Flint ignores a chart property or field annotation it doesn't know, so check
// that each one we send does something in at least one chart.
const uses = new Map();
const use = (key, spec, without) => {
  const matters =
    JSON.stringify(assembleVegaLite(structuredClone(spec))) !==
    JSON.stringify(assembleVegaLite(without));
  uses.set(key, uses.get(key) || matters);
};
for (const spec of Object.values(specs)) {
  for (const key of Object.keys(spec.chart_spec.chartProperties)) {
    const without = structuredClone(spec);
    delete without.chart_spec.chartProperties[key];
    use(`property ${key}`, spec, without);
  }
  for (const [field, type] of Object.entries(spec.semantic_types)) {
    if (typeof type === "string") continue;
    for (const key of Object.keys(type).filter((k) => k !== "semanticType")) {
      const without = structuredClone(spec);
      delete without.semantic_types[field][key];
      use(`annotation ${key}`, spec, without);
    }
  }
}
test("Flint follows Field.order", () => {
  const compiled = assembleVegaLite(specs["category category"]);
  assert.deepEqual(compiled.encoding.x.sort, ["c", "b", "a"]);
});

for (const [key, matters] of uses) {
  test(`Flint uses: ${key}`, () => assert.ok(matters));
}
