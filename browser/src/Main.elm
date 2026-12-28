module Main exposing (main)

{-| The page browser.spec.js tests.
-}

import Browser
import Flint
import Flint.Field as Field
import Flint.Interaction as Interaction
import Html exposing (Html)
import Html.Attributes
import Html.Events


type alias Sale =
    { region : String, revenue : Float }


type alias Model =
    { chartType : String, selected : List Sale, error : String }


type Msg
    = ReaderSelectedSales (List Sale)
    | ReaderChoseChartType String
    | FlintFailed String


main : Program () Model Msg
main =
    Browser.sandbox
        { init = { chartType = "Bar Chart", selected = [], error = "" }
        , update = update
        , view = view
        }


update : Msg -> Model -> Model
update msg model =
    case msg of
        ReaderSelectedSales selected ->
            { model | selected = selected }

        ReaderChoseChartType chartType ->
            { model | chartType = chartType, error = "" }

        FlintFailed error ->
            { model | error = error }


view : Model -> Html Msg
view model =
    Html.div []
        [ Html.button [ Html.Events.onClick (ReaderChoseChartType "No Such Chart") ] [ Html.text "Break" ]
        , Html.button [ Html.Events.onClick (ReaderChoseChartType "Bar Chart") ] [ Html.text "Mend" ]
        , Html.p [ Html.Attributes.id "selected" ]
            [ Html.text (String.join ", " (List.map (\sale -> sale.region ++ " " ++ String.fromFloat sale.revenue) model.selected)) ]
        , Html.p [ Html.Attributes.id "error" ] [ Html.text model.error ]
        , Flint.custom model.chartType
            [ Flint.channel "x" (Field.region "Region" .region)
            , Flint.channel "y" (Field.amount "Revenue" .revenue)
            ]
            [ Sale "Europe" 10, Sale "Asia" 20, Sale "Americas" 15 ]
            |> Flint.withInteractions [ Interaction.clickHighlight ]
            |> Flint.view [ Flint.onSelect ReaderSelectedSales, Flint.onError FlintFailed ]
        ]
