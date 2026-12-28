module FlintTest exposing (suite)

import Expect
import Flint
import Flint.Field as Field exposing (Field)
import Flint.Interaction as Interaction
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Test exposing (Test, describe, test)
import Test.Html.Event as Event
import Test.Html.Query as Query


type alias Sale =
    { region : String, revenue : Float, refunds : Maybe Float }


sales : List Sale
sales =
    [ Sale "Europe" 10 (Just 1), Sale "Asia" 20 Nothing ]


region : Field Field.Category Sale
region =
    Field.region "Region" .region


revenue : Field Field.Measure Sale
revenue =
    Field.amount "Revenue" .revenue


bars : List (Flint.Option Flint.BarOptions Sale) -> Flint.Chart Sale
bars options =
    Flint.bar { category = region, value = revenue } options sales


expectAt : List String -> Decoder a -> a -> Flint.Chart row -> Expect.Expectation
expectAt path decoder expected chart =
    Flint.encode chart
        |> Decode.decodeValue (Decode.at path decoder)
        |> Expect.equal (Ok expected)


channelField : Decoder String
channelField =
    Decode.field "field" Decode.string


suite : Test
suite =
    describe "Flint"
        [ describe "encode"
            [ test "numbers the rows and reads only the fields the chart uses" <|
                \_ ->
                    bars []
                        |> expectAt [ "data", "values" ]
                            (Decode.list (Decode.keyValuePairs Decode.value |> Decode.map (List.map Tuple.first >> List.sort)))
                            [ [ "Region", "Revenue", "__row" ], [ "Region", "Revenue", "__row" ] ]
            , test "puts a bar's category on x" <|
                \_ -> bars [] |> expectAt [ "chart_spec", "encodings", "x" ] channelField "Region"
            , test "puts a horizontal bar's category on y" <|
                \_ -> bars [ Flint.horizontal ] |> expectAt [ "chart_spec", "encodings", "y" ] channelField "Region"
            , test "sorts the category by the value, whichever way the bars run" <|
                \_ ->
                    bars [ Flint.sortBars Flint.Descending, Flint.horizontal ]
                        |> expectAt [ "chart_spec", "encodings", "y" ]
                            (Decode.map2 Tuple.pair (Decode.field "sortBy" Decode.string) (Decode.field "sortOrder" Decode.string))
                            ( "x", "descending" )
            , test "uses the last of two options for the same thing" <|
                \_ ->
                    bars [ Flint.color revenue, Flint.color region ]
                        |> expectAt [ "chart_spec", "encodings", "color" ] channelField "Region"
            , test "encodes missing values and numbers JSON lacks as null" <|
                \_ ->
                    Flint.scatter
                        { x = Field.number "NaN" (always (0 / 0))
                        , y = Field.maybe .refunds (Field.amount "Refunds" identity)
                        }
                        []
                        sales
                        |> expectAt [ "data", "values" ]
                            (Decode.list
                                (Decode.map2 Tuple.pair
                                    (Decode.field "NaN" (Decode.nullable Decode.float))
                                    (Decode.field "Refunds" (Decode.nullable Decode.float))
                                )
                            )
                            [ ( Nothing, Just 1 ), ( Nothing, Nothing ) ]
            , test "draws both of two different fields with one name" <|
                \_ ->
                    Flint.scatter
                        { x = Field.number "Money" .revenue
                        , y = Field.maybe .refunds (Field.number "Money" identity)
                        }
                        []
                        sales
                        |> Expect.all
                            [ expectAt [ "data", "values" ]
                                (Decode.list (Decode.map2 Tuple.pair (Decode.field "Money" Decode.float) (Decode.field "Money (2)" (Decode.nullable Decode.float))))
                                [ ( 10, Just 1 ), ( 20, Nothing ) ]
                            , expectAt [ "chart_spec", "encodings", "x" ] channelField "Money"
                            , expectAt [ "chart_spec", "encodings", "y" ] channelField "Money (2)"
                            , expectAt [ "field_display_names", "Money (2)" ] Decode.string "Money"
                            ]
            , test "sends a field used twice once" <|
                \_ ->
                    Flint.scatter { x = revenue, y = revenue } [] sales
                        |> expectAt [ "semantic_types" ] (Decode.keyValuePairs Decode.string) [ ( "Revenue", "Amount" ) ]
            , test "points an interaction at the renamed field" <|
                \_ ->
                    Flint.scatter { x = Field.number "Region" .revenue, y = revenue } [] sales
                        |> Flint.withInteractions [ Interaction.hoverGroup region ]
                        |> expectAt [ "interaction_spec", "interactions" ]
                            (Decode.index 0 (Decode.at [ "options", "groupBy" ] Decode.string))
                            "Region (2)"
            , test "includes a field only a hover group uses" <|
                \_ ->
                    Flint.scatter { x = revenue, y = revenue } [] sales
                        |> Flint.withInteractions [ Interaction.hoverGroup region ]
                        |> expectAt [ "data", "values" ] (Decode.list (Decode.field "Region" Decode.string)) [ "Europe", "Asia" ]
            , test "includes fields only a filter control uses" <|
                \_ ->
                    Flint.scatter { x = revenue, y = revenue } [] sales
                        |> Flint.withInteractions [ Interaction.filterControls [ region ] ]
                        |> expectAt [ "data", "values" ] (Decode.list (Decode.field "Region" Decode.string)) [ "Europe", "Asia" ]
            ]
        , describe "onSelect"
            [ test "gives back the rows themselves" <|
                \_ -> bars [] |> select [ 1 ] |> Event.expect [ Sale "Asia" 20 Nothing ]
            , test "is empty when the reader lets go" <|
                \_ -> bars [] |> select [] |> Event.expect []
            , test "skips an index that has no row" <|
                \_ -> bars [] |> select [ 0, 9 ] |> Event.expect [ Sale "Europe" 10 (Just 1) ]
            ]
        ]


select : List Int -> Flint.Chart row -> Event.Event (List row)
select indexes chart =
    Flint.view [ Flint.onSelect identity ] chart
        |> Query.fromHtml
        |> Event.simulate
            (Event.custom "flint-select" (Encode.object [ ( "detail", Encode.list Encode.int indexes ) ]))
