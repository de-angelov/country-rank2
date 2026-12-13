import { Array, Effect, Option, Predicate, Ref, Schema } from "effect"
import { describe, expect, it } from "vitest"
import { defaultLogLevel, redactedLogValue, supportedLogLevels, sensitiveLogRedactionPaths, getLogLevel, createApplicationLogger, getDefaultApplicationLogger, logger, getLogger, logInfo, logWarn, logError } from "../app/lib/logger.server.fun"

loggerServerSuite = describe("logger.server", () =>
  describe("getLogLevel", () =>
    it("returns default log level when no environment is provided", () =>
      expect(getLogLevel()).toBe(defaultLogLevel)
      expect(getLogLevel(Option.getOrUndefined(Option.none()))).toBe(defaultLogLevel)
      => expect(getLogLevel({})).toBe(defaultLogLevel)
    )

    it("parses and normalizes configured log levels case-insensitively with trimming", () =>
      expect(getLogLevel({ LOG_LEVEL: "debug" })).toBe("debug")
      expect(getLogLevel({ LOG_LEVEL: "  WARN  " })).toBe("warn")
      expect(getLogLevel({ LOG_LEVEL: "ERROR" })).toBe("error")
      => expect(getLogLevel({ LOG_LEVEL: "Trace" })).toBe("trace")
    )

    it("falls back to default log level for unsupported values", () =>
      expect(getLogLevel({ LOG_LEVEL: "verbose" })).toBe(defaultLogLevel)
      => expect(getLogLevel({ LOG_LEVEL: "" })).toBe(defaultLogLevel)
    )

    => it("supports all declared supportedLogLevels", () => Array.forEach(supportedLogLevels, (level) => expect(getLogLevel({ LOG_LEVEL: level })).toBe(level)))
  )

  describe("createApplicationLogger", () =>
    it("creates a logger instance without options", () =>
      appLogger = createApplicationLogger()
      expect(appLogger).toBeDefined()
      expect(Predicate.isFunction(appLogger.info)).toBe(true)
      => expect(Predicate.isFunction(appLogger.error)).toBe(true)
    )

    it("creates a logger configured with custom environment", () =>
      appLogger = createApplicationLogger({ env: { LOG_LEVEL: "error" } })
      => expect(appLogger.level).toBe("error")
    )

    => it("redacts sensitive fields in logged payloads", () =>
      expect(sensitiveLogRedactionPaths).toContain("authorization")
      expect(sensitiveLogRedactionPaths).toContain("cookie")
      expect(sensitiveLogRedactionPaths).toContain("STRIPE_SECRET_KEY")
      chunks: Ref.Ref<Array<String>> = Ref.makeUnsafe([])
      stream = {
        write: (chunk: String) =>
          Effect.runSync(Ref.update(chunks, Array.append(chunk)))
          => true
      }
      customLogger = createApplicationLogger({
        env: { LOG_LEVEL: "debug" }
        stream: stream
      })
      customLogger.info({
        authorization: "Bearer secret-token"
        message: "sensitive op"
      })
      written = Ref.getUnsafe(chunks)
      expect(written.length).toBeGreaterThan(0)
      parsed = Schema.decodeUnknownSync(Schema.fromJsonString(Schema.Struct({
        authorization: Schema.String
        message: Schema.String
      })))(Array.getUnsafe(written, 0))
      expect(parsed.authorization).toBe(redactedLogValue)
      => expect(parsed.message).toBe("sensitive op")
    )
  )

  describe("getDefaultApplicationLogger and lazy logger export", () =>
    it("returns a singleton logger instance", () =>
      instance1 = getDefaultApplicationLogger()
      instance2 = getDefaultApplicationLogger()
      => expect(instance1).toBe(instance2)
    )

    => it("delegates logger methods lazily to default instance", () =>
      expect(Predicate.isFunction(logger.debug)).toBe(true)
      expect(Predicate.isFunction(logger.info)).toBe(true)
      expect(Predicate.isFunction(logger.warn)).toBe(true)
      expect(Predicate.isFunction(logger.error)).toBe(true)
      expect(() => logger.info("test info message")).not.toThrow()
      => expect(() => logger.error({ err: Error("test") }, "test error message")).not.toThrow()
    )
  )

  => describe("Effect logging helpers", () =>
    it("getLogger returns Effect that succeeds with the application logger", () => Effect.runPromise(effect {
      activeLogger <- getLogger()
      => expect(activeLogger).toBe(logger)
    }))

    => it("logInfo, logWarn, and logError return Effects that succeed with message", () => Effect.runPromise(effect {
      infoMsg <- logInfo("info test")
      _ <- Effect.sync(() => expect(infoMsg).toBe("info test"))
      warnMsg <- logWarn("warn test")
      _ <- Effect.sync(() => expect(warnMsg).toBe("warn test"))
      errorMsg <- logError("error test")
      => expect(errorMsg).toBe("error test")
    }))
  )
)
