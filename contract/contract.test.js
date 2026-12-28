import assert from "node:assert/strict";
import { test } from "node:test";
import { validateChart } from "flint-chart/validate";
import { assembleVegaLite } from "flint-chart/vegalite";
import { compileElm } from "./compile-elm.js";

const sent = await new Promise((resolve) =>
  compileElm("Specs").init().ports.specs.subscribe(resolve),
);

for (const [name, spec] of Object.entries(sent)) {
  test(`Flint accepts: ${name}`, () => {
    assert.equal(spec.problems, undefined);
    const result = validateChart(spec, "vegalite");
    assert.deepEqual(result.errors, []);
    // `info` is advice about the data; a warning means a name was not understood.
    assert.deepEqual(
      result.warnings.filter((warning) => warning.severity !== "info"),
      [],
    );
  });
}

const specs = Object.fromEntries(
  Object.entries(sent).filter(([, spec]) => !spec.problems),
);

// Flint ignores a chart property, field annotation, word or size it doesn't know, so check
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
for (const spec of Object.values(specs)) {
  for (const key of Object.keys(spec.chart_spec)) {
    if (["chartType", "encodings", "chartProperties"].includes(key)) continue;
    const without = structuredClone(spec);
    delete without.chart_spec[key];
    use(`chart_spec ${key}`, spec, without);
  }
  if (spec.field_display_names) {
    const without = structuredClone(spec);
    delete without.field_display_names;
    use("field_display_names", spec, without);
  }
}
test("Flint follows Field.order", () => {
  const compiled = assembleVegaLite(specs["category category"]);
  assert.deepEqual(compiled.encoding.x.sort, ["c", "b", "a"]);
});

for (const [key, matters] of uses) {
  test(`Flint uses: ${key}`, () => assert.ok(matters));
}
