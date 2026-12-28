# Spec

What `elm-flint-chart` 1.0.0 has to do, and what it leaves out on purpose.

## Purpose

1. An Elm app draws charts of its own records, by saying what each field means.
2. An AI agent inside that app can choose the chart, by returning Flint JSON. The app's
   own backend talks to the model. The package knows nothing about models or providers.

For hand-written charts that need full control over marks, scales and layers,
[gicentre/elm-vegalite](https://package.elm-lang.org/packages/gicentre/elm-vegalite/latest/)
is the better tool.

## Charts written in Elm

- Fields are functions of the app's records. An option that a typed chart doesn't
  support is a compile error.
- There are typed functions for bar, grouped bar, stacked bar, line and scatter charts.
  `Flint.custom` reaches Flint's other types by name.
- `onSelect` gives back the app's own records.
- Vega-Lite is the only backend.
- If two fields in a chart have the same name but differ in values or meaning, both are
  drawn, and both print that name.
- An interaction that needs a field sends that field's data, even when no mark uses it.

## Charts chosen by an agent

### Who supplies what

- The app supplies the rows, the fields, theme, size, interactions and source line.
- The agent supplies the content: chart type, which field goes where, bar sorting, chart
  options, title and subtitle.
- The agent writes Flint's own `chart_spec` format, restricted to the parts above. It
  can't aggregate.
- It can use the five typed charts. `Flint.custom` is not open to it.
- The result is an ordinary `Chart row`, so theming, viewing and `onSelect` work as usual.

### What the agent is told

- Elm generates one JSON Schema from the same fields and rules it checks with. The
  backend passes it to the model as a tool's input schema.
- The schema has each field's name, meaning, unit and optional note, the number of rows
  and the number of distinct values. It never contains a value from the rows.
- It tells the agent to write titles that describe the chart and don't claim findings,
  since it hasn't seen the values. Elm can't enforce this.
- Field names in a table are unique.
- One table is one tool. An app with monthly rows and yearly totals offers two.

### What is checked

- A wrong answer is rejected, never repaired, and nothing is drawn.
- All the problems found are reported together, worded so the agent can fix them.
  The row check below needs an otherwise correct chart, so it runs last.
- Unknown chart types, channels, fields, options and keys are all problems.
- Several rows on one bar, segment or line point is a problem, since Flint would stack or
  zigzag them silently. Scatter charts are exempt.
- No message contains a value from the rows.

## Left out

- Editing controls. To change a chart, the app sends the previous JSON and the new
  request to the agent.
- Saving. The app stores the agent's JSON and decodes it again with fresh rows.
- Calling a model, and retrying.

## Tests

- Elm tests cover encoding, the schema and every kind of rejection.
- The contract test has Flint's validator accept every name the package sends, including
  charts decoded from agent JSON, and checks that each option changes the chart.
- A browser test clicks a mark and checks which record reaches Elm, and checks that a
  chart replaces one that failed.
- `npm run try-agent` asks a real model for charts of made-up data. It is run by hand,
  never in CI, because it makes paid calls.
