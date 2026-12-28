# elm-flint-chart

Charts of your own Elm records, drawn by Microsoft's
[Flint](https://microsoft.github.io/flint-chart/). You say what each field means, and
Flint works out the scales, number formats, layout and colours.

```elm
import Flint
import Flint.Field as Field
import Flint.Interaction as Interaction
import Flint.Theme as Theme
import Html exposing (Html)

type alias Sale =
    { month : String, region : String, revenue : Float }

type Msg
    = ReaderSelectedSales (List Sale)

viewSales : List Sale -> Html Msg
viewSales sales =
    Flint.line
        { x = Field.yearMonth "Month" .month
        , y = Field.amount "Revenue" .revenue |> Field.unit "USD"
        }
        [ Flint.color (Field.region "Region" .region) ]
        sales
        |> Flint.withTitle "Europe pulled ahead after April"
        |> Flint.withTheme Theme.economist
        |> Flint.withInteractions [ Interaction.clickHighlight ]
        |> Flint.view [ Flint.onSelect ReaderSelectedSales ]
```

- **Fields are functions of your records**, so a chart can't name a column that isn't
  there.
- **Options only fit the charts that support them.** `Flint.size` in a `Flint.line` is
  a compile error.
- **Selections come back as your records**, not as JSON to decode.

## This or elm-vegalite?

[gicentre/elm-vegalite](https://package.elm-lang.org/packages/gicentre/elm-vegalite/latest/)
also draws with Vega-Lite. There you describe the marks, scales and axes; here you say
what your data means, and Flint decides those.

Choose **elm-vegalite** if you want:

- control over every part of a chart
- layered charts, or several views composed into one
- nearly all of Vega-Lite, from a mature package that doesn't depend on Flint

Choose **this package** if you want:

- good formats, scales and layout without tuning them
- fields that are functions of your records, where elm-vegalite names them with strings
- clicks that give you back your records, with the JavaScript already written
- an AI agent to choose the chart, with its answer checked in Elm

An app can use both.

## Let an agent choose the chart

Your app keeps the rows. An AI agent says which chart to draw and which field goes where,
in Flint's own JSON format, and Elm checks its answer:

```elm
import Flint.Agent as Agent

monthlySales : List Sale -> Agent.Table Sale
monthlySales sales =
    Agent.table
        [ Agent.time (Field.yearMonth "Month" .month)
        , Agent.category (Field.region "Region" .region)
        , Agent.measure (Field.amount "Revenue" .revenue)
        ]
        sales
```

1. Send `Agent.schema (monthlySales sales)` to your backend, which gives it to the model
   as the input schema of a tool. It describes the fields, but contains none of their
   values.
2. Give the model's answer to `Agent.decode (monthlySales sales)`.
3. `Ok chart` is an ordinary chart, for `Flint.withTheme` and `Flint.view`. `Err problems`
   says what is wrong in words the model can act on, so send them back for another try.

An agent can't add rows up. If readers may ask for totals, make a second table of totals
and offer it as a second tool.

## Setup

The chart is drawn by a custom element, `<flint-chart>`, so you need the Elm package
and an npm package, and a bundler that supports dynamic `import()`, such as Vite.

```sh
elm install petermurphy-welldot/elm-flint-chart
npm install elm-flint-chart flint-chart
```

Define the element before you start Elm:

```js
import { defineFlintChart } from "elm-flint-chart";
import { Elm } from "./Main.elm";

defineFlintChart();
Elm.Main.init({ node: document.getElementById("app") });
```

## What to know

- There are typed functions for bar, grouped bar, stacked bar, line and scatter charts.
  Flint's other chart types work through `Flint.custom`, where names are strings and
  mistakes show up at runtime.
- Flint draws your rows as they are. Filter and total them in Elm first.
- An agent can use the five typed charts, not `Flint.custom`.
- `Flint.view` encodes the rows on every render. Wrap large charts in `Html.Lazy.lazy`.

## Working on this package

```sh
npm install
npm start      # the example page, on http://localhost:5173
npm test       # Elm tests, then Flint's own validator on specs made in Elm

npx playwright install chromium
npm run test:browser

npm run try-agent   # asks a real model for ten charts; paid, needs ANTHROPIC_API_KEY
```

[docs/spec.md](https://github.com/petermurphy-welldot/elm-flint-chart/blob/main/docs/spec.md)
says what the package has to do, and what it leaves out on purpose.

Flint ignores some names it doesn't know, so when you add one, use it in
`contract/src/Specs.elm`. The contract test then checks that Flint accepts it and that
it changes the chart.
