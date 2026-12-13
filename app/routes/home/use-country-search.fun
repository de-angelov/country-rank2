import { Effect, Fiber, Function, Option } from "effect"
import { useEffect, useEffectEvent, useState } from "react"
import { useLocation, useNavigationType, useSearchParams } from "react-router"
import { readSearchParam, updateSearchParam } from "../../lib/search-params.fun"

export SEARCH_DEBOUNCE_MS = 200

schema SearchDraft = {
  locationKey: String
  initialSearch: Option<String>
  input: String
  editing: Boolean
  useInitialSearch: Boolean
}

export useCountrySearch = (initialSearch: Option<String>) =>
  [params, setSearchParams] = useSearchParams()
  location = useLocation()
  navigationType = useNavigationType()
  urlQuery = readSearchParam(params, "q")
  initialQuery = Option.getOrElse(initialSearch, () => urlQuery)
  initialDraft: SearchDraft = {
    locationKey: location.key
    initialSearch: initialSearch
    input: initialQuery
    editing: false
    useInitialSearch: true
  }
  [draft, setDraft] = useState(initialDraft)

  initialChanged = draft.initialSearch #! initialSearch

  // Keep spaces and the cursor position when this input commits its own URL.
  keepInput = navigationType #= "REPLACE" and draft.editing and String.trim(draft.input) #= urlQuery
  nextInput =
    match [initialChanged, keepInput]
      | [true, _] => initialQuery
      | [false, true] => draft.input
      | _ => urlQuery
  current =
    match draft.locationKey #= location.key and not initialChanged
      | true => draft
      | false =>
          next: SearchDraft = {
            ...initialDraft
            input: nextInput
            useInitialSearch: initialChanged
          }
          setDraft(next)
          => next
  setSearchInput = (input: String) => setDraft({
    ...current
    input: input
    editing: true
  })
  commitSearch = useEffectEvent((locationKey: String, input: String) =>
    trimmed = String.trim(input)
    stillEditing = current.editing and current.locationKey #= locationKey and current.input #= input
    => match [stillEditing, trimmed #= urlQuery]
      | [false, _] => Function.constVoid()
      | [true, true] => setDraft({
        ...current
        editing: false
        useInitialSearch: false
      })
      | [true, false] => setSearchParams((previous: URLSearchParams) => updateSearchParam(previous, "q", trimmed), { replace: true })
  )
  scheduleSearch = () =>
    match current.editing
      | false => Function.constVoid()
      | true =>
          debounce =
            Effect.sleep(SEARCH_DEBOUNCE_MS)
            |> andThen(Effect.sync(() => commitSearch(current.locationKey, current.input)))
          fiber = Effect.runFork(debounce)
          => () => Effect.runSync(Fiber.interrupt(fiber))
  useEffect(scheduleSearch, [current.editing, current.locationKey, current.input])

  query =
    match current.useInitialSearch
      | true => initialQuery
      | false => urlQuery
  => {
    query
    searchInput: current.input
    setSearchInput
  }
