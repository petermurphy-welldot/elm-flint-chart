module AgentTest exposing (suite)

import Expect
import Flint
import Flint.Agent as Agent
import Flint.Field as Field
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query


type alias Sale =
    { month : String, region : String, revenue : Float, orders : Int }


sales : List Sale
sales =
    [ Sale "2026-01" "Europe" 10 1
    , Sale "2026-02" "Europe" 20 2
    , Sale "2026-01" "Asia" 30 3
    , Sale "2026-02" "Asia" 40 4
    ]


table : Agent.Table Sale
table =
    Agent.table
        [ Agent.time (Field.yearMonth "Month" .month)
        , Agent.category (Field.region "Region" .region |> Field.order [ "Asia" ] |> Field.colors [ ( "Europe", "#00f" ) ])
        , Agent.measure (Field.amount "Revenue" .revenue |> Field.unit "USD") |> Agent.note "Net of refunds."
        , Agent.measure (Field.count "Orders" .orders)
        ]
        sales


decode : String -> Result (List String) (Flint.Chart Sale)
decode json =
    case Decode.decodeString Decode.value json of
        Ok value ->
            Agent.decode table value

        Err error ->
            Err [ "test JSON: " ++ Decode.errorToString error ]


rejects : String -> String -> List String -> Test
rejects name json problems =
    test ("rejects " ++ name) <|
        \_ -> decode json |> Result.map (\_ -> ()) |> Expect.equal (Err problems)


draws : String -> String -> Flint.Chart Sale -> Test
draws name json expected =
    test ("draws " ++ name) <|
        \_ ->
            decode json
                |> Result.map (Flint.encode >> Encode.encode 0)
                |> Expect.equal (Ok (Encode.encode 0 (Flint.encode expected)))


suite : Test
suite =
    describe "Flint.Agent"
        [ describe "decode"
            [ draws "the chart Elm would"
                """{"chartType": "Line Chart", "title": "Revenue by month", "encodings": {"x": {"field": "Month"}, "y": {"field": "Orders"}, "color": {"field": "Region"}}, "chartProperties": {"showPoints": true}}"""
                (Flint.line { x = Field.yearMonth "Month" .month, y = Field.count "Orders" .orders }
                    [ Flint.color (Field.region "Region" .region |> Field.order [ "Asia" ] |> Field.colors [ ( "Europe", "#00f" ) ]), Flint.showPoints ]
                    sales
                    |> Flint.withTitle "Revenue by month"
                )
            , draws "horizontal bars, sorted, in panels"
                """{"chartType": "Bar Chart", "encodings": {"y": {"field": "Month", "sortBy": "x", "sortOrder": "ascending"}, "x": {"field": "Orders"}, "column": {"field": "Region"}}}"""
                (Flint.bar { category = Field.yearMonth "Month" .month, value = Field.count "Orders" .orders }
                    [ Flint.horizontal
                    , Flint.sortBars Flint.Ascending
                    , Flint.columns (Field.region "Region" .region |> Field.order [ "Asia" ] |> Field.colors [ ( "Europe", "#00f" ) ])
                    ]
                    sales
                )
            , draws "null as left out"
                """{"chartType": "Scatter Plot", "title": null, "chartProperties": null, "encodings": {"x": {"field": "Orders"}, "y": {"field": "Orders"}, "color": null}}"""
                (Flint.scatter { x = Field.count "Orders" .orders, y = Field.count "Orders" .orders } [] sales)
            , test "gives back the app's records on selection" <|
                \_ ->
                    case decode """{"chartType": "Scatter Plot", "encodings": {"x": {"field": "Orders"}, "y": {"field": "Revenue"}}}""" of
                        Ok chart ->
                            Flint.view [ Flint.onSelect identity ] chart
                                |> Query.fromHtml
                                |> Event.simulate (Event.custom "flint-select" (Encode.object [ ( "detail", Encode.list Encode.int [ 2 ] ) ]))
                                |> Event.expect [ Sale "2026-01" "Asia" 30 3 ]

                        Err problems ->
                            Expect.fail (String.join "\n" problems)
            , rejects "every problem at once"
                """{"chartType": "Line Chart", "source": "me", "title": 3, "encodings": {"x": {"field": "Mnth"}, "y": {"field": "Revenue", "aggregate": "sum"}, "size": {"field": "Orders"}}, "chartProperties": {"wobble": 1, "showPoints": "yes"}}"""
                [ "encodings.x.field has to be one of: Month, Region, Revenue, Orders. There is no \"Mnth\"."
                , "encodings.y can't have \"aggregate\". It can have: field."
                , "The encodings of a Line Chart can't have \"size\". It can have: x, y, color, strokeDash, detail, column, row."
                , "chartProperties.showPoints has to be true or false."
                , "The chartProperties of a Line Chart can't have \"wobble\". It can have: interpolate, showPoints, showValueLabels."
                , "title has to be a string."
                , "The answer can't have \"source\". It can have: chartType, title, subtitle, encodings, chartProperties."
                ]
            , rejects "a chart type it doesn't offer, and wrong fields with it"
                """{"chartType": "Pie Chart", "encodings": {"size": {"field": "Revnue"}}}"""
                [ "chartType has to be one of: Bar Chart, Grouped Bar Chart, Stacked Bar Chart, Line Chart, Scatter Plot. There is no \"Pie Chart\"."
                , "encodings.size.field has to be one of: Month, Region, Revenue, Orders. There is no \"Revnue\"."
                ]
            , rejects "missing parts"
                """{"chartType": "Grouped Bar Chart", "encodings": {"x": {"field": "Month"}, "y": {}}}"""
                [ "encodings.y.field is missing."
                , "The encodings of a Grouped Bar Chart need group."
                ]
            , rejects "an empty object" "{}" [ "chartType is missing.", "encodings is missing." ]
            , rejects "something that isn't an object" "[1]" [ "The answer has to be a JSON object." ]
            , rejects "a category for a line's y"
                """{"chartType": "Line Chart", "encodings": {"x": {"field": "Month"}, "y": {"field": "Region"}}}"""
                [ "encodings.y needs a measure, which Region isn't." ]
            , rejects "a measure for panels"
                """{"chartType": "Scatter Plot", "encodings": {"x": {"field": "Orders"}, "y": {"field": "Revenue"}, "row": {"field": "Orders"}}}"""
                [ "encodings.row needs a category or a time, which Orders isn't." ]
            , rejects "bars of two measures"
                """{"chartType": "Bar Chart", "encodings": {"x": {"field": "Orders"}, "y": {"field": "Revenue"}}}"""
                [ "A Bar Chart needs a measure on one of x and y, and a category or a time on the other." ]
            , rejects "sorting the measure"
                """{"chartType": "Bar Chart", "encodings": {"x": {"field": "Month"}, "y": {"field": "Revenue", "sortBy": "x", "sortOrder": "ascending"}}}"""
                [ "Only the axis that is not the measure can have sortBy and sortOrder." ]
            , rejects "half a sort"
                """{"chartType": "Bar Chart", "encodings": {"x": {"field": "Month", "sortBy": "y"}, "y": {"field": "Revenue"}}}"""
                [ "encodings.x needs both sortBy and sortOrder, or neither." ]
            , rejects "a number out of range"
                """{"chartType": "Scatter Plot", "encodings": {"x": {"field": "Orders"}, "y": {"field": "Revenue"}}, "chartProperties": {"opacity": 2}}"""
                [ "chartProperties.opacity has to be a number from 0 to 1." ]
            , rejects "several rows on one bar"
                """{"chartType": "Bar Chart", "encodings": {"x": {"field": "Region"}, "y": {"field": "Revenue"}, "color": {"field": "Month"}}}"""
                [ "As many as 2 rows share one bar of this Bar Chart, because only Region tells them apart. Each bar has to come from one row, and rows can't be added up. Also use Month, on a channel or in a chart that separates them, or choose another chart." ]
            , rejects "several rows on one point of a line"
                """{"chartType": "Line Chart", "encodings": {"x": {"field": "Month"}, "y": {"field": "Revenue"}}}"""
                [ "As many as 2 rows share one line point of this Line Chart, because only Month tells them apart. Each line point has to come from one row, and rows can't be added up. Also use Region, on a channel or in a chart that separates them, or choose another chart." ]
            ]
        , describe "schema"
            [ test "describes the fields" <|
                \_ ->
                    Agent.schema table
                        |> Decode.decodeValue (Decode.field "description" Decode.string)
                        |> Result.map (String.lines >> List.filter (String.startsWith "- "))
                        |> Expect.equal
                            (Ok
                                [ "- Month: time, YearMonth, 2 distinct values."
                                , "- Region: category, Region, 2 distinct values."
                                , "- Revenue: measure, Amount, in USD, 4 distinct values. Net of refunds."
                                , "- Orders: measure, Count, 4 distinct values."
                                ]
                            )
            , test "contains no value from the rows, not even through colours or order" <|
                \_ ->
                    Agent.schema table
                        |> Encode.encode 0
                        |> (\json -> List.filter (\value -> String.contains value json) [ "Europe", "Asia", "2026" ])
                        |> Expect.equal []
            , test "offers only measures for size" <|
                \_ ->
                    Agent.schema table
                        |> Decode.decodeValue
                            (Decode.at [ "properties", "encodings", "properties", "size", "properties", "field", "enum" ] (Decode.list Decode.string))
                        |> Expect.equal (Ok [ "Revenue", "Orders" ])
            , test "gives fields with the same name different ones" <|
                \_ ->
                    Agent.table [ Agent.measure (Field.count "N" .orders), Agent.measure (Field.amount "N" .revenue) ] sales
                        |> Agent.schema
                        |> Decode.decodeValue
                            (Decode.at [ "properties", "encodings", "properties", "x", "properties", "field", "enum" ] (Decode.list Decode.string))
                        |> Expect.equal (Ok [ "N", "N (2)" ])
            ]
        ]
