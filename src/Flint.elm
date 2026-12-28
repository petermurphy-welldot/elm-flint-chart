module Flint exposing
    ( Chart
    , bar, groupedBar, stackedBar, line, scatter
    , BarOptions, GroupedBarOptions, StackedBarOptions, LineOptions, ScatterOptions
    , Option, Supported
    , color, size, shape, dash, detail
    , columns, rows
    , horizontal, sortBars, Direction(..), cornerRadius, normalize
    , curve, Curve(..), showPoints
    , markOpacity
    , valueLabels
    , custom, CustomOptions, channel, property
    , withTitle, withSubtitle, withSource
    , withTheme, withInteractions
    , withSize, withMaxSize, fitWidth
    , withBackend, Backend(..)
    , view, Attribute, onSelect, onWarnings, onError, htmlAttribute
    , encode
    )

{-| Describe a chart of your own records, and let
[Flint](https://microsoft.github.io/flint-chart/) work out the scales, formats,
layout and colours.

    import Flint
    import Flint.Field as Field
    import Html exposing (Html)

    type alias Sale =
        { month : String, revenue : Float, region : String }

    chart : List Sale -> Html msg
    chart sales =
        Flint.line
            { x = Field.yearMonth "Month" .month
            , y = Field.amount "Revenue" .revenue |> Field.unit "USD"
            }
            [ Flint.color (Field.region "Region" .region) ]
            sales
            |> Flint.withTitle "Europe climbed every month after April"
            |> Flint.view []

The chart is drawn by a custom element, which needs a few lines of JavaScript. See
the README.

@docs Chart


# Charts

Each takes its required fields, a list of options, and the rows. Flint draws rows as
they are, so filter and total them first.

@docs bar, groupedBar, stackedBar, line, scatter


# Options

An option only fits the charts that support it: `Flint.size` in a `Flint.line` is a
compile error. If an option is given twice, the last one counts.

@docs BarOptions, GroupedBarOptions, StackedBarOptions, LineOptions, ScatterOptions
@docs Option, Supported


## Fields

@docs color, size, shape, dash, detail


## Small multiples

@docs columns, rows


## Bars

@docs horizontal, sortBars, Direction, cornerRadius, normalize


## Lines

@docs curve, Curve, showPoints


## Points

@docs markOpacity


## Any chart

@docs valueLabels


# Other chart types

@docs custom, CustomOptions, channel, property


# Words

@docs withTitle, withSubtitle, withSource


# Look and behaviour

@docs withTheme, withInteractions


# Sizing

@docs withSize, withMaxSize, fitWidth


# Backend

@docs withBackend, Backend


# Viewing

@docs view, Attribute, onSelect, onWarnings, onError, htmlAttribute


# JSON

@docs encode

-}

import Array
import Dict exposing (Dict)
import Flint.Field exposing (Field, Measure)
import Flint.Interaction exposing (Interaction)
import Flint.Internal as Internal exposing (Column)
import Flint.Theme exposing (Theme)
import Html exposing (Html)
import Html.Attributes
import Html.Events
import Json.Decode as Decode
import Json.Encode as Encode


{-| A chart of `row`s, ready to [`view`](#view).
-}
type Chart row
    = Chart
        { chartType : String
        , encoding : Encoding row
        , rows : List row
        , words : Dict String String
        , theme : Maybe Theme
        , interactions : List (Interaction row)
        , sizes : Dict String { width : Int, height : Int }
        , fitWidth : Bool
        , backend : Backend
        }


type alias Encoding row =
    { channels : Dict String (Column row)
    , properties : Dict String Encode.Value
    , horizontal : Bool
    , sort : Maybe Direction
    }


{-| A choice about a chart. `supports` says which charts it fits.
-}
type Option supports row
    = Option (Encoding row -> Encoding row)


{-| Marks what a chart supports in types like [`LineOptions`](#LineOptions). You
never need a value of it.
-}
type Supported
    = Supported Never


{-| What fits a [`bar`](#bar).
-}
type alias BarOptions =
    { color : Supported
    , detail : Supported
    , facets : Supported
    , bars : Supported
    , corners : Supported
    , valueLabels : Supported
    }


{-| What fits a [`groupedBar`](#groupedBar).
-}
type alias GroupedBarOptions =
    { detail : Supported
    , facets : Supported
    , bars : Supported
    , valueLabels : Supported
    }


{-| What fits a [`stackedBar`](#stackedBar).
-}
type alias StackedBarOptions =
    { detail : Supported
    , facets : Supported
    , bars : Supported
    , stack : Supported
    , valueLabels : Supported
    }


{-| What fits a [`line`](#line).
-}
type alias LineOptions =
    { color : Supported
    , dash : Supported
    , detail : Supported
    , facets : Supported
    , line : Supported
    , valueLabels : Supported
    }


{-| What fits a [`scatter`](#scatter).
-}
type alias ScatterOptions =
    { color : Supported
    , size : Supported
    , shape : Supported
    , detail : Supported
    , facets : Supported
    , markOpacity : Supported
    , valueLabels : Supported
    }


{-| What fits a [`custom`](#custom) chart.
-}
type alias CustomOptions =
    { color : Supported
    , size : Supported
    , shape : Supported
    , dash : Supported
    , detail : Supported
    , facets : Supported
    , channel : Supported
    , valueLabels : Supported
    }



-- CHARTS


{-| One bar for each category.

    Flint.bar
        { category = Field.name "Product" .name
        , value = Field.count "Sold" .sold
        }
        [ Flint.horizontal, Flint.sortBars Flint.Descending ]
        products

-}
bar :
    { category : Field kind row, value : Field Measure row }
    -> List (Option BarOptions row)
    -> List row
    -> Chart row
bar { category, value } =
    chart "Bar Chart" [ ( "x", Internal.column category ), ( "y", Internal.column value ) ]


{-| Bars side by side within each category, one for each value of `series`.
-}
groupedBar :
    { category : Field kind row, value : Field Measure row, series : Field seriesKind row }
    -> List (Option GroupedBarOptions row)
    -> List row
    -> Chart row
groupedBar { category, value, series } =
    chart "Grouped Bar Chart"
        [ ( "x", Internal.column category )
        , ( "y", Internal.column value )
        , ( "group", Internal.column series )
        ]


{-| Bars split into a segment for each value of `series`.
-}
stackedBar :
    { category : Field kind row, value : Field Measure row, series : Field seriesKind row }
    -> List (Option StackedBarOptions row)
    -> List row
    -> Chart row
stackedBar { category, value, series } =
    chart "Stacked Bar Chart"
        [ ( "x", Internal.column category )
        , ( "y", Internal.column value )
        , ( "color", Internal.column series )
        ]


{-| A line through the rows, or one for each value of [`color`](#color),
[`dash`](#dash) or [`detail`](#detail).
-}
line :
    { x : Field kind row, y : Field Measure row }
    -> List (Option LineOptions row)
    -> List row
    -> Chart row
line { x, y } =
    chart "Line Chart" [ ( "x", Internal.column x ), ( "y", Internal.column y ) ]


{-| A point for each row.
-}
scatter :
    { x : Field xKind row, y : Field yKind row }
    -> List (Option ScatterOptions row)
    -> List row
    -> Chart row
scatter { x, y } =
    chart "Scatter Plot" [ ( "x", Internal.column x ), ( "y", Internal.column y ) ]


{-| Any other chart type Flint has, by name. Its channels and properties are in
[Flint's reference](https://microsoft.github.io/flint-chart/#/documentation/reference-vegalite),
and a wrong name shows up in [`onError`](#onError) or [`onWarnings`](#onWarnings), not
at compile time.

    Flint.custom "Heatmap"
        [ Flint.channel "x" weekday
        , Flint.channel "y" hour
        , Flint.color visits
        ]
        traffic

-}
custom : String -> List (Option CustomOptions row) -> List row -> Chart row
custom chartType =
    chart chartType []


chart : String -> List ( String, Column row ) -> List (Option supports row) -> List row -> Chart row
chart chartType required options data =
    Chart
        { chartType = chartType
        , encoding =
            List.foldl (\(Option apply) encoding -> apply encoding)
                { channels = Dict.fromList required
                , properties = Dict.empty
                , horizontal = False
                , sort = Nothing
                }
                options
        , rows = data
        , words = Dict.empty
        , theme = Nothing
        , interactions = []
        , sizes = Dict.empty
        , fitWidth = False
        , backend = VegaLite
        }



-- OPTIONS


bind : String -> Field kind row -> Option supports row
bind name field =
    Option (\encoding -> { encoding | channels = Dict.insert name (Internal.column field) encoding.channels })


set : String -> Encode.Value -> Option supports row
set name value =
    Option (\encoding -> { encoding | properties = Dict.insert name value encoding.properties })


{-| Colour marks by a field: distinct colours for categories, a scale for a measure.
-}
color : Field kind row -> Option { supports | color : Supported } row
color =
    bind "color"


{-| Size points by a measure.
-}
size : Field Measure row -> Option { supports | size : Supported } row
size =
    bind "size"


{-| Give points a shape for each value.
-}
shape : Field kind row -> Option { supports | shape : Supported } row
shape =
    bind "shape"


{-| Give lines a dash pattern for each value.
-}
dash : Field kind row -> Option { supports | dash : Supported } row
dash =
    bind "strokeDash"


{-| Tell marks apart by a field without giving it a colour: a line for each country,
say, all drawn alike. The field also shows in the tooltip.
-}
detail : Field kind row -> Option { supports | detail : Supported } row
detail =
    bind "detail"


{-| A small chart for each value, side by side.
-}
columns : Field kind row -> Option { supports | facets : Supported } row
columns =
    bind "column"


{-| A small chart for each value, one above the other.
-}
rows : Field kind row -> Option { supports | facets : Supported } row
rows =
    bind "row"


{-| Bars that run left to right. Good for long category names.
-}
horizontal : Option { supports | bars : Supported } row
horizontal =
    Option (\encoding -> { encoding | horizontal = True })


{-| Order the bars by their value.
-}
sortBars : Direction -> Option { supports | bars : Supported } row
sortBars direction =
    Option (\encoding -> { encoding | sort = Just direction })


{-| Which end comes first.
-}
type Direction
    = Ascending
    | Descending


{-| Round the bars' corners, in pixels.
-}
cornerRadius : Int -> Option { supports | corners : Supported } row
cornerRadius radius =
    set "cornerRadius" (Encode.int radius)


{-| Stretch every stack to 100%, to compare shares instead of totals.
-}
normalize : Option { supports | stack : Supported } row
normalize =
    set "stackMode" (Encode.string "normalize")


{-| How a line gets from one point to the next. Without this it is straight.
-}
curve : Curve -> Option { supports | line : Supported } row
curve value =
    set "interpolate"
        (Encode.string
            (case value of
                Monotone ->
                    "monotone"

                Step ->
                    "step"

                StepBefore ->
                    "step-before"

                StepAfter ->
                    "step-after"
            )
        )


{-| `Monotone` is smooth and never overshoots the data. The steps change value halfway
between two points, at the first or at the second.
-}
type Curve
    = Monotone
    | Step
    | StepBefore
    | StepAfter


{-| Draw a dot at each row of a line, where there is room.
-}
showPoints : Option { supports | line : Supported } row
showPoints =
    set "showPoints" (Encode.bool True)


{-| How opaque points are, from 0 to 1. Lower it when many overlap.
-}
markOpacity : Float -> Option { supports | markOpacity : Supported } row
markOpacity value =
    set "opacity" (Encode.float value)


{-| Whether to print each mark's value on it. Without this the theme decides.
-}
valueLabels : Bool -> Option { supports | valueLabels : Supported } row
valueLabels shown =
    set "showValueLabels" (Encode.bool shown)


{-| Bind a field to any channel of a [`custom`](#custom) chart, by name.
-}
channel : String -> Field kind row -> Option { supports | channel : Supported } row
channel =
    bind


{-| Set any of a chart type's `chartProperties`, by name.

    Flint.property "dodge" (Json.Encode.string "local")

-}
property : String -> Encode.Value -> Option supports row
property =
    set



-- WORDS


{-| The headline. Say what the chart shows, in a sentence.
-}
withTitle : String -> Chart row -> Chart row
withTitle =
    withWords "title"


{-| What is measured, of whom, when, and in what units.
-}
withSubtitle : String -> Chart row -> Chart row
withSubtitle =
    withWords "subtitle"


{-| Where the data comes from.
-}
withSource : String -> Chart row -> Chart row
withSource =
    withWords "source"


withWords : String -> String -> Chart row -> Chart row
withWords key text (Chart config) =
    Chart { config | words = Dict.insert key text config.words }



-- LOOK AND BEHAVIOUR


{-| See [`Flint.Theme`](Flint-Theme).
-}
withTheme : Theme -> Chart row -> Chart row
withTheme theme (Chart config) =
    Chart { config | theme = Just theme }


{-| See [`Flint.Interaction`](Flint-Interaction).
-}
withInteractions : List (Interaction row) -> Chart row -> Chart row
withInteractions interactions (Chart config) =
    Chart { config | interactions = interactions }



-- SIZE


{-| The size to aim for in pixels, 400 by 320 unless you say. Dense data can make a
chart up to one and a half times as large.
-}
withSize : { width : Int, height : Int } -> Chart row -> Chart row
withSize =
    withSizeNamed "baseSize"


{-| The size a chart must fit in, in pixels.
-}
withMaxSize : { width : Int, height : Int } -> Chart row -> Chart row
withMaxSize =
    withSizeNamed "canvasSize"


withSizeNamed : String -> { width : Int, height : Int } -> Chart row -> Chart row
withSizeNamed key value (Chart config) =
    Chart { config | sizes = Dict.insert key value config.sizes }


{-| Keep the chart within the width of its container, laying it out again when that
changes. A chart that needs less room stays narrower.

The container needs a width of its own; in a grid or flex layout, give it
`min-width: 0`.

-}
fitWidth : Chart row -> Chart row
fitWidth (Chart config) =
    Chart { config | fitWidth = True }



-- BACKEND


{-| Draw with another library than Vega-Lite. Interactions and [`onSelect`](#onSelect)
only work with `VegaLite`, and themes only with `VegaLite` and `Plotly`.
-}
withBackend : Backend -> Chart row -> Chart row
withBackend backend (Chart config) =
    Chart { config | backend = backend }


{-| The library that draws the chart.
-}
type Backend
    = VegaLite
    | ECharts
    | ChartJs
    | Plotly



-- VIEW


{-| Draw a chart.

The rows are encoded on every render, so for a large chart wrap a top-level function
of your model in `Html.Lazy.lazy`. The chart itself is only redrawn when something
in it changed.

-}
view : List (Attribute row msg) -> Chart row -> Html msg
view attributes ((Chart config) as chart_) =
    Html.node "flint-chart"
        (Html.Attributes.property "chart"
            (Encode.object
                [ ( "spec", encode chart_ )
                , ( "backend", Encode.string (backendName config.backend) )
                , ( "fitWidth", Encode.bool config.fitWidth )
                ]
            )
            :: List.map (\(Attribute toHtml) -> toHtml config.rows) attributes
        )
        []


backendName : Backend -> String
backendName backend =
    case backend of
        VegaLite ->
            "vegalite"

        ECharts ->
            "echarts"

        ChartJs ->
            "chartjs"

        Plotly ->
            "plotly"


{-| An attribute of a chart of `row`s.
-}
type Attribute row msg
    = Attribute (List row -> Html.Attribute msg)


{-| The rows behind the marks the reader selected, each time that changes, and `[]`
when they let go. The chart needs an interaction that selects, such as
`Interaction.clickHighlight` or `Interaction.brushX`.

A mark computed from several rows, like a bar in a `custom "Histogram"`, has no row of
its own and is left out.

-}
onSelect : (List row -> msg) -> Attribute row msg
onSelect toMsg =
    Attribute
        (\data ->
            Html.Events.on "flint-select"
                (Decode.field "detail" (Decode.list Decode.int)
                    |> Decode.map
                        (\indexes ->
                            let
                                array =
                                    Array.fromList data
                            in
                            toMsg (List.filterMap (\index -> Array.get index array) indexes)
                        )
                )
        )


{-| What Flint left out or changed while drawing the chart, such as an interaction it
can't honour. They are also logged to the browser's console.
-}
onWarnings : (List String -> msg) -> Attribute row msg
onWarnings toMsg =
    Attribute
        (\_ ->
            Html.Events.on "flint-warnings"
                (Decode.field "detail" (Decode.list (Decode.field "message" Decode.string))
                    |> Decode.map toMsg
                )
        )


{-| The chart could not be drawn. The reader sees the message in its place.
-}
onError : (String -> msg) -> Attribute row msg
onError toMsg =
    Attribute
        (\_ ->
            Html.Events.on "flint-error"
                (Decode.map toMsg (Decode.field "detail" Decode.string))
        )


{-| Any other attribute, for the element around the chart.
-}
htmlAttribute : Html.Attribute msg -> Attribute row msg
htmlAttribute attribute =
    Attribute (\_ -> attribute)



-- JSON


{-| The chart as a Flint spec, a `ChartAssemblyInput`. [`view`](#view) does this for
you; use it to send a chart through a port or to a server.
-}
encode : Chart row -> Encode.Value
encode (Chart config) =
    let
        channels : Dict String (Column row)
        channels =
            orient config.encoding

        allColumns : List (Column row)
        allColumns =
            (Dict.values channels
                ++ List.concatMap (\(Internal.Interaction interaction) -> interaction.columns) config.interactions
            )
                |> uniqueByName

        titles : List ( String, Encode.Value )
        titles =
            List.filterMap
                (\column -> Maybe.map (\text -> ( column.name, Encode.string text )) column.title)
                allColumns
    in
    Encode.object
        (List.filterMap identity
            [ Just
                ( "data"
                , Encode.object
                    [ ( "values"
                      , Encode.list identity (List.indexedMap (encodeRow allColumns) config.rows)
                      )
                    ]
                )
            , Just
                ( "semantic_types"
                , Encode.object (List.map (\column -> ( column.name, encodeSemanticType column )) allColumns)
                )
            , Just
                ( "chart_spec"
                , Encode.object
                    (( "chartType", Encode.string config.chartType )
                        :: ( "encodings", encodeChannels config.encoding channels )
                        :: ( "chartProperties", Encode.dict identity identity config.encoding.properties )
                        :: List.map (Tuple.mapSecond Encode.string) (Dict.toList config.words)
                        ++ List.map (Tuple.mapSecond encodeSize) (Dict.toList config.sizes)
                    )
                )
            , Maybe.map (\(Internal.Theme theme) -> ( "theme_spec", theme )) config.theme
            , if List.isEmpty config.interactions then
                Nothing

              else
                Just
                    ( "interaction_spec"
                    , Encode.object [ ( "interactions", Encode.list encodeInteraction config.interactions ) ]
                    )
            , if List.isEmpty titles then
                Nothing

              else
                Just ( "field_display_names", Encode.object titles )
            ]
        )


{-| Bars are described as category and value, which are x and y until they lie down.
-}
orient : Encoding row -> Dict String (Column row)
orient encoding =
    if encoding.horizontal then
        encoding.channels
            |> Dict.toList
            |> List.map
                (\( name, column ) ->
                    case name of
                        "x" ->
                            ( "y", column )

                        "y" ->
                            ( "x", column )

                        _ ->
                            ( name, column )
                )
            |> Dict.fromList

    else
        encoding.channels


encodeChannels : Encoding row -> Dict String (Column row) -> Encode.Value
encodeChannels encoding channels =
    let
        ( categoryChannel, valueChannel ) =
            if encoding.horizontal then
                ( "y", "x" )

            else
                ( "x", "y" )

        sorting : String -> Column row -> List ( String, Encode.Value )
        sorting name column =
            case ( encoding.sort, name == categoryChannel ) of
                ( Just direction, True ) ->
                    [ ( "sortBy", Encode.string valueChannel )
                    , ( "sortOrder"
                      , Encode.string
                            (case direction of
                                Ascending ->
                                    "ascending"

                                Descending ->
                                    "descending"
                            )
                      )
                    ]

                _ ->
                    if List.isEmpty column.order then
                        []

                    else
                        -- Flint takes an explicit order as a JSON array in a string. Its
                        -- `sortOrder` annotation is documented too, but does nothing in 1.2.2.
                        [ ( "sortBy", Encode.string (Encode.encode 0 (Encode.list Encode.string column.order)) ) ]
    in
    Dict.toList channels
        |> List.map
            (\( name, column ) ->
                ( name, Encode.object (( "field", Encode.string column.name ) :: sorting name column) )
            )
        |> Encode.object


encodeSemanticType : Column row -> Encode.Value
encodeSemanticType column =
    if List.isEmpty column.annotations then
        Encode.string column.semanticType

    else
        Encode.object (( "semanticType", Encode.string column.semanticType ) :: column.annotations)


{-| `__row` comes back on the marks the reader selects; see js/flint-chart.js.
-}
encodeRow : List (Column row) -> Int -> row -> Encode.Value
encodeRow columns_ index row =
    Encode.object
        (( "__row", Encode.int index )
            :: List.map (\column -> ( column.name, column.value row )) columns_
        )


encodeInteraction : Interaction row -> Encode.Value
encodeInteraction (Internal.Interaction { type_, options }) =
    Encode.object
        [ ( "type", Encode.string type_ )
        , ( "options", Encode.object options )
        ]


encodeSize : { width : Int, height : Int } -> Encode.Value
encodeSize { width, height } =
    Encode.object [ ( "width", Encode.int width ), ( "height", Encode.int height ) ]


uniqueByName : List (Column row) -> List (Column row)
uniqueByName =
    List.foldl
        (\column seen ->
            if List.any (\other -> other.name == column.name) seen then
                seen

            else
                column :: seen
        )
        []
        >> List.reverse
