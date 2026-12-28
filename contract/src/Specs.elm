port module Specs exposing (main)

{-| Specs that between them use every name this package sends to Flint. Elm can't
check those names, so contract.test.js has Flint check them.
-}

import Flint exposing (Chart)
import Flint.Agent as Agent
import Flint.Field as Field exposing (Field)
import Flint.Interaction as Interaction
import Flint.Theme as Theme
import Json.Decode as Decode
import Json.Encode as Encode
import Time


port specs : Encode.Value -> Cmd msg


main : Program () () ()
main =
    Platform.worker
        { init =
            \_ ->
                ( ()
                , specs
                    (Encode.object
                        (List.map (Tuple.mapSecond Flint.encode) charts
                            ++ List.map (\json -> ( "agent " ++ json, fromAgent json )) answers
                        )
                    )
                )
        , update = \_ _ -> ( (), Cmd.none )
        , subscriptions = \_ -> Sub.none
        }


type alias Row =
    { label : String, group : String, x : Float, y : Float, n : Int }


rows : List Row
rows =
    [ Row "a" "g" 0.1 1.5 1
    , Row "b" "g" 0.4 4.5 2
    , Row "c" "g" 0.8 2.5 3
    , Row "a" "h" 0.3 3.5 4
    , Row "b" "h" 0.2 0.5 5
    , Row "c" "h" 0.6 5.0 6
    ]


label : Field Field.Category Row
label =
    Field.category "Label" .label


group : Field Field.Category Row
group =
    Field.category "Group" .group


y : Field Field.Measure Row
y =
    Field.quantity "Y" .y


charts : List ( String, Chart Row )
charts =
    List.concat
        [ [ ( "bar", Flint.bar { category = label, value = y } [ Flint.color group, Flint.cornerRadius 3, Flint.valueLabels True ] rows )
          , ( "bar, horizontal and sorted", Flint.bar { category = label, value = y } [ Flint.horizontal, Flint.sortBars Flint.Ascending, Flint.detail group ] rows )
          , ( "grouped bar", Flint.groupedBar { category = label, value = y, series = group } [ Flint.sortBars Flint.Descending ] rows )
          , ( "stacked bar", Flint.stackedBar { category = label, value = y, series = group } [ Flint.normalize ] rows )
          , ( "line", Flint.line { x = label, y = y } [ Flint.color group, Flint.dash group, Flint.showPoints ] rows )
          , ( "scatter", Flint.scatter { x = Field.number "X" .x, y = y } [ Flint.color group, Flint.shape group, Flint.size y, Flint.detail label, Flint.markOpacity 0.5 ] rows )
          , ( "facets", Flint.scatter { x = Field.number "X" .x, y = y } [ Flint.columns label, Flint.rows group ] rows )
          , ( "custom", Flint.custom "Heatmap" [ Flint.channel "x" label, Flint.channel "y" group, Flint.color y ] rows )
          , ( "a colour that can be good or bad", Flint.scatter { x = label, y = y } [ Flint.color (Field.profit "F" (\row -> row.y - 2) |> Field.lowerIsBetter) ] rows )
          , ( "colours of a series", Flint.bar { category = label, value = y } [ Flint.color (group |> Field.colors [ ( "g", "#ff0000" ) ]) ] rows )
          , ( "growth past 100%", Flint.scatter { x = label, y = Field.percentageChange Field.Fraction "F" .y } [] rows )
          , ( "words and sizes"
            , Flint.bar { category = label |> Field.title "Shown label", value = y } [] rows
                |> Flint.withTitle "Title"
                |> Flint.withSubtitle "Subtitle"
                |> Flint.withSource "Source"
                |> Flint.withSize { width = 300, height = 200 }
                |> Flint.withMaxSize { width = 400, height = 300 }
            )
          ]
        , List.map (\( name, curve ) -> ( "curve " ++ name, Flint.line { x = label, y = y } [ Flint.color group, Flint.curve curve ] rows ))
            [ ( "monotone", Flint.Monotone ), ( "step", Flint.Step ), ( "before", Flint.StepBefore ), ( "after", Flint.StepAfter ) ]
        , List.map (\( name, field ) -> ( "measure " ++ name, Flint.scatter { x = Field.number "X" .x, y = field } [] rows ))
            [ ( "number", Field.number "F" .y )
            , ( "quantity", Field.quantity "F" .y |> Field.unit "kg" )
            , ( "count", Field.count "F" .n )
            , ( "amount", Field.amount "F" .y |> Field.unit "USD" )
            , ( "price", Field.price "F" .y )
            , ( "profit", Field.profit "F" .y |> Field.midpoint 1 |> Field.lowerIsBetter )
            , ( "temperature", Field.temperature "F" .y |> Field.unit "°C" )
            , ( "score", Field.score ( 0, 5 ) "F" .y )
            , ( "rank", Field.rank "F" .n )
            , ( "indexNumber", Field.indexNumber "F" .y )
            , ( "percentage", Field.percentage Field.Fraction "F" .x )
            , ( "percentageChange", Field.percentageChange Field.Percent "F" .y )
            , ( "missing", Field.maybe (always Nothing) (Field.quantity "F" identity) )
            ]
        , List.map (\( name, field ) -> ( "time " ++ name, Flint.line { x = field, y = y } [] rows ))
            [ ( "dateTime", Field.dateTime "F" (.n >> (*) 86400000 >> Time.millisToPosix) )
            , ( "date", Field.date "F" (\row -> "2026-01-0" ++ String.fromInt row.n) )
            , ( "yearMonth", Field.yearMonth "F" (\row -> "2026-0" ++ String.fromInt row.n) )
            , ( "year", Field.year "F" (\row -> 2020 + row.n) )
            ]
        , List.map (\( name, field ) -> ( "category " ++ name, Flint.bar { category = field, value = y } [] rows ))
            [ ( "category", Field.category "F" .label |> Field.order [ "c", "b", "a" ] |> Field.colors [ ( "a", "#ff0000" ) ] )
            , ( "name", Field.name "F" .label )
            , ( "status", Field.status "F" .label )
            , ( "country", Field.country "F" .label )
            , ( "state", Field.state "F" .label )
            , ( "city", Field.city "F" .label )
            , ( "region", Field.region "F" .label )
            ]
        , List.map (\( name, theme ) -> ( "theme " ++ name, Flint.bar { category = label, value = y } [] rows |> Flint.withTheme theme ))
            [ ( "apple", Theme.apple )
            , ( "bbc", Theme.bbc )
            , ( "cartoon", Theme.cartoon )
            , ( "datawrapper", Theme.datawrapper )
            , ( "deStijl", Theme.deStijl )
            , ( "economist", Theme.economist )
            , ( "material", Theme.material )
            , ( "mckinsey", Theme.mckinsey )
            , ( "nature", Theme.nature )
            , ( "newYorkTimes", Theme.newYorkTimes )
            , ( "pop", Theme.pop )
            , ( "powerBi", Theme.powerBi )
            , ( "powerBiLight", Theme.powerBiLight )
            , ( "swiss", Theme.swiss )
            , ( "custom", Theme.custom (Encode.object [ ( "extends", Encode.string "economist" ), ( "id", Encode.string "ours" ) ]) )
            ]
        , List.map
            (\( name, interaction ) ->
                ( "interaction " ++ name
                , Flint.line { x = Field.yearMonth "Month" (\row -> "2026-0" ++ String.fromInt row.n), y = y } [ Flint.color group ] rows
                    |> Flint.withInteractions [ interaction ]
                )
            )
            [ ( "clickHighlight", Interaction.clickHighlight )
            , ( "hoverGroup", Interaction.hoverGroup group )
            , ( "inspectIndex", Interaction.inspectIndex )
            , ( "select", Interaction.select )
            , ( "brushX", Interaction.brushX )
            , ( "brushY", Interaction.brushY )
            , ( "navigate", Interaction.navigate )
            , ( "brushZoom", Interaction.brushZoom )
            , ( "legendToggle", Interaction.legendToggle )
            , ( "filterControls", Interaction.filterControls [ label ] )
            , ( "accessibleNavigation", Interaction.accessibleNavigation )
            ]
        ]


{-| Answers an agent could give, which between them use every channel and option it
is offered. One that Elm rejects comes out as its problems, which Flint then rejects.
-}
answers : List String
answers =
    [ """{"chartType": "Bar Chart", "title": "T", "subtitle": "S", "encodings": {"x": {"field": "Label", "sortBy": "y", "sortOrder": "descending"}, "y": {"field": "Y"}, "color": {"field": "Y"}, "column": {"field": "Group"}}, "chartProperties": {"cornerRadius": 3, "showValueLabels": true}}"""
    , """{"chartType": "Bar Chart", "encodings": {"y": {"field": "Label", "sortBy": "x", "sortOrder": "ascending"}, "x": {"field": "Y"}, "row": {"field": "Group"}}}"""
    , """{"chartType": "Grouped Bar Chart", "encodings": {"x": {"field": "Label"}, "y": {"field": "Y"}, "group": {"field": "Group"}}}"""
    , """{"chartType": "Stacked Bar Chart", "encodings": {"x": {"field": "Label"}, "y": {"field": "Y"}, "color": {"field": "Group"}, "detail": {"field": "Group"}}, "chartProperties": {"stackMode": "normalize"}}"""
    , """{"chartType": "Line Chart", "encodings": {"x": {"field": "Label"}, "y": {"field": "Y"}, "color": {"field": "Group"}, "strokeDash": {"field": "Group"}}, "chartProperties": {"interpolate": "monotone", "showPoints": true}}"""
    , """{"chartType": "Line Chart", "encodings": {"x": {"field": "Label"}, "y": {"field": "Y"}, "detail": {"field": "Group"}}}"""
    , """{"chartType": "Scatter Plot", "encodings": {"x": {"field": "X"}, "y": {"field": "Y"}, "color": {"field": "Group"}, "size": {"field": "Y"}, "shape": {"field": "Group"}}, "chartProperties": {"opacity": 0.5}}"""
    ]


fromAgent : String -> Encode.Value
fromAgent json =
    Decode.decodeString Decode.value json
        |> Result.mapError (Decode.errorToString >> List.singleton)
        |> Result.andThen
            (Agent.decode
                (Agent.table
                    [ Agent.category label, Agent.category group, Agent.measure (Field.number "X" .x), Agent.measure y ]
                    rows
                )
            )
        |> Result.map Flint.encode
        |> Result.mapError (Encode.list Encode.string)
        |> (\result ->
                case result of
                    Ok spec ->
                        spec

                    Err problems ->
                        Encode.object [ ( "problems", problems ) ]
           )
