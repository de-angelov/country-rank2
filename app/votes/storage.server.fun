import { Array, Effect, Number, Option, Record, Schema } from "effect"
import { env as processEnvironment } from "node:process"
import { createDefaultRedisClient, createRedisClientProvider, getRedisConfig, redisUrlEnvVar } from "../lib/redis.server.fun"

export schema VoteKind = "like" | "dislike"

export schema VoteTotals = {
  countryCode: String
  likes: Number
  dislikes: Number
}

export schema VoteTotalsByCountry = Map<String, VoteTotals>
export schema RedisVoteStorageConfig = {
  url: String
}
export schema RedisVoteStorageError = Unknown
export schema RedisVoteClient = {
  connect: () => Promise<Unknown>
  hGet: (key: String, field: String) => Promise<Unknown>
  hGetAll: (key: String) => Promise<Record<String, String>>
  hIncrBy: (key: String, field: String, increment: Number) => Promise<Number>
}
export schema RedisVoteClientFactory = (config: RedisVoteStorageConfig) => RedisVoteClient
export schema RedisVoteStorageOptions = {
  env: NodeJS.ProcessEnv
  clientFactory: RedisVoteClientFactory
}

export getRedisVoteStorageConfig = (env: NodeJS.ProcessEnv = processEnvironment) =>
  getRedisConfig(env, "REDIS_URL must be set to read or write vote totals.")

export validateCountryCode = (countryCode: String) =>
  normalized = countryCode |> String.trim |> String.toUpperCase
  => match RegExp("^[A-Z][A-Z]$").test(normalized)
    | true => Effect.succeed(normalized)
    | _ => Effect.fail({ code: "invalid_country_code", message: "Country code must be a two-letter ISO country code.", countryCode: countryCode })

export voteTotalsKey = (voteKind: VoteKind) =>
  match voteKind
    | "like" => "country:votes:likes"
    | _ => "country:votes:dislikes"

export createDefaultRedisVoteClient = (config: RedisVoteStorageConfig): RedisVoteClient =>
  createDefaultRedisClient(config)

export createRedisVoteStorage = (options: Partial<RedisVoteStorageOptions> = {}) =>
  opts = match Option.fromUndefinedOr(options)
    | Some(o) => o
    | None => {}
  clientFactory = match Option.fromNullishOr(opts.clientFactory)
    | Some(factory) => factory
    | None => createDefaultRedisVoteClient
  resolvedEnv = Option.getOrElse(Option.fromNullishOr(opts.env), () => processEnvironment)
  getClient = createRedisClientProvider({
    env: resolvedEnv,
    clientFactory,
    missingConfigMessage: redisUrlEnvVar + " must be set to read or write vote totals.",
    connectionFailureMessage: "Failed to connect to Redis vote storage."
  })

  runRedis = <T>(tryFn: () => Promise<T>, message: String) =>
    Effect.mapError(
      Effect.tryPromise(tryFn),
      (cause: Unknown) =>
        causeRecord = Schema.decodeUnknownOption(Schema.Struct({ cause: Schema.Unknown }))(cause)
        actualCause = match causeRecord
          | Some(rec) => rec.cause
          | None => cause
        => ({
          code: "redis_command_failed",
          message: message,
          cause: actualCause
        })
    )

  parseVoteCount = (rawCount: Option<String>) =>
    parsed = Option.map(rawCount, (str) => Option.getOrElse(Number.parse(str), () => 0))
    => Option.getOrElse(parsed, () => 0)

  readCountryVoteTotals = (countryCode: String) =>
    effect {
      normalized <- validateCountryCode(countryCode)
      client <- getClient()
      likes <- runRedis(() => client.hGet(voteTotalsKey("like"), normalized), "Failed to read country vote totals from Redis.")
      dislikes <- runRedis(() => client.hGet(voteTotalsKey("dislike"), normalized), "Failed to read country vote totals from Redis.")
      => {
        countryCode: normalized,
        likes: parseVoteCount(Schema.decodeUnknownOption(Schema.String)(likes)),
        dislikes: parseVoteCount(Schema.decodeUnknownOption(Schema.String)(dislikes))
      }
    }

  readAllCountryVoteTotals: () => Effect<VoteTotalsByCountry, RedisVoteStorageError> = () =>
    effect {
      client <- getClient()
      likesByCountry <- runRedis(() => client.hGetAll(voteTotalsKey("like")), "Failed to read country vote totals from Redis.")
      dislikesByCountry <- runRedis(() => client.hGetAll(voteTotalsKey("dislike")), "Failed to read country vote totals from Redis.")
      likes = match Option.fromNullishOr(likesByCountry)
        | Some(l) => l
        | None => {}
      dislikes = match Option.fromNullishOr(dislikesByCountry)
        | Some(d) => d
        | None => {}
      allKeys = Array.appendAll(Record.keys(likes), Record.keys(dislikes))
      countryCodes = Array.dedupe(allKeys)
      entries = countryCodes |> Array.map((code) => [code, {
        countryCode: code,
        likes: parseVoteCount(likes[code]),
        dislikes: parseVoteCount(dislikes[code])
      }])
      => Schema.decodeUnknownSync(Schema.ReadonlyMap(Schema.String, VoteTotals))(Map(entries))
    }

  incrementCountryVoteTotal = (countryCode: String, voteKind: VoteKind) =>
    effect {
      normalized <- validateCountryCode(countryCode)
      client <- getClient()
      _ <- runRedis(() => client.hIncrBy(voteTotalsKey(voteKind), normalized, 1), "Failed to increment country vote total in Redis.")
      totals <- readCountryVoteTotals(normalized)
      => totals
    }

  => {
    readAllCountryVoteTotals: readAllCountryVoteTotals,
    readCountryVoteTotals: readCountryVoteTotals,
    incrementCountryVoteTotal: incrementCountryVoteTotal
  }

export defaultVoteStorage = createRedisVoteStorage()

export readAllCountryVoteTotals = defaultVoteStorage.readAllCountryVoteTotals
export readCountryVoteTotals = defaultVoteStorage.readCountryVoteTotals
export incrementCountryVoteTotal = defaultVoteStorage.incrementCountryVoteTotal
