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
  countryCode: Option.orElse(fields.countryCode, () => fields.code)
  voteType: Option.orElse(fields.voteType, () => Option.orElse(fields.voteKind, () => fields.kind))
}

decodeVotePayload = (value: Unknown): NormalizedPayload =>
  Option.getOrElse(
    Option.map(Schema.decodeUnknownOption(VotePayload)(value), normalizePayload),
    () => emptyNormalizedPayload
  )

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
  textValue = Option.flatMap(value, (raw) =>
    Option.flatMap(Schema.decodeUnknownOption(Schema.String)(raw), (text) =>
      parseVoteText(text)
    )
  )
  tagValue = Option.flatMap(value, (raw) =>
    Option.flatMap(Schema.decodeUnknownOption(Schema.Struct({ _tag: Schema.String }))(raw), (tagged) =>
      parseVoteTag(tagged._tag)
    )
  )
  voteType = Option.orElse(textValue, () => tagValue)
  => Option.flatMap(voteType, toNormalizedVote)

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
  countryCode = Option.getOrElse(
    Option.map(
      Option.flatMap(payload.countryCode, (raw) => Schema.decodeUnknownOption(Schema.String)(raw)),
      (value) => value |> trim |> toUpperCase
    ),
    () => ""
  )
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
  Option.flatMap(Option.fromNullishOr(form.get(key)), (value) =>
    Schema.decodeUnknownOption(Schema.String)(value)
  )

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
  contentType = Option.getOrElse(Option.fromNullishOr(request.headers.get("content-type")), () => "")
  => match contentType |> includes("application/json")
    | true => readJsonBody(request)
    | false => readFormBody(request)

storageErrorResponse = (failure: Unknown) =>
  record = Option.getOrElse(Schema.decodeUnknownOption(Schema.Record(Schema.String, Schema.Unknown))(failure), () => ({}))
  readText = (key: String): Option<String> =>
    Option.flatMap(Record.get(record, key), (value) => Schema.decodeUnknownOption(Schema.String)(value))
  statusCode = readText("code")
  code = Option.getOrElse(statusCode, () => "redis_command_failed")
  message = Option.getOrElse(readText("message"), () => "Failed to increment country vote total.")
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
  request = Option.getOrElse(Schema.decodeUnknownOption(Schema.instanceOf(Request))(args), () => Schema.decodeUnknownSync(Schema.Struct({ request: Schema.instanceOf(Request) }))(args).request)
  => handleVoteRequest(request)
