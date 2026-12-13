import { Array, Effect, Option } from "effect"
import { describe, expect, it, vi } from "vitest"
import { countryFixtures } from "../app/countries/fixtures.fun"
import { createFallbackCountries, logRedisTotalsError, mergeCountriesWithVoteTotals, readCountriesWithVoteTotals } from "../app/countries/redis-totals.server.fun"
import type { Country } from "../app/countries/country.fun"
import type { VoteTotals, VoteTotalsByCountry, RedisVoteStorageError } from "../app/votes/storage.server.fun"

sampleFixtures: Array<Country> = [
  {
    code: "BG"
    name: "Bulgaria"
    capital: "Sofia"
    flagImageUrl: "https://example.com/bg.svg"
    factSnippet: "Oldest country in Europe that hasn't changed its name."
    likes: 999
    dislikes: 888
  },
  {
    code: "US"
    name: "United States"
    capital: "Washington, D.C."
    flagImageUrl: "https://example.com/us.svg"
    factSnippet: "Home to Yellowstone, the world's first national park."
    likes: 500
    dislikes: 300
  },
  {
    code: "JP"
    name: "Japan"
    capital: "Tokyo"
    flagImageUrl: "https://example.com/jp.svg"
    factSnippet: "An island archipelago featuring Mount Fuji."
    likes: 200
    dislikes: 100
  }
]

redisTotalsServerSuite = describe("redis-totals.server", () =>
  describe("pure helpers", () =>
    it("mergeCountriesWithVoteTotals updates likes/dislikes from Redis totals and defaults unvoted to 0", () =>
      mockTotals: VoteTotalsByCountry = Map([
        [
          "BG",
          {
            countryCode: "BG"
            likes: 42
            dislikes: 3
          }
        ],
        [
          "US",
          {
            countryCode: "US"
            likes: 17
            dislikes: 0
          }
        ]
      ])
      merged = mergeCountriesWithVoteTotals(sampleFixtures, mockTotals)
      expect(merged).toHaveLength(3)
      bg = Option.getOrThrow(Array.findFirst(merged, (c) => c.code #= "BG"))
      expect(bg).toBeDefined()
      expect(bg.likes).toBe(42)
      expect(bg.dislikes).toBe(3)
      expect(bg.name).toBe("Bulgaria")
      expect(bg.capital).toBe("Sofia")
      expect(bg.factSnippet).toBe(Array.getUnsafe(sampleFixtures, 0).factSnippet)
      expect(bg.flagImageUrl).toBe(Array.getUnsafe(sampleFixtures, 0).flagImageUrl)
      us = Option.getOrThrow(Array.findFirst(merged, (c) => c.code #= "US"))
      expect(us.likes).toBe(17)
      expect(us.dislikes).toBe(0)
      jp = Option.getOrThrow(Array.findFirst(merged, (c) => c.code #= "JP"))
      expect(jp.likes).toBe(0)
      expect(jp.dislikes).toBe(0)
      => expect(jp.name).toBe("Japan")
    )

    it("createFallbackCountries sets likes and dislikes to 0 while preserving metadata", () =>
      fallbacks = createFallbackCountries(sampleFixtures)
      expect(fallbacks).toHaveLength(3)
      Array.forEach(fallbacks, (country) =>
        expect(country.likes).toBe(0)
        => expect(country.dislikes).toBe(0)
      )
      expect(Array.getUnsafe(fallbacks, 0).code).toBe("BG")
      expect(Array.getUnsafe(fallbacks, 0).name).toBe("Bulgaria")
      expect(Array.getUnsafe(fallbacks, 1).code).toBe("US")
      => expect(Array.getUnsafe(fallbacks, 2).code).toBe("JP")
    )

    => it("logRedisTotalsError delegates to provided logger.error", () =>
      mockLogger = { "error": vi.fn() }
      err = Error("Redis down")
      logRedisTotalsError(err, mockLogger)
      expect(mockLogger.error).toHaveBeenCalledTimes(1)
      => expect(mockLogger.error).toHaveBeenCalledWith({ cause: err }, expect.stringContaining("Failed to read country vote totals from Redis"))
    )
  )

  => describe("readCountriesWithVoteTotals Effect execution", () =>
    it("merges fixture countries with mock Redis totals on success", () => Effect.runPromise(effect {
      mockTotals: VoteTotalsByCountry = Map([
        [
          "BG",
          {
            countryCode: "BG"
            likes: 88
            dislikes: 12
          }
        ]
      ])
      mockLogger = { "error": vi.fn() }
      readTotals = () => Effect.succeed(mockTotals)
      totalsEffect = readCountriesWithVoteTotals({
        readTotals
        fixtures: sampleFixtures
        logger: mockLogger
      })
      result <- totalsEffect
      _ <- Effect.sync(() => expect(result).toHaveLength(3))
      bg = Option.getOrThrow(Array.findFirst(result, (c) => c.code #= "BG"))
      _ <- Effect.sync(() => expect(bg.likes).toBe(88))
      _ <- Effect.sync(() => expect(bg.dislikes).toBe(12))
      us = Option.getOrThrow(Array.findFirst(result, (c) => c.code #= "US"))
      _ <- Effect.sync(() => expect(us.likes).toBe(0))
      _ <- Effect.sync(() => expect(us.dislikes).toBe(0))
      jp = Option.getOrThrow(Array.findFirst(result, (c) => c.code #= "JP"))
      _ <- Effect.sync(() => expect(jp.likes).toBe(0))
      _ <- Effect.sync(() => expect(jp.dislikes).toBe(0))
      => expect(mockLogger.error).not.toHaveBeenCalled()
    }))

    it("falls back to zero likes/dislikes and logs error on Redis connection failure", () => Effect.runPromise(effect {
      redisError: RedisVoteStorageError = {
        code: "redis_connection_failed"
        message: "Could not connect to Redis instance"
        cause: Error("ECONNREFUSED")
      }
      mockLogger = { "error": vi.fn() }
      readTotals = () => Effect.fail(redisError)
      totalsEffect = readCountriesWithVoteTotals({
        readTotals
        fixtures: sampleFixtures
        logger: mockLogger
      })
      result <- totalsEffect
      _ <- Effect.sync(() => expect(result).toHaveLength(3))
      _ <- Effect.sync(() => Array.forEach(result, (country) =>
        expect(country.likes).toBe(0)
        => expect(country.dislikes).toBe(0)
      ))
      _ <- Effect.sync(() => expect(mockLogger.error).toHaveBeenCalledTimes(1))
      => expect(mockLogger.error).toHaveBeenCalledWith({ cause: redisError }, expect.stringContaining("Failed to read country vote totals from Redis"))
    }))

    it("falls back to zero likes/dislikes on missing Redis config error", () => Effect.runPromise(effect {
      redisError: RedisVoteStorageError = {
        code: "missing_redis_config"
        message: "REDIS_URL environment variable is missing"
        envVar: "REDIS_URL"
      }
      mockLogger = { "error": vi.fn() }
      readTotals = () => Effect.fail(redisError)
      result <- readCountriesWithVoteTotals({
        readTotals
        fixtures: sampleFixtures
        logger: mockLogger
      })
      _ <- Effect.sync(() => expect(result).toHaveLength(3))
      _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).code).toBe("BG"))
      _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).likes).toBe(0))
      _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).dislikes).toBe(0))
      => expect(mockLogger.error).toHaveBeenCalledTimes(1)
    }))

    it("falls back to zero likes/dislikes on command failure", () => Effect.runPromise(effect {
      redisError: RedisVoteStorageError = {
        code: "redis_command_failed"
        message: "hGetAll command timed out"
        cause: Error("ETIMEDOUT")
      }
      mockLogger = { "error": vi.fn() }
      readTotals = () => Effect.fail(redisError)
      result <- readCountriesWithVoteTotals({
        readTotals
        fixtures: sampleFixtures
        logger: mockLogger
      })
      _ <- Effect.sync(() => expect(result).toHaveLength(3))
      _ <- Effect.sync(() => expect(Array.every(result, (c) => c.likes #= 0 and c.dislikes #= 0)).toBe(true))
      => expect(mockLogger.error).toHaveBeenCalledTimes(1)
    }))

    => it("works with real fixtures and maps all 249 countries", () => Effect.runPromise(effect {
      mockTotals: VoteTotalsByCountry = Map([
        [
          "AD",
          {
            countryCode: "AD"
            likes: 1234
            dislikes: 56
          }
        ]
      ])
      result <- readCountriesWithVoteTotals({
        readTotals: () => Effect.succeed(mockTotals)
        fixtures: countryFixtures
      })
      _ <- Effect.sync(() => expect(result).toHaveLength(249))
      _ <- Effect.sync(() => expect(result).toHaveLength(countryFixtures.length))
      ad = Option.getOrThrow(Array.findFirst(result, (c) => c.code #= "AD"))
      _ <- Effect.sync(() => expect(ad.name).toBe("Andorra"))
      _ <- Effect.sync(() => expect(ad.likes).toBe(1234))
      _ <- Effect.sync(() => expect(ad.dislikes).toBe(56))
      other = Option.getOrThrow(Array.findFirst(result, (c) => c.code #! "AD"))
      _ <- Effect.sync(() => expect(other.likes).toBe(0))
      => expect(other.dislikes).toBe(0)
    }))
  )
)
