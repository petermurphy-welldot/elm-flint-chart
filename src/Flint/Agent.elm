module Flint.Agent exposing
    ( Table, table
    , Field, measure, time, category, note
    , schema, decode
    )

{-| Let an AI agent choose the chart. You keep the rows; the agent only says which
chart to draw and which field goes where, in Flint's own `chart_spec` format.

    import Flint
    import Flint.Agent as Agent
    import Flint.Field as Field

    monthlySales : List Sale -> Agent.Table Sale
    monthlySales sales =
        Agent.table
            [ Agent.time (Field.yearMonth "Month" .month)
            , Agent.category (Field.region "Region" .region)
            , Agent.measure (Field.amount "Revenue" .revenue |> Field.unit "USD")
                |> Agent.note "Net of refunds."
            ]
            sales

1.  Send [`schema`](#schema) to your backend, which gives it to the model as the input
    schema of a tool.
2.  Give what the model answers to [`decode`](#decode).
3.  Draw the chart, or send the problems back to the model for another try.

An agent draws rows as they are and can't total them. If readers may ask about totals
too, make a second table of totals, and offer it as a second tool.


# Tables

@docs Table, table


# Fields

@docs Field, measure, time, category, note


# Talking to the agent

@docs schema, decode

-}

import Dict exposing (Dict)
import Flint exposing (Chart, Option, Supported)
import Flint.Field exposing (Category, Measure, Temporal)
import Flint.Internal as Internal exposing (Column)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Set



-- TABLES


{-| Rows an agent can chart, and the fields it can use.
-}
type Table row
    = Table (List (Field row)) (List row)


{-| Offer an agent some fields of your rows. It refers to a field by its name, so if
two have the same name, the second becomes `"Name (2)"`.
-}
table : List (Field row) -> List row -> Table row
table fields rows =
    let
        add : Field row -> List (Field row) -> List (Field row)
        add ((Field field) as original) before =
            let
                taken : List String
                taken =
                    List.map fieldName before

                column : Column row
                column =
                    field.column
            in
            if List.member column.name taken then
                before ++ [ Field { field | column = { column | name = Internal.freeName taken column.name } } ]

            else
                before ++ [ original ]
    in
    Table (List.foldl add [] fields) rows



-- FIELDS


{-| A field an agent can use.
-}
type Field row
    = Field { column : Column row, kind : Kind, note : Maybe String }


type Kind
    = Measure
    | Time
    | Category


{-| Offer a measure.
-}
measure : Flint.Field.Field Measure row -> Field row
measure =
    offer Measure


{-| Offer a date or time.
-}
time : Flint.Field.Field Temporal row -> Field row
time =
    offer Time


{-| Offer a category.
-}
category : Flint.Field.Field Category row -> Field row
category =
    offer Category


offer : Kind -> Flint.Field.Field kind row -> Field row
offer kind field =
    Field { column = Internal.column field, kind = kind, note = Nothing }


{-| Tell the agent something the name and meaning don't say.
-}
note : String -> Field row -> Field row
note sentence (Field field) =
    Field { field | note = Just sentence }


fieldName : Field row -> String
fieldName (Field { column }) =
    column.name


isMeasure : Field row -> Bool
isMeasure (Field { kind }) =
    kind == Measure


toFlint : Field row -> Flint.Field.Field kind row
toFlint (Field { column }) =
    Internal.Field column



-- RULES
--
-- Both the schema and the checks read these, so they can't disagree.


type ChartType
    = Bar
    | GroupedBar
    | StackedBar
    | Line
    | Scatter


chartTypes : List ChartType
chartTypes =
    [ Bar, GroupedBar, StackedBar, Line, Scatter ]


type alias Rules =
    { name : String
    , use : String
    , channels : List Channel
    , properties : List ( String, Property )
    , sorts : Bool
    }


type alias Channel =
    { name : String, accepts : Accepts, required : Bool }


type Accepts
    = AnyField
    | OnlyMeasures
    | NoMeasures


type Property
    = Flag
    | NumberBetween Float Float
    | OneOf (List String)


rulesOf : ChartType -> Rules
rulesOf chartType =
    let
        needs : String -> Accepts -> Channel
        needs name accepts =
            { name = name, accepts = accepts, required = True }

        allows : String -> Accepts -> Channel
        allows name accepts =
            { name = name, accepts = accepts, required = False }

        facets : List Channel
        facets =
            [ allows "column" NoMeasures, allows "row" NoMeasures ]

        valueLabels : ( String, Property )
        valueLabels =
            ( "showValueLabels", Flag )
    in
    case chartType of
        Bar ->
            { name = "Bar Chart"
            , use = "one bar for each category. Put the measure on y, or on x for horizontal bars"
            , channels = [ needs "x" AnyField, needs "y" AnyField, allows "color" AnyField ] ++ facets
            , properties = [ ( "cornerRadius", NumberBetween 0 15 ), valueLabels ]
            , sorts = True
            }

        GroupedBar ->
            { name = "Grouped Bar Chart"
            , use = "bars side by side, one for each group within each category"
            , channels = [ needs "x" AnyField, needs "y" AnyField, needs "group" NoMeasures ] ++ facets
            , properties = [ valueLabels ]
            , sorts = True
            }

        StackedBar ->
            { name = "Stacked Bar Chart"
            , use = "bars split into segments by color, for measures that add up to a total"
            , channels =
                [ needs "x" AnyField, needs "y" AnyField, needs "color" NoMeasures, allows "detail" NoMeasures ]
                    ++ facets
            , properties = [ ( "stackMode", OneOf [ "normalize" ] ), valueLabels ]
            , sorts = True
            }

        Line ->
            { name = "Line Chart"
            , use = "change along x, with a line for each color, strokeDash or detail. The measure goes on y"
            , channels =
                [ needs "x" AnyField
                , needs "y" OnlyMeasures
                , allows "color" NoMeasures
                , allows "strokeDash" NoMeasures
                , allows "detail" NoMeasures
                ]
                    ++ facets
            , properties =
                [ ( "interpolate", OneOf [ "monotone", "step", "step-before", "step-after" ] )
                , ( "showPoints", Flag )
                , valueLabels
                ]
            , sorts = False
            }

        Scatter ->
            { name = "Scatter Plot"
            , use = "a point for each row, to compare two measures"
            , channels =
                [ needs "x" AnyField
                , needs "y" AnyField
                , allows "color" AnyField
                , allows "size" OnlyMeasures
                , allows "shape" NoMeasures
                ]
                    ++ facets
            , properties = [ ( "opacity", NumberBetween 0 1 ), valueLabels ]
            , sorts = False
            }


accepted : Accepts -> List (Field row) -> List (Field row)
accepted accepts =
    case accepts of
        AnyField ->
            identity

        OnlyMeasures ->
            List.filter isMeasure

        NoMeasures ->
            List.filter (not << isMeasure)



-- SCHEMA


{-| A JSON Schema of the answers the agent can give, with instructions in its
descriptions.

It says what each field means, how many rows there are and how many distinct values
each field has. It never contains a value from your rows.

A schema can't express every rule in a form all models accept, so [`decode`](#decode)
checks more than this.

-}
schema : Table row -> Encode.Value
schema ((Table fields _) as table_) =
    let
        allRules : List Rules
        allRules =
            List.map rulesOf chartTypes

        channelNames : List String
        channelNames =
            unique (List.concatMap (.channels >> List.map .name) allRules)

        channelSchemas : List ( String, Encode.Value )
        channelSchemas =
            List.filterMap
                (\name ->
                    case unique (List.concatMap (acceptedNames name) allRules) of
                        [] ->
                            Nothing

                        names ->
                            Just ( name, channelSchema name names )
                )
                channelNames

        acceptedNames : String -> Rules -> List String
        acceptedNames name rules =
            rules.channels
                |> List.filter (\channel -> channel.name == name)
                |> List.concatMap (\channel -> List.map fieldName (accepted channel.accepts fields))
    in
    object (describeTable table_)
        [ "chartType", "encodings" ]
        [ ( "chartType"
          , Encode.object
                [ ( "type", Encode.string "string" )
                , ( "enum", Encode.list (.name >> Encode.string) allRules )
                , ( "description", Encode.string (String.join "\n" (List.map describeRules allRules)) )
                ]
          )
        , ( "title", text "A short title that says what the chart shows, such as \"Revenue by month\". You have not seen the values, so don't claim what they say." )
        , ( "subtitle", text "What is measured, and in what units. Leave it out if the title says enough." )
        , ( "encodings"
          , object "Which field goes on which channel. column and row draw a small chart for each value."
                [ "x", "y" ]
                channelSchemas
          )
        , ( "chartProperties"
          , object "Options. Leave them out unless asked for."
                []
                (allRules
                    |> List.concatMap .properties
                    |> Dict.fromList
                    |> Dict.toList
                    |> List.map (\( name, property ) -> ( name, propertySchema (chartsWith name allRules) property ))
                )
          )
        ]


object : String -> List String -> List ( String, Encode.Value ) -> Encode.Value
object description requiredKeys properties =
    Encode.object
        [ ( "type", Encode.string "object" )
        , ( "description", Encode.string description )
        , ( "properties", Encode.object properties )
        , ( "required", Encode.list Encode.string requiredKeys )
        , ( "additionalProperties", Encode.bool False )
        ]


text : String -> Encode.Value
text description =
    Encode.object [ ( "type", Encode.string "string" ), ( "description", Encode.string description ) ]


channelSchema : String -> List String -> Encode.Value
channelSchema name names =
    let
        sorting : List ( String, Encode.Value )
        sorting =
            case otherAxis name of
                Just other ->
                    [ ( "sortBy"
                      , Encode.object
                            [ ( "type", Encode.string "string" )
                            , ( "enum", Encode.list Encode.string [ other ] )
                            , ( "description", Encode.string ("Bar charts only, on the axis that is not the measure: order the bars by the measure on " ++ other ++ ".") )
                            ]
                      )
                    , ( "sortOrder"
                      , Encode.object
                            [ ( "type", Encode.string "string" )
                            , ( "enum", Encode.list Encode.string [ "ascending", "descending" ] )
                            , ( "description", Encode.string "Goes with sortBy." )
                            ]
                      )
                    ]

                Nothing ->
                    []
    in
    Encode.object
        [ ( "type", Encode.string "object" )
        , ( "properties"
          , Encode.object
                (( "field"
                 , Encode.object [ ( "type", Encode.string "string" ), ( "enum", Encode.list Encode.string names ) ]
                 )
                    :: sorting
                )
          )
        , ( "required", Encode.list Encode.string [ "field" ] )
        , ( "additionalProperties", Encode.bool False )
        ]


propertySchema : String -> Property -> Encode.Value
propertySchema charts property =
    Encode.object
        (( "description", Encode.string ("For: " ++ charts ++ ".") )
            :: (case property of
                    Flag ->
                        [ ( "type", Encode.string "boolean" ) ]

                    NumberBetween low high ->
                        [ ( "type", Encode.string "number" )
                        , ( "minimum", Encode.float low )
                        , ( "maximum", Encode.float high )
                        ]

                    OneOf choices ->
                        [ ( "type", Encode.string "string" ), ( "enum", Encode.list Encode.string choices ) ]
               )
        )


chartsWith : String -> List Rules -> String
chartsWith property =
    List.filter (.properties >> List.any (\( name, _ ) -> name == property))
        >> List.map .name
        >> String.join ", "


describeTable : Table row -> String
describeTable (Table fields rows) =
    String.join "\n"
        ([ "Draws a chart of a table with " ++ plural (List.length rows) "row" ++ "."
         , "Rows are drawn as they are, never added up. In every chart but a Scatter Plot, each bar, segment or line point has to come from one row, so use enough fields to tell the rows apart."
         , "Fields:"
         ]
            ++ List.map (describeField rows) fields
        )


describeField : List row -> Field row -> String
describeField rows (Field ({ column, kind } as field)) =
    let
        annotation : String -> Decoder String -> Maybe String
        annotation key decoder =
            column.annotations
                |> List.filter (\( name, _ ) -> name == key)
                |> List.head
                |> Maybe.andThen (Tuple.second >> Decode.decodeValue decoder >> Result.toMaybe)

        distinct : Int
        distinct =
            rows
                |> List.map (column.value >> Encode.encode 0)
                |> List.filter ((/=) "null")
                |> Set.fromList
                |> Set.size

        facts : List String
        facts =
            List.filterMap identity
                [ Just
                    (case kind of
                        Measure ->
                            "measure"

                        Time ->
                            "time"

                        Category ->
                            "category"
                    )
                , Just column.semanticType
                , Maybe.map (\title -> "shown as \"" ++ title ++ "\"") column.title
                , annotation "unit" (Decode.map (\unit -> "in " ++ unit) Decode.string)
                , annotation "polarity" (Decode.succeed "lower is better")
                , Just (plural distinct "distinct value")
                ]
    in
    "- "
        ++ column.name
        ++ ": "
        ++ String.join ", " facts
        ++ "."
        ++ (case field.note of
                Just words ->
                    " " ++ words

                Nothing ->
                    ""
           )


describeRules : Rules -> String
describeRules rules =
    let
        named : Bool -> String
        named isRequired =
            rules.channels
                |> List.filter (\channel -> channel.required == isRequired)
                |> List.map .name
                |> String.join ", "
    in
    rules.name ++ ": " ++ rules.use ++ ". Needs " ++ named True ++ "; can use " ++ named False ++ "."



-- DECODE


{-| Turn the agent's answer into a chart, or into a list of what is wrong with it.

The problems are written for the agent: send them back and let it try again. They
don't contain values from your rows. Nothing is repaired or guessed, so a chart you
get is the one the agent asked for.

    case Agent.decode (monthlySales sales) answer of
        Ok chart ->
            chart
                |> Flint.withTheme Theme.economist
                |> Flint.view []

        Err problems ->
            viewProblems problems

To save a chart, keep the agent's JSON and decode it again with the rows of the day.

-}
decode : Table row -> Decode.Value -> Result (List String) (Chart row)
decode (Table fields rows) answer =
    members "The answer" answer
        |> Result.andThen
            (\given ->
                let
                    chartType : Checked ChartType
                    chartType =
                        required "chartType" given |> Result.andThen decodeChartType

                    rules : Maybe Rules
                    rules =
                        chartType |> Result.toMaybe |> Maybe.map rulesOf

                    encodings : Checked (Bindings row)
                    encodings =
                        required "encodings" given |> Result.andThen (decodeBindings fields rules)

                    properties : Checked (List ( String, Encode.Value ))
                    properties =
                        Dict.get "chartProperties" given
                            |> Maybe.map (decodeProperties rules)
                            |> Maybe.withDefault (Ok [])
                in
                Ok Request
                    |> also chartType
                    |> also encodings
                    |> also properties
                    |> also (optionalText "title" given)
                    |> also (optionalText "subtitle" given)
                    |> alsoCheck (onlyKeys "The answer" [ "chartType", "title", "subtitle", "encodings", "chartProperties" ] given)
            )
        |> Result.andThen (toChart fields rows)


type alias Request row =
    { chartType : ChartType
    , bindings : Bindings row
    , properties : List ( String, Encode.Value )
    , title : Maybe String
    , subtitle : Maybe String
    }


type alias Checked a =
    Result (List String) a


type alias Bindings row =
    Dict String (Binding row)


type alias Binding row =
    { field : Field row, sort : Maybe Flint.Direction }


{-| Like `Result.map2 (|>)`, but keeps the problems of both.
-}
also : Checked a -> Checked (a -> b) -> Checked b
also checked build =
    case ( build, checked ) of
        ( Ok toB, Ok a ) ->
            Ok (toB a)

        ( Ok _, Err problems ) ->
            Err problems

        ( Err problems, Ok _ ) ->
            Err problems

        ( Err before, Err problems ) ->
            Err (before ++ problems)


alsoCheck : List String -> Checked a -> Checked a
alsoCheck problems checked =
    case ( checked, problems ) of
        ( _, [] ) ->
            checked

        ( Ok _, _ ) ->
            Err problems

        ( Err before, _ ) ->
            Err (before ++ problems)


all : List (Checked a) -> Checked (List a)
all =
    List.foldl (\checked list -> Ok (\before a -> before ++ [ a ]) |> also list |> also checked) (Ok [])


{-| The keys of an object. Some models write `null` for what they leave out.
-}
members : String -> Decode.Value -> Checked (Dict String Decode.Value)
members path value =
    Decode.decodeValue (Decode.dict (Decode.nullable Decode.value)) value
        |> Result.map (Dict.toList >> List.filterMap (\( key, member ) -> Maybe.map (Tuple.pair key) member) >> Dict.fromList)
        |> Result.mapError (\_ -> [ path ++ " has to be a JSON object." ])


required : String -> Dict String Decode.Value -> Checked Decode.Value
required key given =
    Dict.get key given |> Result.fromMaybe [ key ++ " is missing." ]


onlyKeys : String -> List String -> Dict String a -> List String
onlyKeys path allowed given =
    Dict.keys given
        |> List.filter (\key -> not (List.member key allowed))
        |> List.map (\key -> path ++ " can't have \"" ++ key ++ "\". It can have: " ++ String.join ", " allowed ++ ".")


optionalText : String -> Dict String Decode.Value -> Checked (Maybe String)
optionalText key given =
    case Dict.get key given of
        Nothing ->
            Ok Nothing

        Just value ->
            Decode.decodeValue Decode.string value
                |> Result.map Just
                |> Result.mapError (\_ -> [ key ++ " has to be a string." ])


{-| One of a list, by name.
-}
choose : String -> List ( String, a ) -> Decode.Value -> Checked a
choose path choices value =
    let
        expected : String
        expected =
            case choices of
                [ ( only, _ ) ] ->
                    path ++ " can only be \"" ++ only ++ "\"."

                _ ->
                    path ++ " has to be one of: " ++ String.join ", " (List.map Tuple.first choices) ++ "."
    in
    case Decode.decodeValue Decode.string value of
        Ok name ->
            choices
                |> List.filter (\( choice, _ ) -> choice == name)
                |> List.head
                |> Maybe.map Tuple.second
                |> Result.fromMaybe [ expected ++ " There is no \"" ++ name ++ "\"." ]

        Err _ ->
            Err [ expected ]


decodeChartType : Decode.Value -> Checked ChartType
decodeChartType =
    choose "chartType" (List.map (\chartType -> ( (rulesOf chartType).name, chartType )) chartTypes)


{-| Without rules, because the chart type is wrong, this still finds wrong fields.
-}
decodeBindings : List (Field row) -> Maybe Rules -> Decode.Value -> Checked (Bindings row)
decodeBindings fields rules value =
    let
        channels : List Channel
        channels =
            case rules of
                Just known_ ->
                    known_.channels

                Nothing ->
                    List.concatMap (rulesOf >> .channels) chartTypes
                        |> List.map (\channel -> { channel | accepts = AnyField, required = False })

        sorts : Bool
        sorts =
            rules |> Maybe.map .sorts |> Maybe.withDefault True

        place : String
        place =
            case rules of
                Just { name } ->
                    "The encodings of a " ++ name

                Nothing ->
                    "encodings"

        missing : Dict String Decode.Value -> List String
        missing given =
            channels
                |> List.filter (\channel -> channel.required && not (Dict.member channel.name given))
                |> List.map (\channel -> place ++ " need " ++ channel.name ++ ".")

        known : Dict String Decode.Value -> List (Checked ( String, Binding row ))
        known given =
            unique (List.map .name channels)
                |> List.filterMap
                    (\name ->
                        Maybe.map2
                            (\channel encoding -> decodeBinding fields sorts channel encoding |> Result.map (Tuple.pair name))
                            (channels |> List.filter (\channel -> channel.name == name) |> List.head)
                            (Dict.get name given)
                    )
    in
    members "encodings" value
        |> Result.andThen
            (\given ->
                all (known given)
                    |> alsoCheck (missing given)
                    |> alsoCheck (onlyKeys place (unique (List.map .name channels)) given)
                    |> Result.map Dict.fromList
            )


decodeBinding : List (Field row) -> Bool -> Channel -> Decode.Value -> Checked (Binding row)
decodeBinding fields sorts channel value =
    let
        path : String
        path =
            "encodings." ++ channel.name

        sortAxis : Maybe String
        sortAxis =
            if sorts then
                otherAxis channel.name

            else
                Nothing

        field : Dict String Decode.Value -> Checked (Field row)
        field given =
            Dict.get "field" given
                |> Result.fromMaybe [ path ++ ".field is missing." ]
                |> Result.andThen
                    (choose (path ++ ".field") (List.map (\field_ -> ( fieldName field_, field_ )) fields))
                |> Result.andThen
                    (\field_ ->
                        if List.isEmpty (accepted channel.accepts [ field_ ]) then
                            Err [ path ++ " " ++ wants channel.accepts ++ ", which " ++ fieldName field_ ++ " isn't." ]

                        else
                            Ok field_
                    )
    in
    members path value
        |> Result.andThen
            (\given ->
                case sortAxis of
                    Just axis ->
                        Ok Binding
                            |> also (field given)
                            |> also (decodeSort path axis given)
                            |> alsoCheck (onlyKeys path [ "field", "sortBy", "sortOrder" ] given)

                    Nothing ->
                        Ok (\field_ -> Binding field_ Nothing)
                            |> also (field given)
                            |> alsoCheck (onlyKeys path [ "field" ] given)
            )


wants : Accepts -> String
wants accepts =
    case accepts of
        AnyField ->
            "takes a field"

        OnlyMeasures ->
            "needs a measure"

        NoMeasures ->
            "needs a category or a time"


otherAxis : String -> Maybe String
otherAxis channel =
    case channel of
        "x" ->
            Just "y"

        "y" ->
            Just "x"

        _ ->
            Nothing


decodeSort : String -> String -> Dict String Decode.Value -> Checked (Maybe Flint.Direction)
decodeSort path axis given =
    case ( Dict.get "sortBy" given, Dict.get "sortOrder" given ) of
        ( Nothing, Nothing ) ->
            Ok Nothing

        ( Just by, Just order ) ->
            Ok (\() direction -> Just direction)
                |> also (choose (path ++ ".sortBy") [ ( axis, () ) ] by)
                |> also
                    (choose (path ++ ".sortOrder")
                        [ ( "ascending", Flint.Ascending ), ( "descending", Flint.Descending ) ]
                        order
                    )

        _ ->
            Err [ path ++ " needs both sortBy and sortOrder, or neither." ]


decodeProperties : Maybe Rules -> Decode.Value -> Checked (List ( String, Encode.Value ))
decodeProperties rules value =
    let
        ( place, properties ) =
            case rules of
                Just known ->
                    ( "The chartProperties of a " ++ known.name, known.properties )

                Nothing ->
                    ( "chartProperties", List.concatMap (rulesOf >> .properties) chartTypes )

        check : ( String, Property ) -> Decode.Value -> Checked ( String, Encode.Value )
        check ( name, property ) given =
            decodeProperty ("chartProperties." ++ name) property given
                |> Result.map (Tuple.pair name)
    in
    members "chartProperties" value
        |> Result.andThen
            (\given ->
                Dict.toList (Dict.fromList properties)
                    |> List.filterMap (\( name, property ) -> Maybe.map (check ( name, property )) (Dict.get name given))
                    |> all
                    |> alsoCheck (onlyKeys place (unique (List.map Tuple.first properties)) given)
            )


decodeProperty : String -> Property -> Decode.Value -> Checked Encode.Value
decodeProperty path property value =
    case property of
        Flag ->
            Decode.decodeValue Decode.bool value
                |> Result.map Encode.bool
                |> Result.mapError (\_ -> [ path ++ " has to be true or false." ])

        NumberBetween low high ->
            case Decode.decodeValue Decode.float value |> Result.map (\number -> ( number, number >= low && number <= high )) of
                Ok ( number, True ) ->
                    Ok (Encode.float number)

                _ ->
                    Err [ path ++ " has to be a number from " ++ String.fromFloat low ++ " to " ++ String.fromFloat high ++ "." ]

        OneOf choices ->
            choose path (List.map (\choice -> ( choice, Encode.string choice )) choices) value



-- TO A CHART


toChart : List (Field row) -> List row -> Request row -> Checked (Chart row)
toChart fields rows { chartType, bindings, properties, title, subtitle } =
    let
        name : String
        name =
            (rulesOf chartType).name

        bound : String -> Checked (Field row)
        bound channel =
            Dict.get channel bindings
                |> Maybe.map .field
                |> Result.fromMaybe [ "The encodings of a " ++ name ++ " need " ++ channel ++ "." ]

        options : List ( String, Flint.Field.Field kind row -> Option supports row ) -> List (Option supports row)
        options channels =
            List.filterMap
                (\( channel, toOption ) -> Dict.get channel bindings |> Maybe.map (.field >> toFlint >> toOption))
                channels
                ++ List.map (\( key, value ) -> Flint.property key value) properties

        ownRow : String -> List String -> Field row -> Field row -> Chart row -> Checked (Chart row)
        ownRow mark channels position value chart =
            checkOneRowEach
                { chart = name
                , mark = mark
                , by = position :: List.filterMap (\channel -> Dict.get channel bindings |> Maybe.map .field) channels
                , value = value
                }
                fields
                rows
                |> Result.map (\() -> chart)
    in
    (case chartType of
        Bar ->
            barAxes name bindings
                |> Result.andThen
                    (\axes ->
                        Flint.bar { category = toFlint axes.category, value = toFlint axes.value }
                            (barOptions axes ++ options (( "color", Flint.color ) :: panels))
                            rows
                            |> ownRow "bar" [ "column", "row" ] axes.category axes.value
                    )

        GroupedBar ->
            Result.map2 Tuple.pair (barAxes name bindings) (bound "group")
                |> Result.andThen
                    (\( axes, group ) ->
                        Flint.groupedBar
                            { category = toFlint axes.category, value = toFlint axes.value, series = toFlint group }
                            (barOptions axes ++ options panels)
                            rows
                            |> ownRow "bar" [ "group", "column", "row" ] axes.category axes.value
                    )

        StackedBar ->
            Result.map2 Tuple.pair (barAxes name bindings) (bound "color")
                |> Result.andThen
                    (\( axes, color ) ->
                        Flint.stackedBar
                            { category = toFlint axes.category, value = toFlint axes.value, series = toFlint color }
                            (barOptions axes ++ options (( "detail", Flint.detail ) :: panels))
                            rows
                            |> ownRow "segment" [ "color", "detail", "column", "row" ] axes.category axes.value
                    )

        Line ->
            Result.map2 Tuple.pair (bound "x") (bound "y")
                |> Result.andThen
                    (\( x, y ) ->
                        Flint.line { x = toFlint x, y = toFlint y }
                            (options ([ ( "color", Flint.color ), ( "strokeDash", Flint.dash ), ( "detail", Flint.detail ) ] ++ panels))
                            rows
                            |> ownRow "line point" [ "color", "strokeDash", "detail", "column", "row" ] x y
                    )

        Scatter ->
            Result.map2
                (\x y ->
                    Flint.scatter { x = toFlint x, y = toFlint y }
                        (options ([ ( "color", Flint.color ), ( "size", Flint.size ), ( "shape", Flint.shape ) ] ++ panels))
                        rows
                )
                (bound "x")
                (bound "y")
    )
        |> Result.map (withMaybe Flint.withTitle title >> withMaybe Flint.withSubtitle subtitle)


panels : List ( String, Flint.Field.Field kind row -> Option { supports | facets : Supported } row )
panels =
    [ ( "column", Flint.columns ), ( "row", Flint.rows ) ]


withMaybe : (a -> b -> b) -> Maybe a -> b -> b
withMaybe with maybe value =
    case maybe of
        Just a ->
            with a value

        Nothing ->
            value


type alias BarAxes row =
    { category : Field row, value : Field row, horizontal : Bool, sort : Maybe Flint.Direction }


barAxes : String -> Bindings row -> Checked (BarAxes row)
barAxes name bindings =
    let
        axes : Bool -> Binding row -> Binding row -> Checked (BarAxes row)
        axes horizontal along value =
            if value.sort == Nothing then
                Ok { category = along.field, value = value.field, horizontal = horizontal, sort = along.sort }

            else
                Err [ "Only the axis that is not the measure can have sortBy and sortOrder." ]
    in
    case ( Dict.get "x" bindings, Dict.get "y" bindings ) of
        ( Just x, Just y ) ->
            case ( isMeasure x.field, isMeasure y.field ) of
                ( False, True ) ->
                    axes False x y

                ( True, False ) ->
                    axes True y x

                _ ->
                    Err [ "A " ++ name ++ " needs a measure on one of x and y, and a category or a time on the other." ]

        _ ->
            Err [ "The encodings of a " ++ name ++ " need x and y." ]


barOptions : BarAxes row -> List (Option { supports | bars : Supported } row)
barOptions { horizontal, sort } =
    List.filterMap identity
        [ if horizontal then
            Just Flint.horizontal

          else
            Nothing
        , Maybe.map Flint.sortBars sort
        ]


{-| Flint stacks or zigzags rows that land on one mark, without a warning.
-}
checkOneRowEach :
    { chart : String, mark : String, by : List (Field row), value : Field row }
    -> List (Field row)
    -> List row
    -> Checked ()
checkOneRowEach { chart, mark, by, value } fields rows =
    let
        read : Field row -> row -> String
        read (Field { column }) row =
            Encode.encode 0 (column.value row)

        most : Int
        most =
            rows
                |> List.filter (\row -> read value row /= "null")
                |> List.foldl
                    (\row -> Dict.update (List.map (\field -> read field row) by) (Maybe.withDefault 0 >> (+) 1 >> Just))
                    Dict.empty
                |> Dict.values
                |> List.maximum
                |> Maybe.withDefault 0

        usedNames : List String
        usedNames =
            unique (List.map fieldName by)

        unused : List String
        unused =
            accepted NoMeasures fields
                |> List.map fieldName
                |> List.filter (\name -> not (List.member name usedNames))
    in
    if most <= 1 then
        Ok ()

    else
        Err
            [ "As many as "
                ++ String.fromInt most
                ++ " rows share one "
                ++ mark
                ++ " of this "
                ++ chart
                ++ ", because only "
                ++ String.join " and " usedNames
                ++ " tells them apart. Each "
                ++ mark
                ++ " has to come from one row, and rows can't be added up. "
                ++ (if List.isEmpty unused then
                        "Choose another chart."

                    else
                        "Also use " ++ String.join " or " unused ++ ", on a channel or in a chart that separates them, or choose another chart."
                   )
            ]



-- HELPERS


unique : List comparable -> List comparable
unique =
    List.foldl
        (\item before ->
            if List.member item before then
                before

            else
                before ++ [ item ]
        )
        []


plural : Int -> String -> String
plural number noun =
    if number == 1 then
        "1 " ++ noun

    else
        String.fromInt number ++ " " ++ noun ++ "s"
