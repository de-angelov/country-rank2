import { Effect } from "effect"
import { readCountriesWithVoteTotals, type CountryVoteTotalsOptions } from "../../countries/redis-totals.server.fun"

export loadHomeRouteData = (options: Partial<CountryVoteTotalsOptions> = {}) =>
  readCountriesWithVoteTotals(options)
  |> Effect.map((countries) => { countries: countries })
  |> Effect.runPromise

export loader = (_args: Unknown = {}) => loadHomeRouteData()
