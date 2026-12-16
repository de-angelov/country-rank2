# AGENTS.md — Development Guidelines for country-rank2

Guidelines for any AI assistant or agent working in this repository.

## 1. Core Rule: Write Idiomatic FunScript (No Evasion / Cheating)

This repository is written in **FunScript** (`.fun` and `.funx` files), compiling to TypeScript and targeting Effect v4.

- **NEVER wrap application logic, components, functions, or schemas in `ts { ... }` blocks.**
- The `ts { ... }` block is restricted **strictly** to unavoidable ambient declarations (e.g. ambient JSX namespace stubs).
- Do **NOT** create companion `.d.ts` files (e.g. `app-shell.d.ts` alongside `app-shell.funx`). The compiler checks the entire project tree cleanly using `npx funscript check app/`.
- Do **NOT** put `export default` on shared UI components. Use native named exports: `export AppShell = (props: Props) => ...`.

---

## 2. FunScript Syntax Cheatsheet

### Bindings (No `const`, `let`, or `var`)
```fun
// Bindings are immutable by default:
name = "World"

// Exported bindings:
export apiKey = "sk_live_123"
```

### Functions & Arrows (`=>`)
```fun
// Functions are declared with arrow syntax:
export add = (a: Number, b: Number): Number => a + b

// Multiline function:
export greet = (name: String) =>
  message = "Hello, " + name
  message
```

### Domain Schemas (Replaces TypeScript `type` / `interface`)
```fun
export schema Country = {
  code: String,
  name: String,
  likes: Number,
  dislikes: Number
}

// Discriminated union:
export schema VoteKind = Like | Dislike

// External TypeScript types (via ts schema):
export ts schema StripeEvent = from "stripe" type "Stripe.Event"
```

### Async Operations & Effects (Replaces `async/await` and `neverthrow`)
```fun
import { Effect } from "effect"

export loadCountryTotals = (code: String) =>
  effect {
    client <- getRedisClient
    raw <- client.hgetall("country:" + code)
    => raw
  }
```

### Exhaustive Pattern Matching (Replaces `switch` / `if-else`)
```fun
title = match voteKind
  | Like => "Thumbs Up"
  | Dislike => "Thumbs Down"
```

### JSX Components (`.funx` files)
```funx
export CountryCard = (props: CountryCardProps) =>
  <div className="rounded border p-4 shadow">
    <h3 className="font-bold">{props.country.name}</h3>
    <p>Likes: {props.country.likes}</p>
  </div>
```

---

## 3. Pipeline-First Style ("think in pipes")

Design functions as data flow: start from the input shape, list the transformations, then encode them as pipeline stages. Keep stages small and pure, and lift into `Effect` only where effects are real.

### When to pipe

- Use `|>` for a linear flow of values. Read the stages in execution order.
- Use `|>>` when the next stage takes a thunk (for example `commit() |>> sync`).
- Use an `effect { ... }` block only when later steps need several earlier bindings, or when sequencing resources/errors is genuinely clearer. Do not wrap a single expression in an effect block.
- Avoid ceremonial pipes: a one-stage `x |> f` should be `f(x)` unless the stage needs a placeholder (`x |> add(1, _)`).

### Bare vs qualified stages

- Bare stages when the receiver type proves the companion: `name |> trim |> toLowerCase`, `countries |> map(render)`, `value |> filter(predicate)`.
- Qualify when the receiver is `Unknown`/a union or the compiler reports ambiguity: `Array.map`, `Effect.map`, `Option.map`, `Order.mapInput`, `Schema.decodeUnknownOption`.
- Let `npx funscript check app/` decide: a `map is ambiguous` diagnostic means qualify or narrow the receiver; do not add `as` casts.

### Options and nested calls

When a value is transformed through several `Option` operations, write the flow as a pipeline instead of nesting calls. The pipeline preference is about how calls are composed; keep the API operation whose semantics fit the value and callback return type (`flatMap` for an `Option`-returning callback, `map` for a plain value).

```fun
// Avoid: nesting hides the order of the transformations.
resolved = Option.getOrElse(Option.fromNullishOr(input), () => fallback)

// Prefer: nullable input -> Option -> fallback value.
resolved = input
  |> Option.fromNullishOr
  |> getOrElse(() => fallback)

// Avoid: nesting an Option-producing lookup inside another Option call.
country = Option.flatMap(findCountry(code), (country) => Option.fromNullishOr(country.flag))

// Prefer: each Option transformation is visible in execution order.
country = code
  |> findCountry
  |> flatMap((country) => Option.fromNullishOr(country.flag))
```

The same rule applies when an Option operation is buried inside a larger expression: pull out a named binding and pipe its transformations. Keep a call nested when it is simply an argument or callback required by an API (for example, the fallback callback passed to `getOrElse`); do not force a pipeline through unrelated arguments. A callback can have its own pipeline when it transforms its input.

```funx
// Prefer a pipeline inside the callback; the hook itself remains a normal call.
displayed = useMemo(() => countries |> sortCountries(order), [countries, order])
```

Pipeline style is a repository convention, not a compiler-enforced rule. During review, look for nested `Option.map`/`Option.flatMap`/`Option.getOrElse` calls and direct calls that chain multiple transformations, and rewrite those flows as pipelines where the input type is known.

### Railway-oriented effects

- `map` for pure success transformations, `flatMap` when the next stage returns an `Effect`/`Result`, `mapError` at a domain boundary, and `catchTag`/`match` for specific recovery. Let unrelated failures propagate.
- Keep `Effect.runPromise`/`Effect.runCallback` at exactly one edge: React Router actions/loaders, entry modules, or a React effect cleanup boundary. Never run an Effect inside an `effect { ... }` block or a component render.
- Return `Effect` from helpers and compose; decode untrusted input once at the boundary with `Schema`.

### Keep it flat

- No nested `match`: compute bindings first, or use tuple matches and `when` guards.
- Match finite unions exhaustively; do not fall through with `_` for known variants.
- Extract a named helper instead of building a long inline chain; name concepts the domain uses.

---

## 4. Verification Protocol

Run targeted verification during development, and project-wide checks before committing:

```bash
# 1. Typecheck all FunScript files in the project:
npx funscript check app/

# 2. Run unit & component tests:
npm test

# 3. Verify production build:
npm run build

# 4. Scan for idiomatic-policy escapes (ts {}, js, etc.):
npm run check:idiomatic
```
