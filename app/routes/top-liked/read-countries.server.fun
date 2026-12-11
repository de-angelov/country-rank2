import { Effect, Option } from "effect"
import { Country } from "../../countries/country.fun"
import type { CountryVoteTotalsOptions } from "../../countries/redis-totals.server.fun"
import { readCountriesWithVoteTotals } from "../../countries/redis-totals.server.fun"
import { sortCountriesByLikes } from "./ranking.fun"

export schema ReadTopLikedCountriesOptions = Partial<CountryVoteTotalsOptions & {
  order: Unknown
}>

export readTopLikedCountries = (options: ReadTopLikedCountriesOptions) =>
  effect {
    countries <- readCountriesWithVoteTotals(options)
    sorted = sortCountriesByLikes(countries, options.order)
    => sorted
  }
