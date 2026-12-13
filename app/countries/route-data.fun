import { Option, Schema } from "effect"
import { useMemo } from "react"
import { Country } from "./country.fun"

countryArray = Schema.Array(Country)
wrappedCountries = Schema.Struct({ countries: countryArray })

readLoaderCountries = (payload: Unknown): Array<Country> =>
  Schema.decodeUnknownOption(countryArray)(payload)
  |> orElse(() =>
    Schema.decodeUnknownOption(wrappedCountries)(payload)
    |> map((result) => result.countries)
  )
  |> getOrElse(() => [])

export useRouteCountries = (payload: Unknown) =>
  useMemo(() => readLoaderCountries(payload), [payload])
