import { Array, Effect, Function, Predicate } from "effect"
import { describe, expect, it } from "vitest"
import React from "react"
import { renderToString } from "react-dom/server"
import { MemoryRouter, RouterProvider, createMemoryRouter } from "react-router"
import type { Country } from "../app/countries/country.fun"
import { HighestFirst, LowestFirst, parseRankingOrder, sortCountriesByDislikes } from "../app/countries/ranking.fun"
import { readTopDislikedCountries, loadTopDislikedRouteData, loader } from "../app/routes/top-disliked/top-disliked.server.fun"
import TopDislikedDefault, { TopDisliked } from "../app/routes/top-disliked/top-disliked.funx"

mockCountries: Array<Country> = [
  {
    code: "BR"
    name: "Brazil"
    capital: "Brasília"
    factSnippet: "Rainforests, carnival, and football."
    flagImageUrl: "https://flagcdn.com/br.svg"
    likes: 450
    dislikes: 20
  },
  {
    code: "JP"
    name: "Japan"
    capital: "Tokyo"
    factSnippet: "Vending machines and bullet trains."
    flagImageUrl: "https://flagcdn.com/jp.svg"
    likes: 1200
    dislikes: 80
  },
  {
    code: "CA"
    name: "Canada"
    capital: "Ottawa"
    factSnippet: "Maple syrup and mountains."
    flagImageUrl: "https://flagcdn.com/ca.svg"
    likes: 450
    dislikes: 20
  },
  {
    code: "IS"
    name: "Iceland"
    capital: "Reykjavik"
    factSnippet: "Volcanoes, hot springs, and glaciers."
    flagImageUrl: "https://flagcdn.com/is.svg"
    likes: 80
    dislikes: 5
  }
]

topDislikedSortingHelpersSuite = describe("top-disliked sorting helpers", () =>
  it("sortCountriesByDislikes sorts highest dislikes first and breaks ties alphabetically by name", () =>
    sorted = sortCountriesByDislikes(mockCountries, HighestFirst)
    expect(Array.map(sorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    expect(Array.getUnsafe(sorted, 0).dislikes).toBe(80)
    expect(Array.getUnsafe(sorted, 1).name).toBe("Brazil")
    expect(Array.getUnsafe(sorted, 2).name).toBe("Canada")
    => expect(Array.getUnsafe(sorted, 3).dislikes).toBe(5)
  )

  it("sortCountriesByDislikes inverts descending order so lowest dislikes come first", () =>
    sorted = sortCountriesByDislikes(mockCountries, LowestFirst)
    expect(Array.map(sorted, (c) => c.code)).toEqual(["IS", "CA", "BR", "JP"])
    expect(Array.getUnsafe(sorted, 0).dislikes).toBe(5)
    expect(Array.getUnsafe(sorted, 1).name).toBe("Canada")
    expect(Array.getUnsafe(sorted, 2).name).toBe("Brazil")
    => expect(Array.getUnsafe(sorted, 3).dislikes).toBe(80)
  )

  it("sortCountriesByDislikes defaults to highest-first when order is omitted or highest-first", () =>
    defaultSorted = sortCountriesByDislikes(mockCountries)
    expect(Array.map(defaultSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    highestStrSorted = sortCountriesByDislikes(mockCountries, HighestFirst)
    expect(Array.map(highestStrSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    highestVariantSorted = sortCountriesByDislikes(mockCountries, HighestFirst)
    => expect(Array.map(highestVariantSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
  )

  it("sortCountriesByDislikes sorts lowest-first when order is lowest-first string or variant", () =>
    lowestStrSorted = sortCountriesByDislikes(mockCountries, LowestFirst)
    expect(Array.map(lowestStrSorted, (c) => c.code)).toEqual(["IS", "CA", "BR", "JP"])
    lowestVariantSorted = sortCountriesByDislikes(mockCountries, LowestFirst)
    => expect(Array.map(lowestVariantSorted, (c) => c.code)).toEqual(["IS", "CA", "BR", "JP"])
  )

  => it("parseRankingOrder turns untrusted values into the ranking state", () =>
    expect(parseRankingOrder()._tag).toBe("HighestFirst")
    expect(parseRankingOrder("highest-first")._tag).toBe("HighestFirst")
    expect(parseRankingOrder(HighestFirst)._tag).toBe("HighestFirst")
    expect(parseRankingOrder("lowest-first")._tag).toBe("LowestFirst")
    => expect(parseRankingOrder(LowestFirst)._tag).toBe("LowestFirst")
  )
)

topDislikedServerLoaderAndEffectWorkflowSuite = describe("top-disliked server loader and Effect workflow", () =>
  it("readTopDislikedCountries Effect pipeline returns sorted countries using mock options", () => Effect.runPromise(effect {
    totalsMap = Map([
      [
        "JP",
        {
          countryCode: "JP"
          likes: 500
          dislikes: 100
        }
      ],
      [
        "BR",
        {
          countryCode: "BR"
          likes: 200
          dislikes: 50
        }
      ],
      [
        "CA",
        {
          countryCode: "CA"
          likes: 800
          dislikes: 200
        }
      ]
    ])
    result <- readTopDislikedCountries({
      readTotals: () => Effect.succeed(totalsMap)
      fixtures: mockCountries
    })
    _ <- Effect.sync(() => expect(result.length).toBe(mockCountries.length))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).code).toBe("CA"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).dislikes).toBe(200))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 1).code).toBe("JP"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 1).dislikes).toBe(100))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 2).code).toBe("BR"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 2).dislikes).toBe(50))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 3).code).toBe("IS"))
    => expect(Array.getUnsafe(result, 3).dislikes).toBe(0)
  }))

  it("readTopDislikedCountries supports sorting lowest-first via options", () => Effect.runPromise(effect {
    totalsMap = Map([
      [
        "JP",
        {
          countryCode: "JP"
          likes: 500
          dislikes: 100
        }
      ],
      [
        "CA",
        {
          countryCode: "CA"
          likes: 800
          dislikes: 200
        }
      ]
    ])
    result <- readTopDislikedCountries({
      readTotals: () => Effect.succeed(totalsMap)
      fixtures: mockCountries
      order: "lowest-first"
    })
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).dislikes).toBe(0))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, result.length - 1).code).toBe("CA"))
    => expect(Array.getUnsafe(result, result.length - 1).dislikes).toBe(200)
  }))

  it("readTopDislikedCountries gracefully falls back to 0 totals on Redis read error", () => Effect.runPromise(effect {
    errorLogger = { "error": () => Function.constVoid() }
    result <- readTopDislikedCountries({
      readTotals: () => Effect.fail({
        code: "redis_connection_failed"
        message: "Connection failed"
        cause: Error("ECONNREFUSED")
      })
      fixtures: mockCountries
      logger: errorLogger
    })
    _ <- Effect.sync(() => expect(result.length).toBe(mockCountries.length))
    _ <- Effect.sync(() => expect(Array.every(result, (c) => c.likes #= 0 and c.dislikes #= 0)).toBe(true))
    => expect(Array.map(result, (c) => c.name)).toEqual(["Brazil", "Canada", "Iceland", "Japan"])
  }))

  it("loadTopDislikedRouteData executes Effect and wraps result in countries object", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadTopDislikedRouteData({
      fixtures: mockCountries
      readTotals: () => Effect.succeed(Map())
    }))
    _ <- Effect.sync(() => expect(routeData).toHaveProperty("countries"))
    _ <- Effect.sync(() => expect(Array.isArray(routeData.countries)).toBe(true))
    => expect(routeData.countries.length).toBe(mockCountries.length)
  }))

  => it("loader parses order search param from request url", () => Effect.runPromise(effect {
    lowestRequest = Request("https://countryrank.example.com/top-disliked?order=lowest-first")
    lowestData <- Effect.tryPromise(() => loader({ request: lowestRequest }))
    _ <- Effect.sync(() => expect(Array.isArray(lowestData.countries)).toBe(true))
    highestRequest = Request("https://countryrank.example.com/top-disliked?order=highest-first")
    highestData <- Effect.tryPromise(() => loader({ request: highestRequest }))
    _ <- Effect.sync(() => expect(Array.isArray(highestData.countries)).toBe(true))
    unrelatedRequest = Request("https://countryrank.example.com/top-disliked?note=order=lowest-first")
    unrelatedData <- Effect.tryPromise(() => loader({ request: unrelatedRequest }))
    _ <- Effect.sync(() => expect(Array.map(unrelatedData.countries, (country) => country.code)).toEqual(Array.map(highestData.countries, (country) => country.code)))
    emptyArgsData <- Effect.tryPromise(() => loader())
    => expect(Array.isArray(emptyArgsData.countries)).toBe(true)
  }))
)

topDislikedRenderingSuite = describe("TopDisliked component rendering", () =>
  it("exports TopDisliked as both a named export and a default export component", () =>
    expect(Predicate.isFunction(TopDisliked)).toBe(true)
    expect(Predicate.isFunction(TopDislikedDefault)).toBe(true)
    router = createMemoryRouter([
      {
        id: "disliked"
        path: "/"
        Component: TopDislikedDefault
      }
    ], {
      initialEntries: ["/"]
      hydrationData: { loaderData: { disliked: { countries: [] } } }
    })
    html = renderToString(React.createElement(RouterProvider, { router }))
    => expect(html).toContain("No countries available.")
  )

  it("uses router loader data and the order query parameter", () =>
    router = createMemoryRouter([
      {
        id: "disliked"
        path: "/"
        Component: TopDislikedDefault
      }
    ], {
      initialEntries: ["/?order=lowest-first"]
      hydrationData: {
        loaderData: { disliked: { countries: mockCountries } }
      }
    })
    html = renderToString(React.createElement(RouterProvider, { router }))
    expect(html).toContain("Iceland")
    expect(html.indexOf("Iceland")).toBeLessThan(html.indexOf("Japan"))
    => expect(html).toContain("aria-label=\"Top Disliked Countries\"")
  )

  it("accepts array loader data", () =>
    router = createMemoryRouter([
      {
        id: "disliked"
        path: "/"
        Component: TopDislikedDefault
      }
    ], {
      initialEntries: ["/?order=highest-first"]
      hydrationData: { loaderData: { disliked: mockCountries } }
    })
    html = renderToString(React.createElement(RouterProvider, { router }))
    expect(html.indexOf("Japan")).toBeGreaterThan(-1)
    => expect(html.indexOf("Japan")).toBeLessThan(html.indexOf("Iceland"))
  )

  it("gives the initial order prop precedence over the URL", () =>
    html = renderToString(React.createElement(MemoryRouter, { initialEntries: ["/?order=lowest-first"] }, React.createElement(TopDisliked, { countries: mockCountries, initialOrder: HighestFirst })))
    expect(html.indexOf("Japan")).toBeGreaterThan(-1)
    => expect(html.indexOf("Japan")).toBeLessThan(html.indexOf("Iceland"))
  )

  it("renders when React supplies an empty props object", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopDisliked, {})))
    => expect(html).toContain("No countries available.")
  )

  it("renders page wrapped in AppShell with header and RankingOrderControls", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopDisliked, { countries: mockCountries })))
    expect(html).toContain("Top Disliked Countries")
    expect(html).toContain("Community picks ranked by total dislikes")
    expect(html).toContain("Highest First")
    expect(html).toContain("Lowest First")
    expect(html).toContain("aria-label=\"Ranking order\"")
    expect(html).toContain("aria-label=\"Top Disliked Countries\"")
    => expect(html).toContain("Country Rank")
  )

  it("renders countries in ranked order with dislike badges and progress", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopDisliked, { countries: mockCountries })))
    expect(html).toContain("aria-label=\"Rank 1\"")
    expect(html).toContain("aria-label=\"Rank 2\"")
    expect(html).toContain("aria-label=\"Rank 3\"")
    expect(html).toContain("aria-label=\"Rank 4\"")
    expect(html).toContain("Japan")
    expect(html).toContain("80 dislikes")
    => expect(html).toContain("bg-vote-dislike")
  )

  it("renders lowest-first order correctly when initialOrder is LowestFirst", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopDisliked, {
      countries: mockCountries
      initialOrder: LowestFirst
    })))
    expect(html).toContain("Top Disliked Countries")
    expect(html).toContain("aria-label=\"Rank 4\"")
    => expect(html).toContain("aria-label=\"Rank 1\"")
  )

  => it("renders empty state message when countries array is empty", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopDisliked, { countries: [] })))
    => expect(html).toContain("No countries available.")
  )
)
