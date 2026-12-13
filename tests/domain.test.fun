import { Array, Schema } from "effect"
import { describe, expect, it } from "vitest"
import { Country, Like, Dislike } from "../app/countries/country.fun"
import { countryFixtures } from "../app/countries/fixtures.fun"

domainSchemaAndFixturesSuite = describe("domain schema and fixtures", () =>
  it("exports Country schema and VoteKind", () =>
    expect(Country).toBeDefined()
    expect(Like).toBeDefined()
    => expect(Dislike).toBeDefined()
  )

  it("exports a non-empty fixtures array", () =>
    expect(Array.isArray(countryFixtures)).toBe(true)
    expect(countryFixtures.length).toBeGreaterThan(0)
    => expect(countryFixtures.length).toBe(249)
  )

  it("verifies every country has all required fields with valid types", () => Array.forEach(countryFixtures, (country) =>
    expect(Schema.is(Country)(country)).toBe(true)
    expect(country.code.length).toBe(2)
    expect(country.name.trim().length).toBeGreaterThan(0)
    expect(country.capital.trim().length).toBeGreaterThan(0)
    expect(country.flagImageUrl).toMatch(RegExp("^https:\\/\\/", ""))
    expect(country.factSnippet.trim().length).toBeGreaterThan(0)
    expect(country.likes).toBeGreaterThanOrEqual(0)
    => expect(country.dislikes).toBeGreaterThanOrEqual(0)
  ))

  => it("ensures country codes are unique", () =>
    codes = Array.map(countryFixtures, (c) => c.code)
    uniqueCodes = Set(codes)
    => expect(uniqueCodes.size).toBe(codes.length)
  )
)
