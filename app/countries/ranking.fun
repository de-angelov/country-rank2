import { Array, Order } from "effect"
import type { Country } from "./country.fun"

export schema RankingOrder =
  | HighestFirst
  | LowestFirst

export schema CountrySorter = (countries: Array<Country>, order: RankingOrder) => Array<Country>

// Parse an untrusted search param or prop into the ranking-order state once.
export parseRankingOrder = (order: Unknown = ""): RankingOrder =>
  match order
    | "lowest-first" => LowestFirst
    | LowestFirst => LowestFirst
    | _ => HighestFirst

byName = Order.mapInput(Order.String, (country: Country) => country.name)
byLikes = Order.mapInput(Order.Number, (country: Country) => country.likes)
byDislikes = Order.mapInput(Order.Number, (country: Country) => country.dislikes)

sortCountries = (countries: Array<Country>, byVotes: Order.Order<Country>, order: RankingOrder) =>
  descending = Order.combine(Order.flip(byVotes), byName)
  => match order
    | LowestFirst => countries |> sortBy(Order.flip(descending))
    | HighestFirst => countries |> sortBy(descending)

export sortCountriesByLikes = (countries: Array<Country>, order: RankingOrder = HighestFirst) =>
  sortCountries(countries, byLikes, order)

export sortCountriesByDislikes = (countries: Array<Country>, order: RankingOrder = HighestFirst) =>
  sortCountries(countries, byDislikes, order)
