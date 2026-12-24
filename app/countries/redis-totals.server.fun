import { Effect } from "effect"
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
  options = rawOptions
  => {
    readTotals: options.readTotals |> fromNullishOrElse(readAllCountryVoteTotals),
    fixtures: options.fixtures |> fromNullishOrElse(countryFixtures),
    logger: options.logger |> fromNullishOrElse(logger)
  }

export logRedisTotalsError = (err: Unknown, customLogger: LoggerLike | ApplicationLogger = logger) =>
  => customLogger.error({ cause: err }, "Failed to read country vote totals from Redis; falling back to zero totals")

export mergeCountriesWithVoteTotals = (countries: Array<Country>, totalsByCountry: VoteTotalsByCountry): Array<Country> =>
  countries |> map((country) =>
    totals = totalsByCountry.get(country.code)
      |> fromNullishOrElse({ countryCode: country.code, likes: 0, dislikes: 0 })
    => { ...country, likes: totals.likes, dislikes: totals.dislikes }
  )

export createFallbackCountries = (countries: Array<Country>): Array<Country> =>
  countries |> map((country) => { ...country, likes: 0, dislikes: 0 })

export readCountriesWithVoteTotals = (options: Partial<CountryVoteTotalsOptions> = {}) =>
  resolved = resolveOptions(options)
  readTotalsFn = resolved.readTotals
  => readTotalsFn() |> Effect.match({
    onFailure: (failure) =>
      _ = logRedisTotalsError(failure, resolved.logger)
      => createFallbackCountries(resolved.fixtures)
    ,
    onSuccess: (totals) => mergeCountriesWithVoteTotals(resolved.fixtures, totals)
  })
