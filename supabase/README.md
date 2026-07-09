# Supabase Edge Functions (`@supabase/server`)

SmartPay Utilities uses **Supabase Edge Functions** with the official [`@supabase/server`](https://www.npmjs.com/package/@supabase/server) SDK for authenticated serverless handlers.

## Install

```bash
cd supabase
npm install
```

Edge Functions on Supabase run on Deno and import the package at deploy time:

```ts
import { withSupabase } from "npm:@supabase/server";
```

The local `package.json` install is for TypeScript tooling and non-Edge Node deployments.

## Environment variables

Copy values from **Supabase Dashboard → Connect** (never commit secrets):

| Variable | Purpose |
|----------|---------|
| `SUPABASE_URL` | Project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Public client key (`auth: "publishable"`) |
| `SUPABASE_SECRET_KEY` | Server/admin key (`auth: "secret"`, `ctx.supabaseAdmin`) |
| `SUPABASE_JWKS_URL` | JWKS endpoint for user JWT verification (`auth: "user"`) |

For local development with the Supabase CLI, these are injected automatically when you run `supabase functions serve`.

For self-hosted / CI, copy `supabase/.env.example` → `supabase/.env`.

## Functions included

| Function | Auth mode | `verify_jwt` | Description |
|----------|-----------|--------------|-------------|
| `health` | `none` | `false` | Public health check |
| `user-session` | `user` | `true` | RLS-scoped `ctx.supabase` (user JWT) |
| `public-data` | `publishable` | `false` | RLS-scoped `ctx.supabase` (publishable key) |
| `internal` | `secret` | `false` | Admin `ctx.supabaseAdmin` (secret key) |

Config: `supabase/config.toml`

## Local development

```bash
# From repo root (requires Supabase CLI + Docker)
supabase start
supabase functions serve

# Test public health
curl http://localhost:54321/functions/v1/health

# Test publishable key (RLS-scoped)
curl -H "apikey: $SUPABASE_PUBLISHABLE_KEY" http://localhost:54321/functions/v1/public-data

# Test internal (secret key)
curl -H "apikey: $SUPABASE_SECRET_KEY" http://localhost:54321/functions/v1/internal
```

## Deploy

```bash
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy health
supabase functions deploy user-session
supabase functions deploy public-data
supabase functions deploy internal

# Or deploy all
supabase functions deploy
```

## Auth modes reference

```ts
import { withSupabase } from "npm:@supabase/server";

// User JWT — ctx.supabase respects RLS
withSupabase({ auth: "user" }, handler);

// Publishable key on apikey header
withSupabase({ auth: "publishable" }, handler);

// Secret key on apikey header — ctx.supabaseAdmin bypasses RLS
withSupabase({ auth: "secret" }, handler);

// No credentials
withSupabase({ auth: "none" }, handler);
```

When using `publishable`, `secret`, or `none`, set `verify_jwt = false` for that function in `config.toml`.
