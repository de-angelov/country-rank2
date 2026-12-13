import { fail as throwTestError } from "node:assert/strict"
import { Cause, Deferred, Effect, Exit, MutableHashMap, Number, Option, Record } from "effect"
import { describe, expect, it, vi } from "vitest"
import { createRedisClientProvider } from "../app/lib/redis.server.fun"
import { createRedisVoteStorage, getRedisVoteStorageConfig, voteTotalsKey, type RedisVoteStorageConfig, type RedisVoteClient } from "../app/votes/storage.server.fun"

envWithRedisUrl = { REDIS_URL: "redis://localhost:6379" }
schema FakeRedisFields = Partial<{
  likes: Record<String, String>
  dislikes: Record<String, String>
}>

createClient = (initialFields: FakeRedisFields = {}, options: Partial<RedisVoteClient> = {}) =>
  likes = MutableHashMap.fromIterable(Record.toEntries(Option.getOrElse(Option.fromUndefinedOr(initialFields.likes), () => {})))
  dislikes = MutableHashMap.fromIterable(Record.toEntries(Option.getOrElse(Option.fromUndefinedOr(initialFields.dislikes), () => {})))
  totalsFor = (key: String) =>
    match key #= voteTotalsKey("like")
      | true => likes
      | false => dislikes
  connect = () => Promise.resolve()
  hGet = (key: String, field: String) => Promise.resolve(Option.getOrUndefined(MutableHashMap.get(totalsFor(key), field)))
  hGetAll = (key: String) => Promise.resolve(Record.fromEntries(totalsFor(key)))
  hIncrBy = (key: String, field: String, increment: Number) =>
    totals = totalsFor(key)
    previous = Option.getOrElse(MutableHashMap.get(totals, field), () => "0")
    next = Option.getOrThrow(Number.parse(previous)) + increment
    MutableHashMap.set(totals, field, JSON.stringify(next))
    => Promise.resolve(next)
  => {
    connect: vi.fn(Option.getOrElse(Option.fromUndefinedOr(options.connect), () => connect))
    hGet: vi.fn(Option.getOrElse(Option.fromUndefinedOr(options.hGet), () => hGet))
    hGetAll: vi.fn(Option.getOrElse(Option.fromUndefinedOr(options.hGetAll), () => hGetAll))
    hIncrBy: vi.fn(Option.getOrElse(Option.fromUndefinedOr(options.hIncrBy), () => hIncrBy))
  }

getFailureError = <A, E>(exit: Exit.Exit<A, E>): Unknown =>
  failure = Option.getOrThrow(Exit.getCause(exit))
  => match Cause.findErrorOption(failure)
    | Some(problem) => problem
    | None => failure

redisClientProviderSuite = describe("Redis client provider", () =>
  it("keeps a successful client when a concurrent connection fails", () => Effect.runPromise(effect {
    firstConnection <- Deferred.make()
    failingClient = createClient({}, {
      connect: () => Effect.runPromise(Deferred.await(firstConnection))
    })
    connectedClient = createClient()
    factory = vi.fn().mockReturnValueOnce(failingClient).mockReturnValue(connectedClient)
    getClient = createRedisClientProvider({
      env: envWithRedisUrl
      clientFactory: factory
      missingConfigMessage: "missing"
      connectionFailureMessage: "connection failed"
    })
    pending = Effect.runPromiseExit(getClient())
    _ <- Effect.tryPromise(() => vi.waitFor(() => expect(factory).toHaveBeenCalledTimes(1)))
    concurrentClient <- getClient()
    _ <- Effect.sync(() => expect(concurrentClient).toBe(connectedClient))
    _ <- Deferred.fail(firstConnection, Error("refused"))
    failedConnection <- Effect.tryPromise(() => pending)
    _ <- Effect.sync(() => expect(Exit.isFailure(failedConnection)).toBe(true))
    cachedClient <- getClient()
    _ <- Effect.sync(() => expect(cachedClient).toBe(connectedClient))
    => expect(factory).toHaveBeenCalledTimes(2)
  }))

  => it("maps a synchronous factory error into the connection error channel", () => Effect.runPromise(effect {
    cause = Error("factory failed")
    getClient = createRedisClientProvider({
      env: envWithRedisUrl
      clientFactory: () => throwTestError(cause)
      missingConfigMessage: "missing"
      connectionFailureMessage: "connection failed"
    })
    exit <- Effect.exit(getClient())
    => expect(getFailureError(exit)).toMatchObject({
      code: "redis_connection_failed"
      message: "connection failed"
      cause
    })
  }))
)

redisVoteStorageConfigSuite = describe("getRedisVoteStorageConfig", () =>
  it("returns a clear error when Redis configuration is missing", () => Effect.runPromise(effect {
    exit <- Effect.exit(getRedisVoteStorageConfig({}))
    _ <- Effect.sync(() => expect(Exit.isFailure(exit)).toBe(true))
    => expect(getFailureError(exit)).toMatchObject({
      code: "missing_redis_config"
      envVar: "REDIS_URL"
    })
  }))

  => it("reads Redis connection details from the environment", () => Effect.runPromise(effect {
    result <- getRedisVoteStorageConfig(envWithRedisUrl)
    => expect(result).toEqual({ url: "redis://localhost:6379" })
  }))
)

redisVoteStorageSuite = describe("createRedisVoteStorage", () =>
  it("reads country vote totals from Redis", () => Effect.runPromise(effect {
    client = createClient({
      likes: { US: "12" }
      dislikes: { US: "4" }
    })
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    result <- storage.readCountryVoteTotals("us")
    _ <- Effect.sync(() => expect(result).toEqual({
      countryCode: "US"
      likes: 12
      dislikes: 4
    }))
    _ <- Effect.sync(() => expect(client.hGet).toHaveBeenNthCalledWith(1, voteTotalsKey("like"), "US"))
    => expect(client.hGet).toHaveBeenNthCalledWith(2, voteTotalsKey("dislike"), "US")
  }))

  it("defaults missing Redis totals to zero", () => Effect.runPromise(effect {
    client = createClient()
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    result <- storage.readCountryVoteTotals("GB")
    => expect(result).toMatchObject({
      likes: 0
      dislikes: 0
    })
  }))

  it("reads aggregate country vote totals from Redis vote hashes", () => Effect.runPromise(effect {
    client = createClient({
      likes: { JP: "12", DE: "5" }
      dislikes: { JP: "4", GB: "9" }
    })
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    result <- storage.readAllCountryVoteTotals()
    _ <- Effect.sync(() => expect([...result.values()]).toEqual([
      {
        countryCode: "JP"
        likes: 12
        dislikes: 4
      },
      {
        countryCode: "DE"
        likes: 5
        dislikes: 0
      },
      {
        countryCode: "GB"
        likes: 0
        dislikes: 9
      }
    ]))
    _ <- Effect.sync(() => expect(client.hGetAll).toHaveBeenNthCalledWith(1, voteTotalsKey("like")))
    => expect(client.hGetAll).toHaveBeenNthCalledWith(2, voteTotalsKey("dislike"))
  }))

  it("increments like and dislike totals by country code", () => Effect.runPromise(effect {
    client = createClient({
      likes: { JP: "2" }
      dislikes: { JP: "8" }
    })
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: (config: RedisVoteStorageConfig) =>
        expect(config.url).toBe(envWithRedisUrl.REDIS_URL)
        => client
    })
    likeResult <- storage.incrementCountryVoteTotal("JP", "like")
    dislikeResult <- storage.incrementCountryVoteTotal("JP", "dislike")
    _ <- Effect.sync(() => expect(likeResult).toEqual({
      countryCode: "JP"
      likes: 3
      dislikes: 8
    }))
    _ <- Effect.sync(() => expect(dislikeResult).toEqual({
      countryCode: "JP"
      likes: 3
      dislikes: 9
    }))
    _ <- Effect.sync(() => expect(client.hIncrBy).toHaveBeenNthCalledWith(1, voteTotalsKey("like"), "JP", 1))
    => expect(client.hIncrBy).toHaveBeenNthCalledWith(2, voteTotalsKey("dislike"), "JP", 1)
  }))

  it("does not connect to Redis for invalid country codes", () => Effect.runPromise(effect {
    client = createClient()
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    exit <- Effect.exit(storage.readCountryVoteTotals("USA"))
    _ <- Effect.sync(() => expect(Exit.isFailure(exit)).toBe(true))
    _ <- Effect.sync(() => expect(getFailureError(exit)).toMatchObject({
      code: "invalid_country_code"
      countryCode: "USA"
    }))
    => expect(client.connect).not.toHaveBeenCalled()
  }))

  it("returns Redis command failures as result errors", () => Effect.runPromise(effect {
    commandError = Error("boom")
    client = createClient({}, { hGet: () => Promise.reject(commandError) })
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    exit <- Effect.exit(storage.readCountryVoteTotals("DE"))
    _ <- Effect.sync(() => expect(Exit.isFailure(exit)).toBe(true))
    => expect(getFailureError(exit)).toMatchObject({
      code: "redis_command_failed"
      cause: commandError
    })
  }))

  => it("returns Redis connection failures as result errors", () => Effect.runPromise(effect {
    connectionError = Error("refused")
    client = createClient({}, { connect: () => Promise.reject(connectionError) })
    storage = createRedisVoteStorage({
      env: envWithRedisUrl
      clientFactory: () => client
    })
    exit <- Effect.exit(storage.readCountryVoteTotals("CA"))
    _ <- Effect.sync(() => expect(Exit.isFailure(exit)).toBe(true))
    => expect(getFailureError(exit)).toMatchObject({
      code: "redis_connection_failed"
      cause: connectionError
    })
  }))
)
