import { Effect, Option } from "effect"
import { parseRankingOrder, type CountrySorter } from "../countries/ranking.fun"
import { readCountriesWithVoteTotals, type CountryVoteTotalsOptions } from "../countries/redis-totals.server.fun"

export schema RankedCountriesOptions = Partial<CountryVoteTotalsOptions & { order: Unknown }>
schema RankingLoaderArgs = Partial<{ request: { url: String } }>

export readRankedCountries = (sort: CountrySorter, options: RankedCountriesOptions) =>
  readCountriesWithVoteTotals(options)
  |> Effect.map((countries) => sort(countries, parseRankingOrder(options.order)))

export loadRankedCountries = (sort: CountrySorter, options: RankedCountriesOptions) =>
  readRankedCountries(sort, options)
  |> map((countries) => { countries: countries })
  |> Effect.runPromise

requestedOrder = (args: RankingLoaderArgs) =>
  args.request
  |> Option.fromNullishOr
  |> flatMap((request) => Option.try(() => URL(request.url, "http://localhost")))
  |> flatMap((url) => Option.fromNullishOr(url.searchParams.get("order")))
  |> filter((order) => order #= "lowest-first" or order #= "highest-first")

export createRankingLoader = (sort: CountrySorter) =>
  (args: RankingLoaderArgs = {}, options: RankedCountriesOptions = {}) =>
    order: Unknown = requestedOrder(args)
      |> orElse(() => options.order |> Option.fromNullishOr)
      |> getOrElse(() => "highest-first")
    => loadRankedCountries(sort, { ...options, order: order })
