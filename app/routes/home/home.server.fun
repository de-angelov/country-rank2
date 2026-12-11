import { Country } from "../../countries/index.fun"
import { Effect } from "effect"
import type { CountryVoteTotalsOptions } from "../../countries/index.fun"
import { readCountriesWithVoteTotals } from "../../countries/redis-totals.server.fun"

export schema HomeLoaderResult = {
  countries: Array<Country>
}
export schema HomeLoaderOptions = CountryVoteTotalsOptions
export schema HomeRouteData = HomeLoaderResult

export readHomeCountries = (options: Partial<CountryVoteTotalsOptions> = {}) =>
  readCountriesWithVoteTotals(options)

export getHomeCountries = readHomeCountries
export loadHomeCountries = readHomeCountries

export loadHomeRouteData = (options: Partial<CountryVoteTotalsOptions> = {}) =>
  result = effect {
    countries <- readHomeCountries(options)
    => { countries: countries }
  }
  => Effect.runPromise(result)

export loader = (_args: Unknown = {}) => loadHomeRouteData()
