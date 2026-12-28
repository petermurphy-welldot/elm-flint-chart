port module TryAgent exposing (main)

{-| The Elm half of try-agent.js: the schemas of two tables, and a check of each answer.
-}

import Flint
import Flint.Agent as Agent
import Flint.Field as Field
import Json.Decode as Decode
import Json.Encode as Encode


port schemas : Encode.Value -> Cmd msg


port answers : ({ tool : String, answer : Decode.Value } -> msg) -> Sub msg


port results : Encode.Value -> Cmd msg


type alias Month =
    { month : String, region : String, revenue : Float, orders : Int, returned : Float }


type alias Total =
    { region : String, revenue : Float, orders : Int, staff : Int }


{-| Made up, and regular on purpose: the agent never sees it.
-}
monthly : Agent.Table Month
monthly =
    Agent.table
        [ Agent.time (Field.yearMonth "Month" .month)
        , Agent.category (Field.region "Region" .region)
        , Agent.measure (Field.amount "Revenue" .revenue |> Field.unit "USD") |> Agent.note "Net of refunds."
        , Agent.measure (Field.count "Orders" .orders)
        , Agent.measure (Field.percentage Field.Fraction "Return rate" .returned |> Field.lowerIsBetter)
        ]
        (List.concatMap
            (\( region, base ) ->
                List.map
                    (\month ->
                        { month = "2026-0" ++ String.fromInt month
                        , region = region
                        , revenue = toFloat (base * 1000 + month * 700)
                        , orders = base * 10 + month
                        , returned = toFloat (base + month) / 200
                        }
                    )
                    (List.range 1 6)
            )
            [ ( "Europe", 9 ), ( "Asia", 7 ), ( "Americas", 8 ) ]
        )


totals : Agent.Table Total
totals =
    Agent.table
        [ Agent.category (Field.region "Region" .region)
        , Agent.measure (Field.amount "Revenue" .revenue |> Field.unit "USD") |> Agent.note "All six months together."
        , Agent.measure (Field.count "Orders" .orders)
        , Agent.measure (Field.count "Staff" .staff)
        ]
        [ Total "Europe" 68700 561 12, Total "Asia" 56700 441 7, Total "Americas" 62700 501 9 ]


main : Program () () { tool : String, answer : Decode.Value }
main =
    Platform.worker
        { init =
            \_ ->
                ( ()
                , schemas
                    (Encode.object
                        [ ( "chart_sales_by_month", Agent.schema monthly )
                        , ( "chart_region_totals", Agent.schema totals )
                        ]
                    )
                )
        , update = \{ tool, answer } () -> ( (), results (check tool answer) )
        , subscriptions = \_ -> answers identity
        }


check : String -> Decode.Value -> Encode.Value
check tool answer =
    let
        result : Result (List String) Encode.Value
        result =
            case tool of
                "chart_sales_by_month" ->
                    Agent.decode monthly answer |> Result.map Flint.encode

                "chart_region_totals" ->
                    Agent.decode totals answer |> Result.map Flint.encode

                _ ->
                    Err [ "There is no tool called " ++ tool ++ "." ]
    in
    case result of
        Ok spec ->
            Encode.object [ ( "spec", spec ) ]

        Err problems ->
            Encode.object [ ( "problems", Encode.list Encode.string problems ) ]
