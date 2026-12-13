import { Effect, Option, Schema } from "effect"
import { Like, Dislike } from "../countries/country.fun"
import { countryFixtures } from "../countries/fixtures.fun"
import { VoteTotals, incrementCountryVoteTotal } from "../votes/storage.server.fun"
import type { VoteKind } from "../votes/storage.server.fun"

supportedCountryCodes = countryFixtures |> Array.map((country) => country.code |> String.toUpperCase)

readField = (payload: Object, primary: String, fallback: String): Unknown =>
  primaryVal: Unknown = Reflect.get(payload, primary)
  fallbackVal: Unknown = Reflect.get(payload, fallback)
  => Option.getOrElse(Option.fromNullishOr(primaryVal), () => fallbackVal)

normalizePayload = (payload: Object) =>
  rawVote: Unknown = readField(payload, "voteType", "voteKind")
  kindVal: Unknown = Reflect.get(payload, "kind")
  voteType: Unknown = Option.getOrElse(Option.fromNullishOr(rawVote), () => kindVal)
  countryCode: Unknown = readField(payload, "countryCode", "code")
  codeVal: Unknown = Reflect.get(payload, "code")
  voteKindVal: Unknown = Reflect.get(payload, "voteKind")
  => { countryCode: countryCode, code: codeVal, voteType: voteType, voteKind: voteKindVal, kind: kindVal }

export schema NormalizedVote = {
  voteType: VoteKind
  voteKind: Unknown
}

tagToVote = (tag: String) =>
  match tag
    | "Like" => "like"
    | "Dislike" => "dislike"
    | _ => ""

normalizeVote = (value: Unknown): Option<NormalizedVote> =>
  textValue = Option.map(Schema.decodeUnknownOption(Schema.String)(value), (text) => text |> String.trim |> String.toLowerCase)
  tagValue = Option.map(Schema.decodeUnknownOption(Schema.Struct({ _tag: Schema.String }))(value), (tagged) => tagged._tag |> tagToVote)
  normalized = Option.getOrElse(textValue, () => Option.getOrElse(tagValue, () => ""))
  likeVote: NormalizedVote = { voteType: "like", voteKind: Like }
  dislikeVote: NormalizedVote = { voteType: "dislike", voteKind: Dislike }
  => match normalized
    | "like" => Option.some(likeVote)
    | "dislike" => Option.some(dislikeVote)
    | _ => Option.none()

export schema VoteValidationSuccess = {
  ok: true
  data: {
    countryCode: String
    voteType: "like" | "dislike"
    voteKind: Unknown
  }
}

export schema VoteValidationFailure = {
  ok: false
  error: {
    code: String
    message: String
    fieldErrors: Object
  }
}

export schema VoteValidationResult = VoteValidationSuccess | VoteValidationFailure

export validateVoteRequest = (payload: Object): VoteValidationResult =>
  rawCountryCode: Unknown = readField(payload, "countryCode", "code")
  rawPrimaryVote: Unknown = readField(payload, "voteType", "voteKind")
  kindVal: Unknown = Reflect.get(payload, "kind")
  rawVoteType: Unknown = Option.getOrElse(Option.fromNullishOr(rawPrimaryVote), () => kindVal)
  countryCode = Option.getOrElse(Option.map(Schema.decodeUnknownOption(Schema.String)(rawCountryCode), (value) => value |> String.trim |> String.toUpperCase), () => "")
  validCountry = supportedCountryCodes |> Array.contains(countryCode)
  vote = normalizeVote(rawVoteType)
  fieldErrors = match (validCountry, vote)
    | (false, None) => { countryCode: "Country code must match a supported country.", voteType: "Vote type must be like or dislike." }
    | (false, _) => { countryCode: "Country code must match a supported country." }
    | (true, None) => { voteType: "Vote type must be like or dislike." }
    | _ => {}
  createSuccess = (valid: NormalizedVote): VoteValidationSuccess =>
    ({ ok: true, data: { countryCode: countryCode, voteType: valid.voteType, voteKind: valid.voteKind } })
  createFailure: () => VoteValidationFailure = () =>
    ({ ok: false, error: { code: "invalid_vote_request", message: "Vote request payload is invalid.", fieldErrors: fieldErrors } })
  => match (validCountry, vote)
    | (true, Some(valid)) => createSuccess(valid)
    | _ => createFailure()

readFormValue = (form: FormData, key: String): String =>
  Option.getOrElse(Schema.decodeUnknownOption(Schema.String)(form.get(key)), () => "")

normalizeRecord = (value: Unknown) =>
  match Schema.decodeUnknownOption(Schema.Record(Schema.String, Schema.Unknown))(value)
    | Some(record) => normalizePayload(record)
    | None => {}

normalizeForm = (form: FormData) =>
  normalizePayload({
    countryCode: readFormValue(form, "countryCode"),
    code: readFormValue(form, "code"),
    voteType: readFormValue(form, "voteType"),
    voteKind: readFormValue(form, "voteKind"),
    kind: readFormValue(form, "kind")
  })

normalizeBody = (body: Option<Unknown>) =>
  match body
    | Some(value) => normalizeRecord(value)
    | None => {}

normalizeFormBody = (body: Option<FormData>) =>
  match body
    | Some(form) => normalizeForm(form)
    | None => {}

readJsonBody = (request: Request) =>
  Effect.map(Effect.option(Effect.tryPromise(() => request.json())), normalizeBody)

readFormBody = (request: Request) =>
  Effect.map(Effect.option(Effect.tryPromise(() => request.formData())), normalizeFormBody)

export readVoteRequestPayload = (request: Request) =>
  contentType = Option.getOrElse(Option.fromNullishOr(request.headers.get("content-type")), () => "")
  reading = match contentType |> String.includes("application/json")
    | true => readJsonBody(request)
    | false => readFormBody(request)
  => Effect.runPromise(reading)

storageErrorResponse = (failure: Unknown) =>
  detailSchema = Schema.Struct({ code: Schema.optional(Schema.String), message: Schema.optional(Schema.String), envVar: Schema.optional(Schema.String), countryCode: Schema.optional(Schema.String) })
  details = Option.getOrElse(Schema.decodeUnknownOption(detailSchema)(failure), () => Schema.decodeUnknownSync(detailSchema)({}))
  code = match Option.fromNullishOr(details.code)
    | Some(c) => c
    | None => "redis_command_failed"
  message = match Option.fromNullishOr(details.message)
    | Some(m) => m
    | None => "Failed to increment country vote total."
  statusCode = match Option.fromNullishOr(details.code)
    | Some(c) => c
    | None => ""
  status = match statusCode
    | "invalid_country_code" => 400
    | "missing_redis_config" => 503
    | "redis_connection_failed" => 503
    | "redis_command_failed" => 503
    | _ => 500
  envDetails = match Option.fromNullishOr(details.envVar)
    | Some(envVar) => { envVar: envVar }
    | None => {}
  countryDetails = match Option.fromNullishOr(details.countryCode)
    | Some(countryCode) => { countryCode: countryCode }
    | None => {}
  errorBody = { code: code, message: message, ...envDetails, ...countryDetails }
  => Response.json({ ok: false, error: errorBody }, { status: status })

toStorageEffect = (operation: Effect<VoteTotals, Unknown>): Effect<VoteTotals, Unknown> =>
  promiseValue = Schema.decodeUnknownOption(Schema.instanceOf(Promise))(operation)
  => match promiseValue
    | Some(promise) => Effect.tryPromise(() => promise) |> Effect.map((value) => Schema.decodeUnknownSync(VoteTotals)(value))
    | None => operation

export handleVoteRequest = (request: Request, incrementVote: typeof incrementCountryVoteTotal = incrementCountryVoteTotal) =>
  result = effect {
    payload <- js readVoteRequestPayload(request)
    validation = validateVoteRequest(payload)
    response <- match validation
      | { ok: false } => Effect.succeed(Response.json(validation, { status: 400 }))
      | { ok: true, data: valid } =>
          operationEffect = Effect.flatMap(
            Effect.try(() => incrementVote(valid.countryCode, valid.voteType)),
            toStorageEffect
          )
          => operationEffect |> Effect.match({
            onFailure: (failure) => storageErrorResponse(failure),
            onSuccess: (totals) => Response.json({ ok: true, data: { countryCode: totals.countryCode, voteType: valid.voteType, totals: { likes: totals.likes, dislikes: totals.dislikes } } }, { status: 200 })
          })
    => response
  }
  => Effect.runPromise(result)

export action = (args: Unknown) =>
  request = Option.getOrElse(Schema.decodeUnknownOption(Schema.instanceOf(Request))(args), () => Schema.decodeUnknownSync(Schema.Struct({ request: Schema.instanceOf(Request) }))(args).request)
  => handleVoteRequest(request)
