import { Effect, Option } from "effect"
import { countryFixtures } from "./fixtures.fun"
import { logger, type ApplicationLogger } from "../lib/logger.server.fun"
import { readAllCountryVoteTotals } from "../votes/storage.server.fun"
import { Country } from "./country.fun"
import type { VoteTotalsByCountry, RedisVoteStorageError } from "../votes/storage.server.fun"

export schema LoggerLike = {
  error: (context: { cause: Unknown }, message: String) => Void
}

export schema VoteTotalsReader = () => Effect<VoteTotalsByCountry, RedisVoteStorageError>

export schema CountryVoteTotalsOptions = {
  readTotals: VoteTotalsReader
  fixtures: Array<Country>
  logger: LoggerLike | ApplicationLogger
}

export resolveOptions = (rawOptions: Partial<CountryVoteTotalsOptions> = {}) =>
  options = match Option.fromUndefinedOr(rawOptions)
    | Some(opts) => opts
    | None => {}
  readTotals = match Option.fromNullishOr(options.readTotals)
    | Some(customReadTotals) => customReadTotals
    | None => readAllCountryVoteTotals
  fixtures = match Option.fromNullishOr(options.fixtures)
    | Some(f) => f
    | None => countryFixtures
  activeLogger = match Option.fromNullishOr(options.logger)
    | Some(l) => l
    | None => logger
  => {
    readTotals,
    fixtures,
    logger: activeLogger
  }

export logRedisTotalsError = (err: Unknown, customLogger: LoggerLike | ApplicationLogger = logger) =>
  => customLogger.error({ cause: err }, "Failed to read country vote totals from Redis; falling back to zero totals")

export mergeCountriesWithVoteTotals = (countries: Array<Country>, totalsByCountry: VoteTotalsByCountry): Array<Country> =>
  countries |> Array.map((country) =>
    voteTotals = Option.fromNullishOr(totalsByCountry.get(country.code))
    totals = match voteTotals
      | Some(value) => value
      | None => { countryCode: country.code, likes: 0, dislikes: 0 }
    updated = { ...country, likes: totals.likes, dislikes: totals.dislikes }
    => updated
  )

export createFallbackCountries = (countries: Array<Country>): Array<Country> =>
  countries |> Array.map((country) => { ...country, likes: 0, dislikes: 0 })

export readCountriesWithVoteTotals = (options: Partial<CountryVoteTotalsOptions> = {}) =>
  effect {
    resolved = resolveOptions(options)
    readTotalsFn = resolved.readTotals
    totalsEffect = readTotalsFn()
    countries <- totalsEffect |> Effect.match({
      onFailure: (failure) =>
        _ = logRedisTotalsError(failure, resolved.logger)
        => createFallbackCountries(resolved.fixtures)
      ,
      onSuccess: (totals) => mergeCountriesWithVoteTotals(resolved.fixtures, totals)
    })
    => countries
  }

export getCountriesWithVoteTotals = readCountriesWithVoteTotals
export loadCountriesWithVoteTotals = readCountriesWithVoteTotals
