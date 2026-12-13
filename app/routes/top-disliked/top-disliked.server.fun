import { sortCountriesByDislikes } from "../../countries/ranking.fun"
import { createRankingLoader, loadRankedCountries, readRankedCountries, type RankedCountriesOptions } from "../ranked-countries.server.fun"

export readTopDislikedCountries = (options: RankedCountriesOptions) =>
  readRankedCountries(sortCountriesByDislikes, options)

export loadTopDislikedRouteData = (options: RankedCountriesOptions = {}) =>
  loadRankedCountries(sortCountriesByDislikes, options)

export loader = createRankingLoader(sortCountriesByDislikes)
