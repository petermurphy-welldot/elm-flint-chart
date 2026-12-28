module Flint.Internal exposing
    ( Category
    , Column
    , Field(..)
    , Interaction(..)
    , Measure
    , Temporal
    , Theme(..)
    , annotate
    , column
    , freeName
    )

{-| Types shared by the exposed modules, whose constructors users don't see.
-}

import Json.Encode as Encode


type Measure
    = Measure Never


type Temporal
    = Temporal Never


type Category
    = Category Never


type Field kind row
    = Field (Column row)


{-| A field without its kind, so columns of different kinds fit in one list.
-}
type alias Column row =
    { name : String
    , semanticType : String
    , title : Maybe String
    , annotations : List ( String, Encode.Value )
    , order : List String
    , value : row -> Encode.Value
    }


{-| `options` is given the name each column is sent under.
-}
type Interaction row
    = Interaction
        { type_ : String
        , options : (Column row -> String) -> List ( String, Encode.Value )
        , columns : List (Column row)
        }


type Theme
    = Theme Encode.Value


column : Field kind row -> Column row
column (Field column_) =
    column_


{-| The first of "Name (2)", "Name (3)" and so on that isn't taken.
-}
freeName : List String -> String -> String
freeName taken name =
    let
        try : Int -> String
        try number =
            let
                candidate : String
                candidate =
                    name ++ " (" ++ String.fromInt number ++ ")"
            in
            if List.member candidate taken then
                try (number + 1)

            else
                candidate
    in
    try 2


annotate : String -> Encode.Value -> Field kind row -> Field kind row
annotate key value (Field column_) =
    Field { column_ | annotations = ( key, value ) :: List.filter (\( k, _ ) -> k /= key) column_.annotations }
