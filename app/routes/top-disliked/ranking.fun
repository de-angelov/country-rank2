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

byDislikes = Order.mapInput(Order.Number, (c: Country) => c.dislikes)
byName = Order.mapInput(Order.String, (c: Country) => c.name)
dislikesDescending = Order.combine(Order.flip(byDislikes), byName)
dislikesAscending = Order.combine(byDislikes, Order.flip(byName))

export sortCountriesByDislikesDescending = (countries: Array<Country>) =>
  countries |> Array.sortBy(dislikesDescending)

export sortCountriesByDislikesAscending = (countries: Array<Country>) =>
  countries |> Array.sortBy(dislikesAscending)

export sortCountriesByDislikes = (countries: Array<Country>, order: Unknown = "highest-first") =>
  match isLowestFirst(order)
    | true => sortCountriesByDislikesAscending(countries)
    | false => sortCountriesByDislikesDescending(countries)
