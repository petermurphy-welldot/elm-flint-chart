module Flint.Field exposing
    ( Field, Measure, Temporal, Category
    , number, quantity, count, amount, price, profit, temperature, score, rank, indexNumber
    , PercentScale(..), percentage, percentageChange
    , dateTime, date, yearMonth, year
    , category, name, status, country, state, city, region
    , maybe
    , title, unit, midpoint, lowerIsBetter
    , order, colors
    , custom
    )

{-| A field is one column of a chart: a name, a way to read its value from a
row, and what the value _means_.

    import Flint.Field as Field exposing (Field)

    type alias Sale =
        { month : String, revenue : Float, region : String }

    month : Field Field.Temporal Sale
    month =
        Field.yearMonth "Month" .month

    revenue : Field Field.Measure Sale
    revenue =
        Field.amount "Revenue" .revenue

Flint picks scales, formats, colours and baselines from the meaning, so choose
the most specific function that is true of your data.

The name identifies the column and is what axes and legends print. Two fields in
one chart with the same name are the same column, and the first one is used.

@docs Field, Measure, Temporal, Category


# Measures

@docs number, quantity, count, amount, price, profit, temperature, score, rank, indexNumber


## Percentages

@docs PercentScale, percentage, percentageChange


# Dates and times

@docs dateTime, date, yearMonth, year


# Categories

@docs category, name, status, country, state, city, region


# Missing values

@docs maybe


# Saying more

@docs title, unit, midpoint, lowerIsBetter
@docs order, colors


# Anything else

@docs custom

-}

import Flint.Internal as Internal
import Json.Encode as Encode
import Time


{-| A column read from a `row`. Its `kind` is [`Measure`](#Measure),
[`Temporal`](#Temporal) or [`Category`](#Category), so that, for example, a bar's
length can't be a category.
-}
type alias Field kind row =
    Internal.Field kind row


{-| A number to compare.
-}
type alias Measure =
    Internal.Measure


{-| A point or period in time.
-}
type alias Temporal =
    Internal.Temporal


{-| One of a set of names.
-}
type alias Category =
    Internal.Category


field : String -> (value -> Encode.Value) -> String -> (row -> value) -> Field kind row
field semanticType encode name_ value =
    Internal.Field
        { name = name_
        , semanticType = semanticType
        , title = Nothing
        , annotations = []
        , order = []
        , value = value >> encode
        }


{-| JSON has no NaN or Infinity, so they count as missing.
-}
encodeFloat : Float -> Encode.Value
encodeFloat value =
    if isNaN value || isInfinite value then
        Encode.null

    else
        Encode.float value



-- MEASURES


{-| A number whose values shouldn't be added up, or that nothing below describes.
-}
number : String -> (row -> Float) -> Field Measure row
number =
    field "Number" encodeFloat


{-| A quantity that adds up to a total, such as weight or distance.
-}
quantity : String -> (row -> Float) -> Field Measure row
quantity =
    field "Quantity" encodeFloat


{-| How many of something there are.
-}
count : String -> (row -> Int) -> Field Measure row
count =
    field "Count" Encode.int


{-| An amount of money, such as revenue. Give its currency with [`unit`](#unit).
-}
amount : String -> (row -> Float) -> Field Measure row
amount =
    field "Amount" encodeFloat


{-| The price of one thing. Give its currency with [`unit`](#unit).
-}
price : String -> (row -> Float) -> Field Measure row
price =
    field "Price" encodeFloat


{-| An amount that can be a gain or a loss.
-}
profit : String -> (row -> Float) -> Field Measure row
profit =
    field "Profit" encodeFloat


{-| A temperature. Its axis doesn't have to start at zero.
-}
temperature : String -> (row -> Float) -> Field Measure row
temperature =
    field "Temperature" encodeFloat


{-| A score on a fixed scale, given as its lowest and highest possible values.

    Field.score ( 1, 5 ) "Rating" .stars

-}
score : ( Float, Float ) -> String -> (row -> Float) -> Field Measure row
score ( low, high ) name_ value =
    field "Score" encodeFloat name_ value
        |> Internal.annotate "intrinsicDomain" (Encode.list Encode.float [ low, high ])


{-| A place in an order, where 1 is first and drawn at the top.
-}
rank : String -> (row -> Int) -> Field Measure row
rank =
    field "Rank" Encode.int


{-| A value against a base, such as a price index where 2015 is 100.
-}
indexNumber : String -> (row -> Float) -> Field Measure row
indexNumber =
    field "IndexNumber" encodeFloat


{-| How your data stores 45%: as `0.45` (`Fraction`) or as `45` (`Percent`).
-}
type PercentScale
    = Fraction
    | Percent


{-| A share of a whole.

    Field.percentage Field.Fraction "Turnout" .turnout

-}
percentage : PercentScale -> String -> (row -> Float) -> Field Measure row
percentage =
    percentField "Percentage"


{-| Growth or decline, in percent.
-}
percentageChange : PercentScale -> String -> (row -> Float) -> Field Measure row
percentageChange =
    percentField "PercentageChange"


percentField : String -> PercentScale -> String -> (row -> Float) -> Field Measure row
percentField semanticType scale name_ value =
    field semanticType encodeFloat name_ value
        |> Internal.annotate "percentScale"
            (Encode.string
                (case scale of
                    Fraction ->
                        "fraction"

                    Percent ->
                        "percent"
                )
            )



-- DATES AND TIMES


{-| A moment in time.
-}
dateTime : String -> (row -> Time.Posix) -> Field Temporal row
dateTime =
    field "DateTime" (Time.posixToMillis >> Encode.int)


{-| A day, as an ISO 8601 string such as `"2026-01-31"`.
-}
date : String -> (row -> String) -> Field Temporal row
date =
    field "Date" Encode.string


{-| A month of a year, as a string such as `"2026-01"`.
-}
yearMonth : String -> (row -> String) -> Field Temporal row
yearMonth =
    field "YearMonth" Encode.string


{-| A year, such as `2026`.
-}
year : String -> (row -> Int) -> Field Temporal row
year =
    field "Year" Encode.int



-- CATEGORIES


{-| One of a set of values that nothing below describes.
-}
category : String -> (row -> String) -> Field Category row
category =
    field "Category" Encode.string


{-| The name of a person, product or other single thing.
-}
name : String -> (row -> String) -> Field Category row
name =
    field "Name" Encode.string


{-| A state something is in, such as `"Open"` or `"Closed"`.
-}
status : String -> (row -> String) -> Field Category row
status =
    field "Status" Encode.string


{-| A country.
-}
country : String -> (row -> String) -> Field Category row
country =
    field "Country" Encode.string


{-| A state or province.
-}
state : String -> (row -> String) -> Field Category row
state =
    field "State" Encode.string


{-| A city.
-}
city : String -> (row -> String) -> Field Category row
city =
    field "City" Encode.string


{-| A part of the world, or of a country.
-}
region : String -> (row -> String) -> Field Category row
region =
    field "Region" Encode.string



-- MISSING VALUES


{-| A field some rows have no value for. Describe the value itself with
`identity`, and say where to find it:

    Field.maybe .revenue (Field.amount "Revenue" identity)

-}
maybe : (row -> Maybe value) -> Field kind value -> Field kind row
maybe get (Internal.Field column) =
    Internal.Field
        { name = column.name
        , semanticType = column.semanticType
        , title = column.title
        , annotations = column.annotations
        , order = column.order
        , value = get >> Maybe.map column.value >> Maybe.withDefault Encode.null
        }



-- SAYING MORE


{-| Print something other than the field's name on axes and legends.
-}
title : String -> Field kind row -> Field kind row
title text (Internal.Field column) =
    Internal.Field { column | title = Just text }


{-| The unit of a measure, such as `"USD"`, `"°C"`, `"kg"` or `"km/h"`.

    Field.amount "Revenue" .revenue
        |> Field.unit "USD"

-}
unit : String -> Field Measure row -> Field Measure row
unit text =
    Internal.annotate "unit" (Encode.string text)


{-| The value to compare against when this measure is a colour: values below and
above it get different hues.
-}
midpoint : Float -> Field Measure row -> Field Measure row
midpoint value =
    Internal.annotate "divergingMidpoint" (encodeFloat value)


{-| Low values are the good ones, as with costs, errors or delays. This decides
which end of a colour scale is the alarming one.
-}
lowerIsBetter : Field Measure row -> Field Measure row
lowerIsBetter =
    Internal.annotate "polarity" (Encode.string "lower-is-better")


{-| The order categories appear in. Values you leave out come after the ones you list.
Only the `VegaLite` backend always follows it.

    Field.category "Size" .size
        |> Field.order [ "Small", "Medium", "Large" ]

-}
order : List String -> Field Category row -> Field Category row
order values (Internal.Field column) =
    Internal.Field { column | order = values }


{-| Colours that belong to particular values, as CSS colours. Other values take
the theme's palette.

    Field.category "Party" .party
        |> Field.colors [ ( "Labour", "#e4003b" ), ( "Green", "#02a95b" ) ]

-}
colors : List ( String, String ) -> Field Category row -> Field Category row
colors values =
    Internal.annotate "colors"
        (Encode.object (List.map (Tuple.mapSecond Encode.string) values))



-- ANYTHING ELSE


{-| A field with any of
[Flint's semantic types](https://microsoft.github.io/flint-chart/). Annotate its
kind, because nothing here can check it:

    latitude : Field Field.Measure Quake
    latitude =
        Field.custom
            { name = "Latitude"
            , semanticType = "Latitude"
            , value = .latitude >> Json.Encode.float
            }

-}
custom : { name : String, semanticType : String, value : row -> Encode.Value } -> Field kind row
custom config =
    field config.semanticType identity config.name config.value
