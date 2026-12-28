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
        , title : Maybe String
        , subtitle : Maybe String
        , source : Maybe String
        , theme : Maybe Theme
        , interactions : List (Interaction row)
        , baseSize : Maybe Size
        , canvasSize : Maybe Size
        , fitWidth : Bool
        }


type alias Size =
    { width : Int, height : Int }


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
        , title = Nothing
        , subtitle = Nothing
        , source = Nothing
        , theme = Nothing
        , interactions = []
        , baseSize = Nothing
        , canvasSize = Nothing
        , fitWidth = False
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
withTitle text (Chart config) =
    Chart { config | title = Just text }


{-| What is measured, of whom, when, and in what units.
-}
withSubtitle : String -> Chart row -> Chart row
withSubtitle text (Chart config) =
    Chart { config | subtitle = Just text }


{-| Where the data comes from.
-}
withSource : String -> Chart row -> Chart row
withSource text (Chart config) =
    Chart { config | source = Just text }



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
withSize size_ (Chart config) =
    Chart { config | baseSize = Just size_ }


{-| The size a chart must fit in, in pixels.
-}
withMaxSize : { width : Int, height : Int } -> Chart row -> Chart row
withMaxSize size_ (Chart config) =
    Chart { config | canvasSize = Just size_ }


{-| Keep the chart within the width of its container, laying it out again when that
changes. A chart that needs less room stays narrower.

The container needs a width of its own; in a grid or flex layout, give it
`min-width: 0`.

-}
fitWidth : Chart row -> Chart row
fitWidth (Chart config) =
    Chart { config | fitWidth = True }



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
                , ( "fitWidth", Encode.bool config.fitWidth )
                ]
            )
            :: List.map (\(Attribute toHtml) -> toHtml config.rows) attributes
        )
        []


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

        names : Names row
        names =
            (Dict.values channels
                ++ List.concatMap (\(Internal.Interaction interaction) -> interaction.columns) config.interactions
            )
                |> List.foldl (addColumn config.rows) { kept = [], renamed = [] }

        allColumns : List (Column row)
        allColumns =
            names.kept ++ List.map renamedColumn names.renamed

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
                        :: ( "encodings", encodeChannels (nameOf config.rows names) config.encoding channels )
                        :: ( "chartProperties", Encode.dict identity identity config.encoding.properties )
                        :: List.filterMap identity
                            [ Maybe.map (\text -> ( "title", Encode.string text )) config.title
                            , Maybe.map (\text -> ( "subtitle", Encode.string text )) config.subtitle
                            , Maybe.map (\text -> ( "source", Encode.string text )) config.source
                            , Maybe.map (\size_ -> ( "baseSize", encodeSize size_ )) config.baseSize
                            , Maybe.map (\size_ -> ( "canvasSize", encodeSize size_ )) config.canvasSize
                            ]
                    )
                )
            , Maybe.map (\(Internal.Theme theme) -> ( "theme_spec", theme )) config.theme
            , if List.isEmpty config.interactions then
                Nothing

              else
                Just
                    ( "interaction_spec"
                    , Encode.object [ ( "interactions", Encode.list (encodeInteraction (nameOf config.rows names)) config.interactions ) ]
                    )
            , if List.isEmpty titles then
                Nothing

              else
                Just ( "field_display_names", Encode.object titles )
            ]
        )


{-| Bars are described as category and value, which are x and y until they lie down.
-}
axes : Encoding row -> { category : String, value : String }
axes encoding =
    if encoding.horizontal then
        { category = "y", value = "x" }

    else
        { category = "x", value = "y" }


orient : Encoding row -> Dict String (Column row)
orient encoding =
    let
        { category, value } =
            axes encoding
    in
    encoding.channels
        |> Dict.toList
        |> List.map
            (\( name, column ) ->
                case name of
                    "x" ->
                        ( category, column )

                    "y" ->
                        ( value, column )

                    _ ->
                        ( name, column )
            )
        |> Dict.fromList


encodeChannels : (Column row -> String) -> Encoding row -> Dict String (Column row) -> Encode.Value
encodeChannels toName encoding channels =
    let
        { category, value } =
            axes encoding

        sorting : String -> Column row -> List ( String, Encode.Value )
        sorting name column =
            case ( encoding.sort, name == category ) of
                ( Just direction, True ) ->
                    [ ( "sortBy", Encode.string value )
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
                ( name, Encode.object (( "field", Encode.string (toName column) ) :: sorting name column) )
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


encodeInteraction : (Column row -> String) -> Interaction row -> Encode.Value
encodeInteraction toName (Internal.Interaction { type_, options }) =
    Encode.object
        [ ( "type", Encode.string type_ )
        , ( "options", Encode.object (options toName) )
        ]


encodeSize : Size -> Encode.Value
encodeSize { width, height } =
    Encode.object [ ( "width", Encode.int width ), ( "height", Encode.int height ) ]



-- COLUMN NAMES


{-| Flint knows a column by its name alone, so of two different columns with one name,
the second is sent under another and still prints the one it was given.
-}
type alias Names row =
    { kept : List (Column row)
    , renamed : List { column : Column row, name : String }
    }


addColumn : List row -> Column row -> Names row -> Names row
addColumn data column names =
    let
        taken : List String
        taken =
            "__row" :: List.map .name names.kept ++ List.map .name names.renamed
    in
    if not (List.member column.name taken) then
        { names | kept = names.kept ++ [ column ] }

    else if List.any (isSameColumn data column) (names.kept ++ List.map .column names.renamed) then
        names

    else
        { names | renamed = names.renamed ++ [ { column = column, name = Internal.freeName taken column.name } ] }


nameOf : List row -> Names row -> Column row -> String
nameOf data names column =
    names.renamed
        |> List.filter (\renamed -> isSameColumn data column renamed.column)
        |> List.head
        |> Maybe.map .name
        |> Maybe.withDefault column.name


renamedColumn : { column : Column row, name : String } -> Column row
renamedColumn { column, name } =
    { column | name = name, title = Just (Maybe.withDefault column.name column.title) }


{-| Functions can't be compared, so this compares what they read. It only gets that far
when the names are equal.
-}
isSameColumn : List row -> Column row -> Column row -> Bool
isSameColumn data a b =
    let
        content : Column row -> String
        content column =
            Encode.encode 0
                (Encode.list identity [ Encode.object column.annotations, Encode.list column.value data ])
    in
    (a.name == b.name)
        && (a.semanticType == b.semanticType)
        && (a.title == b.title)
        && (content a == content b)
