module Flint.Theme exposing
    ( Theme
    , apple, bbc, cartoon, datawrapper, deStijl, economist, material, mckinsey, nature, newYorkTimes, pop, powerBi, powerBiLight, swiss
    , custom
    )

{-| The looks Flint ships. See them in
[Flint's gallery](https://microsoft.github.io/flint-chart/#/gallery).

Themes apply to the `VegaLite` and `Plotly` backends.

@docs Theme


# Presets

@docs apple, bbc, cartoon, datawrapper, deStijl, economist, material, mckinsey, nature, newYorkTimes, pop, powerBi, powerBiLight, swiss


# Your own

@docs custom

-}

import Flint.Internal as Internal
import Json.Encode as Encode


{-| How a chart looks.
-}
type alias Theme =
    Internal.Theme


preset : String -> Theme
preset id =
    Internal.Theme (Encode.string id)


{-| Flint's Apple theme.
-}
apple : Theme
apple =
    preset "apple"


{-| Flint's BBC theme.
-}
bbc : Theme
bbc =
    preset "bbc"


{-| Flint's cartoon theme.
-}
cartoon : Theme
cartoon =
    preset "cartoon"


{-| Flint's Datawrapper theme.
-}
datawrapper : Theme
datawrapper =
    preset "datawrapper"


{-| Flint's De Stijl theme.
-}
deStijl : Theme
deStijl =
    preset "de-stijl"


{-| Flint's Economist theme.
-}
economist : Theme
economist =
    preset "economist"


{-| Flint's Material Design theme.
-}
material : Theme
material =
    preset "material"


{-| Flint's McKinsey theme.
-}
mckinsey : Theme
mckinsey =
    preset "mckinsey"


{-| Flint's Nature theme.
-}
nature : Theme
nature =
    preset "nature"


{-| Flint's New York Times theme.
-}
newYorkTimes : Theme
newYorkTimes =
    preset "nyt"


{-| Flint's pop art theme.
-}
pop : Theme
pop =
    preset "pop"


{-| Flint's Power BI theme.
-}
powerBi : Theme
powerBi =
    preset "powerbi"


{-| Flint's light Power BI theme.
-}
powerBiLight : Theme
powerBiLight =
    preset "powerbi-light"


{-| Flint's Swiss theme.
-}
swiss : Theme
swiss =
    preset "swiss"


{-| A Flint `ThemeSpec` as JSON, usually a preset with a few changes:

    import Json.Encode as Encode

    ourBrand : Theme
    ourBrand =
        Theme.custom
            (Encode.object
                [ ( "extends", Encode.string "economist" )
                , ( "id", Encode.string "our-brand" )
                , ( "ink"
                  , Encode.object
                        [ ( "series"
                          , Encode.object [ ( "single", Encode.string "#6b3fa0" ) ]
                          )
                        ]
                  )
                ]
            )

-}
custom : Encode.Value -> Theme
custom =
    Internal.Theme
