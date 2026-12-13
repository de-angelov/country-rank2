import { sortCountriesByLikes } from "../../countries/ranking.fun"
import { createRankingLoader, loadRankedCountries, readRankedCountries, type RankedCountriesOptions } from "../ranked-countries.server.fun"

export readTopLikedCountries = (options: RankedCountriesOptions) =>
  readRankedCountries(sortCountriesByLikes, options)

export loadTopLikedRouteData = (options: RankedCountriesOptions = {}) =>
  loadRankedCountries(sortCountriesByLikes, options)

export loader = createRankingLoader(sortCountriesByLikes)
