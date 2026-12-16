import { createSearchParams } from "react-router"
import { Option } from "effect"

export updateSearchParam = (previous: URLSearchParams, key: String, value: String): URLSearchParams =>
  next = createSearchParams(previous)
  match value
    | "" => next.delete(key)
    | _ => next.set(key, value)
  => next

export readSearchParam = (params: URLSearchParams, key: String): String =>
  params.get(key)
  |> Option.fromNullishOr
  |> getOrElse(() => "")
