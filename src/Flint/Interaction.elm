module Flint.Interaction exposing
    ( Interaction
    , clickHighlight, hoverGroup
    , inspectIndex
    , select, brushX, brushY
    , navigate, brushZoom
    , legendToggle, filterControls
    , accessibleNavigation
    , custom
    )

{-| What a reader can do with a chart. Every chart already shows a mark's values
in a tooltip; add to that only what the reader needs, usually one or two.

Interactions run on the `VegaLite` backend. One that a chart can't honour, such as
[`legendToggle`](#legendToggle) on a chart without a legend, is dropped and
reported to `Flint.onWarnings`.

@docs Interaction


# Single something out

@docs clickHighlight, hoverGroup


# Read values

@docs inspectIndex


# Pick a region

@docs select, brushX, brushY


# Move the view

@docs navigate, brushZoom


# Show less

@docs legendToggle, filterControls


# Without a pointer

@docs accessibleNavigation


# Anything else

@docs custom

-}

import Flint.Field exposing (Category, Field)
import Flint.Internal as Internal
import Json.Encode as Encode


{-| Something a reader can do with a chart of `row`s.
-}
type alias Interaction row =
    Internal.Interaction row


preset : String -> Interaction row
preset type_ =
    custom type_ []


{-| Click a mark, legend item or axis label to keep it in focus. Read what is in
focus with `Flint.onSelect`.
-}
clickHighlight : Interaction row
clickHighlight =
    preset "click-highlight"


{-| Hover a mark to bring out everything in its group. The field has to be one the
chart already draws.

    Interaction.hoverGroup country

-}
hoverGroup : Field kind row -> Interaction row
hoverGroup field =
    Internal.Interaction
        { type_ = "hover-group-focus"
        , options = [ ( "groupBy", Encode.string (Internal.columnName field) ) ]
        , columns = []
        }


{-| Move along the axis to read every series at that position.
-}
inspectIndex : Interaction row
inspectIndex =
    preset "inspect-index"


{-| Drag a rectangle to select the marks in it.
-}
select : Interaction row
select =
    preset "select"


{-| Drag along the x axis to select the marks in that range.
-}
brushX : Interaction row
brushX =
    preset "brush-x"


{-| Drag along the y axis to select the marks in that range.
-}
brushY : Interaction row
brushY =
    preset "brush-y"


{-| Drag to pan, and scroll or pinch to zoom.
-}
navigate : Interaction row
navigate =
    preset "navigate"


{-| Drag a rectangle to zoom into it. Double-click to zoom back out.
-}
brushZoom : Interaction row
brushZoom =
    preset "brush-zoom"


{-| Click a legend item to hide or show its series.
-}
legendToggle : Interaction row
legendToggle =
    preset "legend-toggle"


{-| Draw a control for each field beside the chart, to filter its rows. The fields
don't have to be ones the chart draws.
-}
filterControls : List (Field Category row) -> Interaction row
filterControls fields =
    Internal.Interaction
        { type_ = "filter-controls"
        , options = [ ( "fields", Encode.list (Internal.columnName >> Encode.string) fields ) ]
        , columns = List.map Internal.column fields
        }


{-| Tab into the chart and walk its titles, axes, legend and marks with the arrow
keys, with each one announced to screen readers.
-}
accessibleNavigation : Interaction row
accessibleNavigation =
    preset "accessible-navigation"


{-| Any of Flint's interaction presets, with its options:

    Interaction.custom "brush-x"
        [ ( "mode", Json.Encode.string "stateful" ) ]

-}
custom : String -> List ( String, Encode.Value ) -> Interaction row
custom type_ options =
    Internal.Interaction { type_ = type_, options = options, columns = [] }
