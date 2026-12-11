import { Array, Option, Order } from "effect"
import { Country } from "../../countries/country.fun"
import { LowestFirst } from "../../components/ranking-order-controls/ranking-order-controls.funx"

isLowestValue = (value: Unknown): Boolean =>
  match value
    | "lowest-first" => true
    | LowestFirst => true
    | _ => false

export isLowestFirst = (order: Unknown = ""): Boolean =>
  Option.exists(Option.fromUndefinedOr(order), isLowestValue)

byLikes = Order.mapInput(Order.Number, (c: Country) => c.likes)
byName = Order.mapInput(Order.String, (c: Country) => c.name)
likesDescending = Order.combine(Order.flip(byLikes), byName)
likesAscending = Order.combine(byLikes, Order.flip(byName))

export sortCountriesByLikesDescending = (countries: Array<Country>) =>
  countries |> Array.sortBy(likesDescending)

export sortCountriesByLikesAscending = (countries: Array<Country>) =>
  countries |> Array.sortBy(likesAscending)

export sortCountriesByLikes = (countries: Array<Country>, order: Unknown = "highest-first") =>
  match isLowestFirst(order)
    | true => sortCountriesByLikesAscending(countries)
    | false => sortCountriesByLikesDescending(countries)
