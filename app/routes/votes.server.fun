import { Effect, Option, Record, Schema } from "effect"
import { Like, Dislike } from "../countries/country.fun"
import type { VoteChoice } from "../countries/country.fun"
import { countryFixtures } from "../countries/fixtures.fun"
import { VoteTotals, incrementCountryVoteTotal } from "../votes/storage.server.fun"
import type { VoteKind } from "../votes/storage.server.fun"

supportedCountryCodes = countryFixtures |> Array.map((country) => country.code |> toUpperCase)

export schema VotePayload = {
  countryCode: Option<Unknown>
  code: Option<Unknown>
  voteType: Option<Unknown>
  voteKind: Option<Unknown>
  kind: Option<Unknown>
}

export schema NormalizedPayload = {
  countryCode: Option<Unknown>
  voteType: Option<Unknown>
}

emptyPayload: VotePayload = {
  countryCode: Option.none()
  code: Option.none()
  voteType: Option.none()
  voteKind: Option.none()
  kind: Option.none()
}

emptyNormalizedPayload: NormalizedPayload = {
  countryCode: Option.none()
  voteType: Option.none()
}

normalizePayload = (fields: VotePayload): NormalizedPayload => {
  countryCode: fields.countryCode |> orElse(() => fields.code)
  voteType: fields.voteType |> orElse(() => fields.voteKind |> orElse(() => fields.kind))
}

decodeVotePayload = (value: Unknown): NormalizedPayload =>
  value
  |> Schema.decodeUnknownOption(VotePayload)
  |> map(normalizePayload)
  |> getOrElse(() => emptyNormalizedPayload)

export schema NormalizedVote = {
  voteType: VoteKind
  voteKind: VoteChoice
}

likeKind: VoteKind = "like"
dislikeKind: VoteKind = "dislike"

parseVoteText = (text: String): Option<VoteKind> =>
  match text |> trim |> toLowerCase
    | "like" => Option.some(likeKind)
    | "dislike" => Option.some(dislikeKind)
    | _ => Option.none()

parseVoteTag = (tag: String): Option<VoteKind> =>
  match tag
    | "Like" => Option.some(likeKind)
    | "Dislike" => Option.some(dislikeKind)
    | _ => Option.none()

toNormalizedVote = (kind: VoteKind): Option<NormalizedVote> =>
  match kind
    | "like" => Option.some({ voteType: likeKind, voteKind: Like })
    | "dislike" => Option.some({ voteType: dislikeKind, voteKind: Dislike })

normalizeVote = (value: Option<Unknown>): Option<NormalizedVote> =>
  textValue = value
    |> flatMap((raw) => raw
      |> Schema.decodeUnknownOption(Schema.String)
      |> flatMap(parseVoteText))
  tagValue = value
    |> flatMap((raw) => raw
      |> Schema.decodeUnknownOption(Schema.Struct({ _tag: Schema.String }))
      |> flatMap((tagged) => parseVoteTag(tagged._tag)))
  voteType = textValue |> orElse(() => tagValue)
  => voteType |> flatMap(toNormalizedVote)

export schema VoteValidationSuccess = {
  ok: true
  data: {
    countryCode: String
    voteType: VoteKind
    voteKind: VoteChoice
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

validateNormalized = (payload: NormalizedPayload): VoteValidationResult =>
  countryCode = payload.countryCode
    |> flatMap((raw) => raw |> Schema.decodeUnknownOption(Schema.String))
    |> map((value) => value |> trim |> toUpperCase)
    |> getOrElse(() => "")
  validCountry = supportedCountryCodes |> Array.contains(countryCode)
  vote = normalizeVote(payload.voteType)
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

export validateVoteRequest = (payload: Unknown): VoteValidationResult =>
  => validateNormalized(decodeVotePayload(payload))

readFormOption = (form: FormData, key: String): Option<String> =>
  form.get(key)
  |> Option.fromNullishOr
  |> flatMap((value) => value |> Schema.decodeUnknownOption(Schema.String))

readJsonBody = (request: Request): Effect<NormalizedPayload> =>
  Effect.map(Effect.option(Effect.tryPromise(() => request.json())), (body) =>
    match body
      | Some(value) => decodeVotePayload(value)
      | None => emptyNormalizedPayload
  )

readFormBody = (request: Request): Effect<NormalizedPayload> =>
  Effect.map(Effect.option(Effect.tryPromise(() => request.formData())), (body) =>
    match body
      | Some(form) =>
          fields: VotePayload = {
            countryCode: readFormOption(form, "countryCode")
            code: readFormOption(form, "code")
            voteType: readFormOption(form, "voteType")
            voteKind: readFormOption(form, "voteKind")
            kind: readFormOption(form, "kind")
          }
          => normalizePayload(fields)
      | None => emptyNormalizedPayload
  )

export readVoteRequestPayload = (request: Request): Effect<NormalizedPayload> =>
  contentType = request.headers.get("content-type")
    |> Option.fromNullishOr
    |> getOrElse(() => "")
  => match contentType |> includes("application/json")
    | true => readJsonBody(request)
    | false => readFormBody(request)

storageErrorResponse = (failure: Unknown) =>
  record = failure
    |> Schema.decodeUnknownOption(Schema.Record(Schema.String, Schema.Unknown))
    |> getOrElse(() => ({}))
  readText = (key: String): Option<String> =>
    record
    |> Record.get(_, key)
    |> flatMap((value) => value |> Schema.decodeUnknownOption(Schema.String))
  statusCode = readText("code")
  code = statusCode |> getOrElse(() => "redis_command_failed")
  message = readText("message") |> getOrElse(() => "Failed to increment country vote total.")
  status = match (code, statusCode)
    | ("invalid_country_code", _) => 400
    | ("missing_redis_config", Some(_)) => 503
    | ("redis_connection_failed", Some(_)) => 503
    | ("redis_command_failed", Some(_)) => 503
    | _ => 500
  envDetails = match readText("envVar")
    | Some(envVar) => { envVar: envVar }
    | None => {}
  countryDetails = match readText("countryCode")
    | Some(countryCode) => { countryCode: countryCode }
    | None => {}
  errorBody = { code: code, message: message, ...envDetails, ...countryDetails }
  => Response.json({ ok: false, error: errorBody }, { status: status })

export handleVoteRequest = (request: Request, incrementVote: typeof incrementCountryVoteTotal = incrementCountryVoteTotal) =>
  result = effect {
    payload <- readVoteRequestPayload(request)
    validation = validateNormalized(payload)
    response <- match validation
      | { ok: false } => Effect.succeed(Response.json(validation, { status: 400 }))
      | { ok: true, data: valid } =>
          operationEffect = Effect.flatMap(
            Effect.try(() => incrementVote(valid.countryCode, valid.voteType)),
            (operation) => operation
          )
          => operationEffect |> Effect.match({
            onFailure: (failure) => storageErrorResponse(failure),
            onSuccess: (totals) => Response.json({ ok: true, data: { countryCode: totals.countryCode, voteType: valid.voteType, totals: { likes: totals.likes, dislikes: totals.dislikes } } }, { status: 200 })
          })
    => response
  }
  => Effect.runPromise(result)

export action = (args: Unknown) =>
  request = args
    |> Schema.decodeUnknownOption(Schema.instanceOf(Request))
    |> getOrElse(() => Schema.decodeUnknownSync(Schema.Struct({ request: Schema.instanceOf(Request) }))(args).request)
  => handleVoteRequest(request)
