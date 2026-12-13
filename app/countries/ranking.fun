import { Array, Order } from "effect"
import type { Country } from "./country.fun"

export schema RankingOrder =
  | HighestFirst
  | LowestFirst

export schema CountrySorter = (countries: Array<Country>, order: Unknown) => Array<Country>

export isLowestFirst = (order: Unknown = ""): Boolean =>
  match order
    | "lowest-first" => true
    | LowestFirst => true
    | _ => false

byName = Order.mapInput(Order.String, (country: Country) => country.name)
byLikes = Order.mapInput(Order.Number, (country: Country) => country.likes)
byDislikes = Order.mapInput(Order.Number, (country: Country) => country.dislikes)

sortCountries = (countries: Array<Country>, byVotes: Order.Order<Country>, order: Unknown) =>
  descending = Order.combine(Order.flip(byVotes), byName)
  => match isLowestFirst(order)
    | true => countries |> sortBy(Order.flip(descending))
    | false => countries |> sortBy(descending)

export sortCountriesByLikes = (countries: Array<Country>, order: Unknown = "highest-first") =>
  sortCountries(countries, byLikes, order)

export sortCountriesByDislikes = (countries: Array<Country>, order: Unknown = "highest-first") =>
  sortCountries(countries, byDislikes, order)
