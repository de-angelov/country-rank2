import { Array, Effect, Function, Option } from "effect"
import { describe, expect, it } from "vitest"
import React from "react"
import { renderToString } from "react-dom/server"
import { MemoryRouter } from "react-router"
import type { Country } from "../app/countries/country.fun"
import { HighestFirst, LowestFirst, parseRankingOrder, sortCountriesByLikes } from "../app/countries/ranking.fun"
import { readTopLikedCountries, loadTopLikedRouteData, loader } from "../app/routes/top-liked/top-liked.server.fun"
import { TopLiked } from "../app/routes/top-liked/top-liked.funx"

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
    dislikes: 30
  },
  {
    code: "CA"
    name: "Canada"
    capital: "Ottawa"
    factSnippet: "Maple syrup and mountains."
    flagImageUrl: "https://flagcdn.com/ca.svg"
    likes: 450
    dislikes: 15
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

topLikedSortingHelpersSuite = describe("top-liked sorting helpers", () =>
  it("sortCountriesByLikes sorts highest likes first and breaks ties alphabetically by name", () =>
    sorted = sortCountriesByLikes(mockCountries, HighestFirst)
    expect(Array.map(sorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    expect(Array.getUnsafe(sorted, 0).likes).toBe(1200)
    expect(Array.getUnsafe(sorted, 1).name).toBe("Brazil")
    expect(Array.getUnsafe(sorted, 2).name).toBe("Canada")
    => expect(Array.getUnsafe(sorted, 3).likes).toBe(80)
  )

  it("sortCountriesByLikes inverts descending order so lowest likes come first", () =>
    sorted = sortCountriesByLikes(mockCountries, LowestFirst)
    expect(Array.map(sorted, (c) => c.code)).toEqual(["IS", "CA", "BR", "JP"])
    expect(Array.getUnsafe(sorted, 0).likes).toBe(80)
    expect(Array.getUnsafe(sorted, 1).name).toBe("Canada")
    expect(Array.getUnsafe(sorted, 2).name).toBe("Brazil")
    => expect(Array.getUnsafe(sorted, 3).likes).toBe(1200)
  )

  it("sortCountriesByLikes defaults to highest-first when order is omitted or highest-first", () =>
    defaultSorted = sortCountriesByLikes(mockCountries)
    expect(Array.map(defaultSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    highestStrSorted = sortCountriesByLikes(mockCountries, HighestFirst)
    expect(Array.map(highestStrSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
    highestVariantSorted = sortCountriesByLikes(mockCountries, HighestFirst)
    => expect(Array.map(highestVariantSorted, (c) => c.code)).toEqual(["JP", "BR", "CA", "IS"])
  )

  it("sortCountriesByLikes sorts lowest-first when order is lowest-first string or variant", () =>
    lowestStrSorted = sortCountriesByLikes(mockCountries, LowestFirst)
    expect(Array.map(lowestStrSorted, (c) => c.code)).toEqual(["IS", "CA", "BR", "JP"])
    lowestVariantSorted = sortCountriesByLikes(mockCountries, LowestFirst)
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

topLikedServerLoaderAndEffectWorkflowSuite = describe("top-liked server loader and Effect workflow", () =>
  it("readTopLikedCountries Effect pipeline returns sorted countries using mock options", () => Effect.runPromise(effect {
    totalsMap = Map([
      [
        "JP",
        {
          countryCode: "JP"
          likes: 500
          dislikes: 10
        }
      ],
      [
        "BR",
        {
          countryCode: "BR"
          likes: 200
          dislikes: 5
        }
      ],
      [
        "CA",
        {
          countryCode: "CA"
          likes: 800
          dislikes: 2
        }
      ]
    ])
    result <- readTopLikedCountries({
      readTotals: () => Effect.succeed(totalsMap)
      fixtures: mockCountries
    })
    _ <- Effect.sync(() => expect(result.length).toBe(mockCountries.length))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).code).toBe("CA"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).likes).toBe(800))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 1).code).toBe("JP"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 1).likes).toBe(500))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 2).code).toBe("BR"))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 2).likes).toBe(200))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 3).code).toBe("IS"))
    => expect(Array.getUnsafe(result, 3).likes).toBe(0)
  }))

  it("readTopLikedCountries supports sorting lowest-first via options", () => Effect.runPromise(effect {
    totalsMap = Map([
      [
        "JP",
        {
          countryCode: "JP"
          likes: 500
          dislikes: 10
        }
      ],
      [
        "CA",
        {
          countryCode: "CA"
          likes: 800
          dislikes: 2
        }
      ]
    ])
    result <- readTopLikedCountries({
      readTotals: () => Effect.succeed(totalsMap)
      fixtures: mockCountries
      order: "lowest-first"
    })
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, 0).likes).toBe(0))
    _ <- Effect.sync(() => expect(Array.getUnsafe(result, result.length - 1).code).toBe("CA"))
    => expect(Array.getUnsafe(result, result.length - 1).likes).toBe(800)
  }))

  it("readTopLikedCountries gracefully falls back to 0 totals on Redis read error", () => Effect.runPromise(effect {
    errorLogger = { "error": () => Function.constVoid() }
    result <- readTopLikedCountries({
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

  it("loadTopLikedRouteData executes Effect and wraps result in countries object", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadTopLikedRouteData({
      fixtures: mockCountries
      readTotals: () => Effect.succeed(Map())
    }))
    _ <- Effect.sync(() => expect(routeData).toHaveProperty("countries"))
    _ <- Effect.sync(() => expect(Array.isArray(routeData.countries)).toBe(true))
    => expect(routeData.countries.length).toBe(mockCountries.length)
  }))

  => it("loader parses order search param from request url", () => Effect.runPromise(effect {
    lowestRequest = Request("https://countryrank.example.com/top-liked?order=lowest-first")
    lowestData <- Effect.tryPromise(() => loader({ request: lowestRequest }))
    _ <- Effect.sync(() => expect(Array.isArray(lowestData.countries)).toBe(true))
    highestRequest = Request("https://countryrank.example.com/top-liked?order=highest-first")
    highestData <- Effect.tryPromise(() => loader({ request: highestRequest }))
    _ <- Effect.sync(() => expect(Array.isArray(highestData.countries)).toBe(true))
    unrelatedParamRequest = Request("https://countryrank.example.com/top-liked?note=order%3Dlowest-first&order=highest-first")
    unrelatedParamData <- Effect.tryPromise(() => loader({ request: unrelatedParamRequest }))
    _ <- Effect.sync(() => expect(Array.map(unrelatedParamData.countries, (country) => country.code)).toEqual(Array.map(highestData.countries, (country) => country.code)))
    unrelatedValueRequest = Request("https://countryrank.example.com/top-liked?order=almost-lowest-first")
    unrelatedValueData <- Effect.tryPromise(() => loader({ request: unrelatedValueRequest }))
    _ <- Effect.sync(() => expect(Array.map(unrelatedValueData.countries, (country) => country.code)).toEqual(Array.map(highestData.countries, (country) => country.code)))
    emptyArgsData <- Effect.tryPromise(() => loader())
    _ <- Effect.sync(() => expect(Array.isArray(emptyArgsData.countries)).toBe(true))
    optionCountries = Array.map(mockCountries, (country) => {
      ...country
      likes: match country.code #= "JP"
        | true => 9
        | false => 1
    })
    optionData <- Effect.tryPromise(() => loader(Option.getOrUndefined(Option.none()), {
      fixtures: optionCountries
      readTotals: () => Effect.succeed(Map([
        [
          "JP",
          {
            countryCode: "JP"
            likes: 9
            dislikes: 0
          }
        ]
      ]))
      order: "lowest-first"
    }))
    _ <- Effect.sync(() => expect(Option.getOrThrow(Array.findFirst(optionData.countries, (country) => country.code #= "JP")).likes).toBe(9))
    exactValueRequest = Request("https://countryrank.example.com/top-liked?order=almost-lowest-first")
    exactValueData <- Effect.tryPromise(() => loader({ request: exactValueRequest }))
    => expect(Array.map(exactValueData.countries, (country) => country.code)).toEqual(Array.map(highestData.countries, (country) => country.code))
  }))
)

topLikedRenderingSuite = describe("TopLiked component rendering", () =>
  it("renders when React supplies an empty props object", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopLiked, {})))
    => expect(html).toContain("No countries available.")
  )

  it("renders page wrapped in AppShell with header and RankingOrderControls", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopLiked, { countries: mockCountries })))
    expect(html).toContain("Top Liked Countries")
    expect(html).toContain("Community favorites ranked by total likes")
    expect(html).toContain("Highest First")
    expect(html).toContain("Lowest First")
    expect(html).toContain("aria-label=\"Ranking order\"")
    expect(html).toContain("aria-label=\"Top Liked Countries\"")
    => expect(html).toContain("Country Rank")
  )

  it("renders countries in ranked order with like badges and progress", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopLiked, { countries: mockCountries })))
    expect(html).toContain("aria-label=\"Rank 1\"")
    expect(html).toContain("aria-label=\"Rank 2\"")
    expect(html).toContain("aria-label=\"Rank 3\"")
    expect(html).toContain("aria-label=\"Rank 4\"")
    expect(html).toContain("Japan")
    expect(html).toContain("1,200 likes")
    => expect(html).toContain("bg-vote-like")
  )

  it("renders lowest-first order correctly when initialOrder is LowestFirst", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopLiked, {
      countries: mockCountries
      initialOrder: LowestFirst
    })))
    expect(html).toContain("Top Liked Countries")
    expect(html).toContain("aria-label=\"Rank 4\"")
    => expect(html).toContain("aria-label=\"Rank 1\"")
  )

  => it("renders empty state message when countries array is empty", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(TopLiked, { countries: [] })))
    => expect(html).toContain("No countries available.")
  )
)
