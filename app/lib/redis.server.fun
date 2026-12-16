import { Effect, Option, Ref, Schema } from "effect"
import { env as processEnvironment } from "node:process"
import { createClient } from "redis"

export redisUrlEnvVar = "REDIS_URL"

export schema RedisConfig = {
  url: String
}

export schema RedisConfigurationError = {
  code: "missing_redis_config"
  message: String
  envVar: typeof redisUrlEnvVar
}
export schema RedisConnectionFailure = {
  code: "redis_connection_failed"
  message: String
  cause: Unknown
}
export schema RedisConnectionError = RedisConfigurationError | RedisConnectionFailure

export getErrorCause = (err: Unknown): Unknown =>
  causeRecord = Schema.decodeUnknownOption(Schema.Struct({ cause: Schema.Unknown }))(err)
  => match causeRecord
    | Some(rec) => rec.cause
    | None => err

export schema RedisConnectableClient = {
  connect: () => Promise<Unknown>
}

export schema RedisClientFactory<Client> = (config: RedisConfig) => Client

export schema RedisClientProviderOptions<Client> = {
  env: NodeJS.ProcessEnv
  clientFactory: (config: RedisConfig) => Client
  missingConfigMessage: String
  connectionFailureMessage: String
}

export resolveRedisUrl = (env: NodeJS.ProcessEnv = processEnvironment) =>
  variables = env
    |> Option.fromNullishOr
    |> getOrElse(() => processEnvironment)
  url = variables[redisUrlEnvVar]
    |> Option.map((value) => value |> trim)
  nonEmpty = url |> filter((value) => value.length #! 0)
  => nonEmpty

export getRedisConfig = (env: NodeJS.ProcessEnv = processEnvironment, message: String = "REDIS_URL must be set to connect to Redis.") =>
  url = resolveRedisUrl(env)
  failureMessage = message
  => match url
    | Some(value) => Effect.succeed({ url: value })
    | None => Effect.fail({ code: "missing_redis_config", message: failureMessage, envVar: redisUrlEnvVar })

export createDefaultRedisClient = (config: RedisConfig) =>
  createClient({ url: config.url })

export createRedisClientProvider = <Client extends RedisConnectableClient>(options: RedisClientProviderOptions<Client>) =>
  cachedClient: Ref<Option<Client>> = Ref.makeUnsafe(Option.none())
  toConnectionError = (err: Unknown) => ({
    code: "redis_connection_failed",
    message: options.connectionFailureMessage,
    cause: getErrorCause(err)
  })

  connectClient = (config: RedisConfig) =>
    effect {
      client <- Effect.try(() => options.clientFactory(config))
      _ <- Effect.tryPromise(() => client.connect())
      _ <- Ref.set(cachedClient, Option.some(client))
      => client
    }
    |> Effect.mapError(toConnectionError)

  getClient = (config: RedisConfig) =>
    effect {
      cached <- Ref.get(cachedClient)
      client <- match cached
        | Some(value) => Effect.succeed(value)
        | None => connectClient(config)
      => client
    }

  => () => effect {
    config <- getRedisConfig(options.env, options.missingConfigMessage)
    client <- getClient(config)
    => client
  }
