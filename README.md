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
- Interactions and `onSelect` need the `VegaLite` backend, which is the default. Themes
  need `VegaLite` or `Plotly`.
- `Flint.view` encodes the rows on every render. Wrap large charts in `Html.Lazy.lazy`.

## Working on this package

```sh
npm install
npm start      # the example page, on http://localhost:5173
npm test       # Elm tests, then Flint's own validator on specs made in Elm
```

Flint ignores some names it doesn't know, so when you add one, use it in
`contract/src/Specs.elm`. The contract test then checks that Flint accepts it and that
it changes the chart.
