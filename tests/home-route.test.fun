import { Array, Effect, Function, Option } from "effect"
import { describe, expect, it } from "vitest"
import React from "react"
import { renderToString } from "react-dom/server"
import { MemoryRouter } from "react-router"
import type { ShouldRevalidateFunctionArgs } from "react-router"
import type { Country } from "../app/countries/country.fun"
import { loadHomeRouteData, loader } from "../app/routes/home/home.server.fun"
import { Home, filterCountriesByName, sortCountriesByDisplayName, SEARCH_DEBOUNCE_MS, shouldRevalidate } from "../app/routes/home/home.funx"

mockCountries: Array<Country> = [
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
    code: "BR"
    name: "Brazil"
    capital: "Brasília"
    factSnippet: "Rainforests, carnival, and football."
    flagImageUrl: "https://flagcdn.com/br.svg"
    likes: 450
    dislikes: 20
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

revalidationArgs = (current: String, next: String): ShouldRevalidateFunctionArgs => {
  currentUrl: Option.getOrThrow(Option.try(() => URL(current, "https://country-rank.test")))
  nextUrl: Option.getOrThrow(Option.try(() => URL(next, "https://country-rank.test")))
  currentParams: {}
  nextParams: {}
  defaultShouldRevalidate: true
}

homeRevalidationSuite = describe("home loader revalidation", () =>
  it("skips additions, edits, and removals of q while preserving repeated parameters", () =>
    expect(shouldRevalidate(revalidationArgs("/?tag=a&tag=b", "/?tag=a&q=japan&tag=b"))).toBe(false)
    expect(shouldRevalidate(revalidationArgs("/?q=japan", "/?q=brazil"))).toBe(false)
    => expect(shouldRevalidate(revalidationArgs("/?q=brazil", "/"))).toBe(false)
  )

  it("uses the router default for other changes and same-URL refreshes", () =>
    expect(shouldRevalidate(revalidationArgs("/?q=japan&tag=a", "/?q=brazil&tag=b"))).toBe(true)
    expect(shouldRevalidate(revalidationArgs("/?q=japan", "/top-liked?q=brazil"))).toBe(true)
    expect(shouldRevalidate(revalidationArgs("/?q=japan", "/?q=brazil#countries"))).toBe(true)
    expect(shouldRevalidate(revalidationArgs("/?q=japan", "/?q=japan"))).toBe(true)
    => expect(shouldRevalidate({
      ...revalidationArgs("/?tag=a", "/?tag=b")
      defaultShouldRevalidate: false
    })).toBe(false)
  )

  => it("uses the router default after a vote or a GET form submission", () =>
    args = revalidationArgs("/?q=japan", "/?q=brazil")
    expect(shouldRevalidate({ ...args, formMethod: "POST" })).toBe(true)
    => expect(shouldRevalidate({ ...args, formMethod: "GET" })).toBe(true)
  )
)

homeRouteHelperFunctionsSuite = describe("home route helper functions", () =>
  it("sortCountriesByDisplayName sorts countries alphabetically by name", () =>
    sorted = sortCountriesByDisplayName(mockCountries)
    => expect(Array.map(sorted, (c) => c.name)).toEqual(["Brazil", "Canada", "Iceland", "Japan"])
  )

  it("sortCountriesByDisplayName breaks name ties by country code", () =>
    ties: Array<Country> = [
      {
        code: "US2"
        name: "Same Name"
        capital: "C1"
        factSnippet: "S1"
        flagImageUrl: "url1"
        likes: 0
        dislikes: 0
      },
      {
        code: "US1"
        name: "Same Name"
        capital: "C2"
        factSnippet: "S2"
        flagImageUrl: "url2"
        likes: 0
        dislikes: 0
      }
    ]
    sorted = sortCountriesByDisplayName(ties)
    => expect(Array.map(sorted, (c) => c.code)).toEqual(["US1", "US2"])
  )

  it("filterCountriesByName returns all countries when search query is empty or whitespace", () =>
    expect(filterCountriesByName(mockCountries, "")).toHaveLength(mockCountries.length)
    => expect(filterCountriesByName(mockCountries, "   ")).toHaveLength(mockCountries.length)
  )

  it("filterCountriesByName filters countries case-insensitively and trims input", () =>
    matches = filterCountriesByName(mockCountries, "  can  ")
    expect(matches).toHaveLength(1)
    => expect(Array.getUnsafe(matches, 0).name).toBe("Canada")
  )

  it("filterCountriesByName returns empty array when no country matches", () =>
    matches = filterCountriesByName(mockCountries, "NonexistentCountry")
    => expect(matches).toEqual([])
  )

  => it("exports SEARCH_DEBOUNCE_MS configured to 200ms", () => expect(SEARCH_DEBOUNCE_MS).toBe(200))
)

homeServerLoaderSuite = describe("home server loader", () =>
  it("loadHomeRouteData returns countries with totals when Redis succeeds", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadHomeRouteData({
      readTotals: () => Effect.succeed(Map([
        [
          "JP",
          {
            countryCode: "JP"
            likes: 999
            dislikes: 11
          }
        ],
        [
          "CA",
          {
            countryCode: "CA"
            likes: 555
            dislikes: 22
          }
        ]
      ]))
      fixtures: mockCountries
    }))
    { countries } = routeData
    _ <- Effect.sync(() => expect(countries).toHaveLength(mockCountries.length))
    jp = Option.getOrThrow(Array.findFirst(countries, (c) => c.code #= "JP"))
    _ <- Effect.sync(() => expect(jp.likes).toBe(999))
    => expect(jp.dislikes).toBe(11)
  }))

  it("loadHomeRouteData executes Effect and wraps result in countries object", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadHomeRouteData({
      fixtures: mockCountries
      readTotals: () => Effect.succeed(Map())
    }))
    _ <- Effect.sync(() => expect(routeData).toHaveProperty("countries"))
    _ <- Effect.sync(() => expect(Array.isArray(routeData.countries)).toBe(true))
    => expect(routeData.countries).toHaveLength(mockCountries.length)
  }))

  it("loadHomeRouteData accepts omitted options and uses the default catalog", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadHomeRouteData())
    _ <- Effect.sync(() => expect(routeData).toHaveProperty("countries"))
    => expect(routeData.countries.length).toBeGreaterThan(0)
  }))

  it("loadHomeRouteData gracefully falls back to zero totals on failure", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loadHomeRouteData({
      fixtures: mockCountries
      readTotals: () => Effect.fail({
        code: "redis_connection_failed"
        message: "Failed"
        cause: Error("Fail")
      })
      logger: { "error": () => Function.constVoid() }
    }))
    _ <- Effect.sync(() => expect(routeData.countries).toHaveLength(mockCountries.length))
    => expect(Array.every(routeData.countries, (c) => c.likes #= 0 and c.dislikes #= 0)).toBe(true)
  }))

  => it("loader executes and returns countries object", () => Effect.runPromise(effect {
    routeData <- Effect.tryPromise(() => loader())
    _ <- Effect.sync(() => expect(routeData).toHaveProperty("countries"))
    => expect(Array.isArray(routeData.countries)).toBe(true)
  }))
)

homeComponentRenderingSuite = describe("Home component rendering", () =>
  it("renders page wrapped in AppShell with header and search input", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(Home, { countries: mockCountries })))
    expect(html).toContain("Country Rank")
    expect(html).toContain("Countries")
    expect(html).toContain("Browse and search country rankings")
    expect(html).toContain("id=\"country-search\"")
    expect(html).toContain("placeholder=\"Search countries...\"")
    => expect(html).toContain("aria-label=\"Search countries\"")
  )

  it("renders countries in display-name order with RankedCountriesList", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(Home, { countries: mockCountries })))
    expect(html).toContain("aria-label=\"Countries\"")
    expect(html).toContain("Brazil")
    expect(html).toContain("Canada")
    expect(html).toContain("Iceland")
    expect(html).toContain("Japan")
    brazilIndex = html.indexOf("Brazil")
    canadaIndex = html.indexOf("Canada")
    icelandIndex = html.indexOf("Iceland")
    japanIndex = html.indexOf("Japan")
    expect(brazilIndex).toBeLessThan(canadaIndex)
    expect(canadaIndex).toBeLessThan(icelandIndex)
    => expect(icelandIndex).toBeLessThan(japanIndex)
  )

  it("filters countries based on initialSearch prop", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(Home, { countries: mockCountries, initialSearch: "Canada" })))
    expect(html).toContain("Canada")
    expect(html).toContain("value=\"Canada\"")
    expect(html).not.toContain("Brazil")
    expect(html).not.toContain("Iceland")
    => expect(html).not.toContain("Japan")
  )

  it("filters countries based on ?q= URL search param", () =>
    html = renderToString(React.createElement(MemoryRouter, { initialEntries: ["/?q=brazil"] }, React.createElement(Home, { countries: mockCountries })))
    expect(html).toContain("Brazil")
    expect(html).toContain("value=\"brazil\"")
    expect(html).not.toContain("Canada")
    expect(html).not.toContain("Iceland")
    => expect(html).not.toContain("Japan")
  )

  it("renders empty state 'No countries matched' when countries array is empty", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(Home, { countries: [] })))
    => expect(html).toContain("No countries matched")
  )

  => it("renders empty state 'No countries matched' when search has no matches", () =>
    html = renderToString(React.createElement(MemoryRouter, {}, React.createElement(Home, { countries: mockCountries, initialSearch: "Atlantis" })))
    expect(html).toContain("No countries matched")
    expect(html).not.toContain("Brazil")
    expect(html).not.toContain("Canada")
    => expect(html).not.toContain("Japan")
  )
)
