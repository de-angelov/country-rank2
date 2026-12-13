import { fail as throwTestError } from "node:assert/strict"
import { Effect, Function } from "effect"
import { beforeEach, describe, expect, it, vi } from "vitest"
import { action, handleVoteRequest, validateVoteRequest } from "../app/routes/votes.server.fun"
import * as voteStorage from "../app/votes/storage.server.fun"

voteActionRouteSuite = describe("vote action route", () =>
  vi.mock("../app/votes/storage.server.fun", (importOriginal: () => Promise<typeof voteStorage>) =>
    Effect.runPromise(effect {
      storage <- Effect.tryPromise(importOriginal)
      => {
        ...storage
        incrementCountryVoteTotal: vi.fn()
      }
    })
  )

  beforeEach(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReset())

  describe("validateVoteRequest", () =>
    it("accepts supported country codes and vote types", () =>
      result = validateVoteRequest({
        countryCode: "jp"
        voteType: "like"
      })
      expect(result.ok).toBe(true)
      => match result.ok
        | true =>
            expect(result.data.countryCode).toBe("JP")
            expect(result.data.voteType).toBe("like")
            => expect(result.data.voteKind).toBeDefined()
        | false => Function.constVoid()
    )

    it("accepts alternative field names and casings", () =>
      result = validateVoteRequest({
        code: "FR"
        voteKind: "Dislike"
      })
      expect(result.ok).toBe(true)
      => match result.ok
        | true =>
            expect(result.data.countryCode).toBe("FR")
            => expect(result.data.voteType).toBe("dislike")
        | false => Function.constVoid()
    )

    it("accepts domain vote tags without accepting unrelated object tags", () =>
      expect(validateVoteRequest({ code: "JP", kind: { _tag: "Like" } }).ok).toBe(true)
      => expect(validateVoteRequest({ code: "JP", kind: { _tag: "like" } }).ok).toBe(false)
    )

    => it("returns typed validation errors for unsupported country code and invalid vote type", () =>
      result = validateVoteRequest({
        countryCode: "XX"
        voteType: "upvote"
      })
      expect(result.ok).toBe(false)
      => match not result.ok
        | true =>
            expect(result.error).toEqual({
              code: "invalid_vote_request"
              message: "Vote request payload is invalid."
              fieldErrors: {
                countryCode: "Country code must match a supported country."
                voteType: "Vote type must be like or dislike."
              }
            })
        | false => Function.constVoid()
    )
  )

  => describe("action handler", () =>
    it("increments vote total for valid FormData payload", () => Effect.runPromise(effect {
      _ <- Effect.sync(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReturnValue(Effect.succeed({
        countryCode: "JP"
        likes: 7
        dislikes: 4
      })))
      formData = FormData()
      _ <- Effect.sync(() => formData.set("countryCode", "jp"))
      _ <- Effect.sync(() => formData.set("voteType", "dislike"))
      response <- Effect.tryPromise(() => action({
        request: Request("https://example.test/votes", {
          method: "POST"
          body: formData
        })
      }))
      _ <- Effect.sync(() => expect(response.status).toBe(200))
      body <- js response.json()
      _ <- Effect.sync(() => expect(body).toEqual({
        ok: true
        "data": {
          countryCode: "JP"
          voteType: "dislike"
          totals: {
            likes: 7
            dislikes: 4
          }
        }
      }))
      => expect(voteStorage.incrementCountryVoteTotal).toHaveBeenCalledWith("JP", "dislike")
    }))

    it("increments vote total for valid JSON payload", () => Effect.runPromise(effect {
      _ <- Effect.sync(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReturnValue(Effect.succeed({
        countryCode: "US"
        likes: 12
        dislikes: 2
      })))
      response <- Effect.tryPromise(() => action({
        request: Request("https://example.test/votes", {
          method: "POST"
          headers: Headers([["content-type", "application/json"]])
          body: JSON.stringify({
            countryCode: "US"
            voteType: "like"
          })
        })
      }))
      _ <- Effect.sync(() => expect(response.status).toBe(200))
      body <- js response.json()
      _ <- Effect.sync(() => expect(body).toEqual({
        ok: true
        "data": {
          countryCode: "US"
          voteType: "like"
          totals: {
            likes: 12
            dislikes: 2
          }
        }
      }))
      => expect(voteStorage.incrementCountryVoteTotal).toHaveBeenCalledWith("US", "like")
    }))

    it("returns typed validation error response for invalid JSON payload", () => Effect.runPromise(effect {
      response <- Effect.tryPromise(() => action({
        request: Request("https://example.test/votes", {
          method: "POST"
          headers: Headers([["content-type", "application/json"]])
          body: JSON.stringify({
            countryCode: "XX"
            voteType: "upvote"
          })
        })
      }))
      _ <- Effect.sync(() => expect(response.status).toBe(400))
      body <- js response.json()
      _ <- Effect.sync(() => expect(body).toEqual({
        ok: false
        "error": {
          code: "invalid_vote_request"
          message: "Vote request payload is invalid."
          fieldErrors: {
            countryCode: "Country code must match a supported country."
            voteType: "Vote type must be like or dislike."
          }
        }
      }))
      => expect(voteStorage.incrementCountryVoteTotal).not.toHaveBeenCalled()
    }))

    it("returns 503 when Redis command fails", () => Effect.runPromise(effect {
      _ <- Effect.sync(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReturnValue(Effect.fail({
        code: "redis_command_failed"
        message: "Failed to increment country vote total in Redis."
        cause: Error("connection reset")
      })))
      response <- Effect.tryPromise(() => action({
        request: Request("https://example.test/votes", {
          method: "POST"
          headers: Headers([["content-type", "application/json"]])
          body: JSON.stringify({
            countryCode: "DE"
            voteType: "like"
          })
        })
      }))
      _ <- Effect.sync(() => expect(response.status).toBe(503))
      body <- js response.json()
      => expect(body).toEqual({
        ok: false
        "error": {
          code: "redis_command_failed"
          message: "Failed to increment country vote total in Redis."
        }
      })
    }))

    it("returns 503 when Redis config is missing", () => Effect.runPromise(effect {
      _ <- Effect.sync(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReturnValue(Effect.fail({
        code: "missing_redis_config"
        message: "REDIS_URL must be set."
        envVar: "REDIS_URL"
      })))
      response <- Effect.tryPromise(() => handleVoteRequest(Request("https://example.test/votes", {
        method: "POST"
        headers: Headers([["content-type", "application/json"]])
        body: JSON.stringify({
          countryCode: "FR"
          voteType: "dislike"
        })
      })))
      _ <- Effect.sync(() => expect(response.status).toBe(503))
      body <- js response.json()
      => expect(body).toEqual({
        ok: false
        "error": {
          code: "missing_redis_config"
          message: "REDIS_URL must be set."
          envVar: "REDIS_URL"
        }
      })
    }))

    it("returns validation errors for malformed JSON", () => Effect.runPromise(effect {
      response <- Effect.tryPromise(() => handleVoteRequest(Request("https://example.test/votes", {
        method: "POST"
        headers: Headers([["content-type", "application/json"]])
        body: "\{"
      })))
      _ <- Effect.sync(() => expect(response.status).toBe(400))
      => expect(voteStorage.incrementCountryVoteTotal).not.toHaveBeenCalled()
    }))

    it("returns 500 when storage throws an unexpected error", () => Effect.runPromise(effect {
      request = Request("https://example.test/votes", {
        method: "POST"
        headers: Headers([["content-type", "application/json"]])
        body: JSON.stringify({ countryCode: "JP", voteType: "like" })
      })
      response <- Effect.tryPromise(() => handleVoteRequest(request, () => throwTestError(Error("unexpected"))))
      _ <- Effect.sync(() => expect(response.status).toBe(500))
      body <- js response.json()
      => expect(body).toMatchObject({
        ok: false
        "error": { code: "redis_command_failed" }
      })
    }))

    => it("supports a Promise-returning storage adapter", () => Effect.runPromise(effect {
      _ <- Effect.sync(() => vi.mocked(voteStorage.incrementCountryVoteTotal).mockReturnValue(Promise.resolve({
        countryCode: "JP"
        likes: 2
        dislikes: 1
      })))
      response <- Effect.tryPromise(() => handleVoteRequest(Request("https://example.test/votes", {
        method: "POST"
        headers: Headers([["content-type", "application/json"]])
        body: JSON.stringify({ countryCode: "JP", voteType: "like" })
      })))
      _ <- Effect.sync(() => expect(response.status).toBe(200))
      body <- js response.json()
      => expect(body).toMatchObject({ "data": { totals: { likes: 2, dislikes: 1 } } })
    }))
  )
)
