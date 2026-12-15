import { Option } from "effect"
import { describe, expect, it } from "vitest"
import { Initial, Url, Editing, Synced, InitialQuery, UrlQuery, reconcileSearchState, searchInputFor, searchQueryFor } from "../app/routes/home/use-country-search.fun"

initialSnapshot = {
  locationKey: "initial"
  initialSearch: Option.none()
  state: Initial
}

searchStateSuite = describe("country search state", () =>
  it("starts from the initial query", () =>
    expect(searchInputFor(Initial, "canada", "brazil")).toBe("canada")
    => expect(searchQueryFor(Initial, "canada", "brazil")).toBe("canada")
  )

  it("switches to the URL query when the location changes externally", () =>
    next = reconcileSearchState(initialSnapshot, Option.none(), "next", "japan", "PUSH")
    expect(next.state._tag).toBe("Url")
    expect(searchInputFor(next.state, "", "japan")).toBe("japan")
    => expect(searchQueryFor(next.state, "", "japan")).toBe("japan")
  )

  it("keeps a committed input across its own replace navigation", () =>
    committed = { ...initialSnapshot, state: Synced("hello world", "initial") }
    next = reconcileSearchState(committed, Option.none(), "committed", "hello world", "REPLACE")
    expect(next.state._tag).toBe("Synced")
    expect(searchInputFor(next.state, "", "hello world")).toBe("hello world")
    after = reconcileSearchState(next, Option.none(), "elsewhere", "other", "PUSH")
    expect(after.state._tag).toBe("Url")
    => expect(searchInputFor(after.state, "", "other")).toBe("other")
  )

  it("keeps the initial query while editing from the initial source", () =>
    state = Editing(InitialQuery, "can")
    expect(searchQueryFor(state, "canada", "brazil")).toBe("canada")
    => expect(searchInputFor(state, "canada", "brazil")).toBe("can")
  )

  it("uses the URL query while editing from the URL source", () =>
    state = Editing(UrlQuery, "jap")
    expect(searchQueryFor(state, "canada", "japan")).toBe("japan")
    => expect(searchInputFor(state, "canada", "japan")).toBe("jap")
  )

  => it("resets to the initial query when the initialSearch prop changes", () =>
    next = reconcileSearchState(initialSnapshot, Option.some("france"), "initial", "brazil", "PUSH")
    expect(next.state._tag).toBe("Initial")
    => expect(searchInputFor(next.state, "france", "brazil")).toBe("france")
  )
)
