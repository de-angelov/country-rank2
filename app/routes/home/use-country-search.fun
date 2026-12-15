import { Effect, Function, Option } from "effect"
import { useEffect, useEffectEvent, useState } from "react"
import { useLocation, useNavigationType, useSearchParams } from "react-router"
import { readSearchParam, updateSearchParam } from "../../lib/search-params.fun"

export SEARCH_DEBOUNCE_MS = 200

export schema SearchQuerySource =
  | InitialQuery
  | UrlQuery

export schema SearchState =
  | Initial
  | Url
  | Editing(query: SearchQuerySource, input: String)
  | Synced(input: String, fromLocationKey: String)

export schema SearchSnapshot = {
  locationKey: String
  initialSearch: Option<String>
  state: SearchState
}

// Pure reconciliation keeps URL/prop changes out of render-time state writes.
export reconcileSearchState = (snapshot: SearchSnapshot, initialSearch: Option<String>, locationKey: String, urlQuery: String, navigationType: String): SearchSnapshot =>
  initialChanged = snapshot.initialSearch #! initialSearch
  localNavigation = match snapshot.state
    | Synced(input, fromLocationKey) =>
        fromLocationKey #! locationKey and navigationType #= "REPLACE" and trim(input) #= urlQuery
    | _ => false
  locationChanged = snapshot.locationKey #! locationKey
  syncedInput = match snapshot.state
    | Synced(input, _) => input
    | _ => ""
  nextState = match (initialChanged, localNavigation, locationChanged)
    | (true, _, _) => Initial
    | (false, true, _) => Synced(syncedInput, locationKey)
    | (false, false, true) => Url
    | _ => snapshot.state
  => { locationKey: locationKey, initialSearch: initialSearch, state: nextState }

export searchInputFor = (state: SearchState, initialQuery: String, urlQuery: String): String =>
  match state
    | Initial => initialQuery
    | Url => urlQuery
    | Editing(_, input) => input
    | Synced(input, _) => input

export searchQueryFor = (state: SearchState, initialQuery: String, urlQuery: String): String =>
  match state
    | Initial => initialQuery
    | Editing(InitialQuery, _) => initialQuery
    | Editing(UrlQuery, _) => urlQuery
    | Url => urlQuery
    | Synced(_, _) => urlQuery

startSearchEditing = (state: SearchState, input: String): SearchState =>
  querySource = match state
    | Initial => InitialQuery
    | Editing(query, _) => query
    | Url => UrlQuery
    | Synced(_, _) => UrlQuery
  => Editing(querySource, input)

export useCountrySearch = (initialSearch: Option<String>) =>
  [params, setSearchParams] = useSearchParams()
  location = useLocation()
  navigationType = useNavigationType()
  urlQuery = readSearchParam(params, "q")
  initialQuery = Option.getOrElse(initialSearch, () => urlQuery)
  initialSnapshot: SearchSnapshot = {
    locationKey: location.key
    initialSearch: initialSearch
    state: Initial
  }
  [snapshot, setSnapshot] = useState(initialSnapshot)
  reconciled = reconcileSearchState(snapshot, initialSearch, location.key, urlQuery, navigationType)
  stale =
    reconciled.locationKey #! snapshot.locationKey or
    reconciled.initialSearch #! snapshot.initialSearch or
    reconciled.state #! snapshot.state
  syncSnapshot = () =>
    match stale
      | true => setSnapshot(reconciled)
      | false => Function.constVoid()
  useEffect(syncSnapshot, [stale])

  state = reconciled.state
  input = searchInputFor(state, initialQuery, urlQuery)
  query = searchQueryFor(state, initialQuery, urlQuery)
  editing = match state
    | Editing(_, _) => true
    | _ => false
  setSearchInput = (value: String) =>
    setSnapshot({ ...reconciled, state: startSearchEditing(state, value) })
  commitSearch = useEffectEvent((value: String) =>
    trimmed = value |> trim
    match trimmed #= urlQuery
      | true => Function.constVoid()
      | false => setSearchParams((previous: URLSearchParams) => updateSearchParam(previous, "q", trimmed), { replace: true })
    => setSnapshot({ ...reconciled, state: Synced(value, reconciled.locationKey) })
  )
  scheduleSearch = () =>
    match editing
      | false => Function.constVoid()
      | true =>
          commitSearch(input) |>> sync
          |> delay(SEARCH_DEBOUNCE_MS)
          |> runCallback
  useEffect(scheduleSearch, [editing, input, reconciled.locationKey])
  => {
    query: query
    searchInput: input
    setSearchInput: setSearchInput
  }
