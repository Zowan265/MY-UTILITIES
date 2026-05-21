# Security — encryption and app protection

My Utilities stores personal details (name, email, phone) and transaction data (meter/account numbers, tokens). This document explains how protection works.

## What was added

1. **Field encryption (AES-256-GCM)** — Sensitive database fields are encrypted at rest when `FIELD_ENCRYPTION_KEY` is set.
2. **32-word master passphrase (admin only)** — Protects `/api/admin/*` and the admin dashboard when `APP_GUARD_ENABLED=true`.
3. **Web & Flutter admin unlock** — Only staff opening Admin enter the passphrase (default 8-hour session). Customers use PIN login only.

## One-time setup

From the project root:

```bash
cd backend
python scripts/generate_security_credentials.py
```

The script prints:

- A **32-word master passphrase** — store in a password manager; share only with trusted operators.
- Values for `backend/.env`: `FIELD_ENCRYPTION_KEY`, `LOOKUP_PEPPER`, `JWT_SECRET`, `APP_MASTER_PASSWORD_HASH`.

Copy the env lines into `backend/.env` (and your hosting dashboard). **Never commit the passphrase or generated secrets to git.**

## Environment variables

| Variable | Purpose |
|----------|---------|
| `FIELD_ENCRYPTION_KEY` | Base64url-encoded 32-byte key for AES-256-GCM |
| `LOOKUP_PEPPER` | Secret pepper for hashed email/phone lookups |
| `APP_MASTER_PASSWORD_HASH` | bcrypt hash of the 32-word passphrase |
| `APP_GUARD_ENABLED` | `true` in production to require unlock |
| `APP_UNLOCK_EXPIRATION_MINUTES` | How long unlock tokens last (default 480) |

## Local development

By default, `APP_GUARD_ENABLED` is `false` when `ENV` is not production, and field encryption is skipped if `FIELD_ENCRYPTION_KEY` is unset. To test production security locally:

```env
ENV=production
APP_GUARD_ENABLED=true
FIELD_ENCRYPTION_KEY=...
LOOKUP_PEPPER=...
APP_MASTER_PASSWORD_HASH=...
```

## Encrypted fields

- **Users:** `email`, `phone`, `full_name` (with `email_lookup` / `phone_lookup` for login)
- **Transactions:** `account_number`, `token`, `utility_token`
- **Saved accounts:** `account_number`

Existing plaintext rows continue to work until updated.

## Client behaviour

- **Web:** Customers go straight to login. Admins visiting `/admin` see the unlock screen first; `sessionStorage` holds `app_unlock_token` for `/api/admin/*` only.
- **Flutter:** Customers go straight to login. Admins tap Admin Dashboard in profile → unlock screen if needed → admin tools. Unlock token is sent only on admin API calls.

## HTTPS

Encryption at rest does not replace TLS. Always serve the site and API over HTTPS in production.
