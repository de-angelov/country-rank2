import { describe, expect, it } from "vitest"
import { loader as homeLoader } from "../app/routes/home/home.funx"
import { loader as topLikedLoader } from "../app/routes/top-liked/top-liked.funx"
import { loader as topDislikedLoader } from "../app/routes/top-disliked/top-disliked.funx"
import { action } from "../app/routes/votes.fun"
import { updateSearchParam } from "../app/lib/search-params.fun"

routeEntryPointsSuite = describe("FunScript route entry points", () =>
  it("returns resolved route data to React Router", () => Effect.runPromise(effect {
    home <- Effect.tryPromise(() => homeLoader())
    liked <- Effect.tryPromise(() => topLikedLoader({ request: Request("http://localhost/top-liked") }))
    disliked <- Effect.tryPromise(() => topDislikedLoader({ request: Request("http://localhost/top-disliked") }))
    _ <- Effect.sync(() => expect(home.countries.length).toBeGreaterThan(0))
    _ <- Effect.sync(() => expect(liked.countries.length).toBe(home.countries.length))
    => expect(disliked.countries.length).toBe(home.countries.length)
  }))

  it("preserves unrelated and repeated URL parameters when changing search", () =>
    previous = URLSearchParams("tag=one&tag=two&q=old")
    updated = updateSearchParam(previous, "q", "New Zealand")
    expect(updated.getAll("tag")).toEqual(["one", "two"])
    expect(updated.get("q")).toBe("New Zealand")
    expect(previous.get("q")).toBe("old")
    => expect(updateSearchParam(updated, "q", "").has("q")).toBe(false)
  )

  => it("routes vote submissions to the server action", () => Effect.runPromise(effect {
    response <- Effect.tryPromise(() => action({
      request: Request("http://localhost/votes", {
        method: "POST"
        headers: Headers([["content-type", "application/json"]])
        body: JSON.stringify({})
      })
    }))
    _ <- Effect.sync(() => expect(response.status).toBe(400))
    body <- js response.json()
    => expect(body).toMatchObject({ ok: false, "error": { code: "invalid_vote_request" } })
  }))
)
