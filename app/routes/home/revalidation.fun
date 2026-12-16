import { Array, Option } from "effect"
import type { ShouldRevalidateFunctionArgs } from "react-router"
import { updateSearchParam } from "../../lib/search-params.fun"

otherParams = (params: URLSearchParams) =>
  JSON.stringify(Array.fromIterable(updateSearchParam(params, "q", "")))

export shouldRevalidate = (args: ShouldRevalidateFunctionArgs): Boolean =>
  { currentUrl, nextUrl } = args
  submission = args.formMethod
    |> Option.fromNullishOr
    |> Option.isSome
  samePage = currentUrl.origin #= nextUrl.origin and currentUrl.pathname #= nextUrl.pathname and currentUrl.hash #= nextUrl.hash
  queryChanged = JSON.stringify(currentUrl.searchParams.getAll("q")) #! JSON.stringify(nextUrl.searchParams.getAll("q"))
  onlySearchChanged = not submission and samePage and queryChanged and otherParams(currentUrl.searchParams) #= otherParams(nextUrl.searchParams)
  => match onlySearchChanged
    | true => false
    | false => args.defaultShouldRevalidate
