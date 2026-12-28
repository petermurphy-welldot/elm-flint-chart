module Main exposing (main)

import Browser
import Flint
import Flint.Agent as Agent
import Flint.Field as Field exposing (Field)
import Flint.Interaction as Interaction
import Flint.Theme as Theme
import Html exposing (Html)
import Html.Attributes
import Html.Events
import Html.Lazy
import Json.Decode as Decode


type alias Sale =
    { month : String
    , region : String
    , revenue : Float
    , orders : Int
    }


type alias Model =
    { sales : List Sale
    , selected : List Sale
    , clicks : Int
    , problems : List String
    }


type Msg
    = ReaderSelectedSales (List Sale)
    | ReaderClickedRerender
    | ReaderClickedAddMonth
    | FlintReportedProblems (List String)


main : Program () Model Msg
main =
    Browser.sandbox { init = init, update = update, view = view }


init : Model
init =
    { sales = sales
    , selected = []
    , clicks = 0
    , problems = []
    }


update : Msg -> Model -> Model
update msg model =
    case msg of
        ReaderSelectedSales selected ->
            { model | selected = selected }

        ReaderClickedRerender ->
            { model | clicks = model.clicks + 1 }

        ReaderClickedAddMonth ->
            { model
                | selected = []
                , sales =
                    model.sales
                        ++ [ Sale "2026-07" "Europe" 58 610
                           , Sale "2026-07" "Americas" 49 540
                           , Sale "2026-07" "Asia" 44 505
                           ]
            }

        FlintReportedProblems problems ->
            { model | problems = model.problems ++ problems }


view : Model -> Html Msg
view model =
    Html.main_ []
        [ Html.h1 [] [ Html.text "elm-flint-chart" ]
        , Html.p []
            [ Html.button [ Html.Events.onClick ReaderClickedAddMonth ] [ Html.text "Add July" ]
            , Html.text " "
            , Html.button [ Html.Events.onClick ReaderClickedRerender ]
                [ Html.text ("Render again (" ++ String.fromInt model.clicks ++ ")") ]
            ]
        , Html.p [ Html.Attributes.id "selected" ] [ Html.text (describe model.selected) ]
        , Html.ul [ Html.Attributes.id "problems" ]
            (List.map (\problem -> Html.li [] [ Html.text problem ]) model.problems)
        , Html.div [ Html.Attributes.class "charts" ]
            (List.map (\chart -> Html.figure [] [ chart ])
                [ Html.Lazy.lazy viewLine model.sales
                , viewStacked model.sales
                , viewTotals model.sales
                , viewScatter model.sales
                , viewGrouped model.sales
                , viewPanels model.sales
                ]
            )
        , Html.h2 [] [ Html.text "Charts an agent chose" ]
        , Html.p [] [ Html.text "These answers are written by hand. In your app, a model gives them." ]
        , Html.div [ Html.Attributes.class "charts" ]
            (List.map (viewAnswer model.sales) [ goodAnswer, badAnswer ])
        ]


describe : List Sale -> String
describe selected =
    if List.isEmpty selected then
        "Click a mark, or drag across the points, to select sales."

    else
        "Selected: "
            ++ String.join ", " (List.map (\sale -> sale.region ++ " " ++ sale.month) selected)



-- FIELDS


month : Field Field.Temporal Sale
month =
    Field.yearMonth "Month" .month


region : Field Field.Category Sale
region =
    Field.region "Region" .region


revenue : Field Field.Measure Sale
revenue =
    Field.amount "Revenue" .revenue
        |> Field.unit "USD"


orders : Field Field.Measure Sale
orders =
    Field.count "Orders" .orders



-- CHARTS


viewLine : List Sale -> Html Msg
viewLine data =
    Flint.line { x = month, y = revenue } [ Flint.color region, Flint.curve Flint.Monotone ] data
        |> Flint.withTitle "Europe pulled ahead after April"
        |> Flint.withSubtitle "Revenue by region, thousands"
        |> Flint.withTheme Theme.economist
        |> Flint.withInteractions [ Interaction.inspectIndex ]
        |> Flint.fitWidth
        |> Flint.view [ Flint.onWarnings FlintReportedProblems ]


viewStacked : List Sale -> Html Msg
viewStacked data =
    Flint.stackedBar { category = month, value = revenue, series = region } [] data
        |> Flint.withTitle "Click a segment"
        |> Flint.fitWidth
        |> Flint.withInteractions [ Interaction.clickHighlight ]
        |> Flint.view [ Flint.onSelect ReaderSelectedSales, Flint.onWarnings FlintReportedProblems ]


type alias Total =
    { region : String, orders : Int }


viewTotals : List Sale -> Html Msg
viewTotals data =
    let
        total : String -> Total
        total name =
            { region = name
            , orders = data |> List.filter (\sale -> sale.region == name) |> List.map .orders |> List.sum
            }
    in
    Flint.bar
        { category = Field.region "Region" .region
        , value = Field.count "Orders" .orders
        }
        [ Flint.horizontal, Flint.sortBars Flint.Descending, Flint.valueLabels True, Flint.cornerRadius 4 ]
        (List.map total [ "Asia", "Europe", "Americas" ])
        |> Flint.withTitle "The Americas take the most orders"
        |> Flint.withSize { width = 360, height = 160 }
        |> Flint.view [ Flint.onWarnings FlintReportedProblems ]


viewScatter : List Sale -> Html Msg
viewScatter data =
    Flint.scatter { x = orders, y = revenue } [ Flint.color region ] data
        |> Flint.withTitle "Drag across the points"
        |> Flint.fitWidth
        |> Flint.withInteractions [ Interaction.select ]
        |> Flint.view [ Flint.onSelect ReaderSelectedSales, Flint.onWarnings FlintReportedProblems ]


viewGrouped : List Sale -> Html Msg
viewGrouped data =
    Flint.groupedBar { category = month, value = orders, series = region } [] data
        |> Flint.withTitle "Orders by month and region"
        |> Flint.fitWidth
        |> Flint.view [ Flint.onWarnings FlintReportedProblems ]


viewPanels : List Sale -> Html Msg
viewPanels data =
    Flint.line { x = month, y = orders } [ Flint.columns region, Flint.showPoints ] data
        |> Flint.withTitle "Orders, a panel for each region"
        |> Flint.fitWidth
        |> Flint.view [ Flint.onWarnings FlintReportedProblems ]



-- AGENT


{-| What an agent can use. `Agent.schema (table sales)` tells it so.
-}
table : List Sale -> Agent.Table Sale
table =
    Agent.table
        [ Agent.time month
        , Agent.category region
        , Agent.measure revenue |> Agent.note "In thousands."
        , Agent.measure orders
        ]


goodAnswer : String
goodAnswer =
    """{
  "chartType": "Stacked Bar Chart",
  "title": "Revenue by month and region",
  "encodings": {
    "x": { "field": "Month" },
    "y": { "field": "Revenue" },
    "color": { "field": "Region" }
  }
}"""


badAnswer : String
badAnswer =
    """{
  "chartType": "Bar Chart",
  "encodings": {
    "x": { "field": "Region" },
    "y": { "field": "Revenue" }
  }
}"""


viewAnswer : List Sale -> String -> Html Msg
viewAnswer data answer =
    Html.figure []
        [ Html.pre [] [ Html.text answer ]
        , case Decode.decodeString Decode.value answer |> Result.map (Agent.decode (table data)) of
            Ok (Ok chart) ->
                chart
                    |> Flint.fitWidth
                    |> Flint.withInteractions [ Interaction.clickHighlight ]
                    |> Flint.view [ Flint.onSelect ReaderSelectedSales, Flint.onWarnings FlintReportedProblems ]

            Ok (Err problems) ->
                Html.ul [] (List.map (\problem -> Html.li [] [ Html.text problem ]) problems)

            Err error ->
                Html.text (Decode.errorToString error)
        ]



-- DATA


sales : List Sale
sales =
    [ Sale "2026-01" "Europe" 31 320
    , Sale "2026-02" "Europe" 34 355
    , Sale "2026-03" "Europe" 33 342
    , Sale "2026-04" "Europe" 38 401
    , Sale "2026-05" "Europe" 47 498
    , Sale "2026-06" "Europe" 53 566
    , Sale "2026-01" "Americas" 36 410
    , Sale "2026-02" "Americas" 35 396
    , Sale "2026-03" "Americas" 38 432
    , Sale "2026-04" "Americas" 39 441
    , Sale "2026-05" "Americas" 41 463
    , Sale "2026-06" "Americas" 45 502
    , Sale "2026-01" "Asia" 22 298
    , Sale "2026-02" "Asia" 25 331
    , Sale "2026-03" "Asia" 29 377
    , Sale "2026-04" "Asia" 31 394
    , Sale "2026-05" "Asia" 36 446
    , Sale "2026-06" "Asia" 41 489
    ]
