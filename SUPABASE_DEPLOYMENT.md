# Supabase hosting + backend integration (SmartPay Utilities)

This document explains how to deploy **SmartPay Utilities** using:
- **Hostinger VPS** (KVM, SSH access)
- **Docker** + **Nginx** (already included in the repo)
- **Supabase Postgres** as the database (replacing MongoDB)

## 1) What changed in the backend

The backend still uses the same high-level “Mongo-like” API (`db.<collection>.find_one()`, `insert_one()`, `update_one()`, etc.), but instead of connecting to MongoDB it connects to Supabase and stores each Mongo “document” into a single Postgres JSONB table.

### Table used
`public.document_store` (created in step 3).

If you do not migrate existing Mongo data, your app will start with empty tables and only seed default **providers** on startup.

## 2) Get a Hostinger VPS

Ask for / choose:
- **KVM VPS**
- Ubuntu 22.04 (or 24.04)
- RAM: **4 GB minimum** (8 GB recommended)
- Docker installed (or install it as below)

Install prerequisites on the VPS:

```bash
sudo apt-get update
sudo apt-get install -y docker.io docker-compose git ufw certbot python3-certbot-nginx
sudo systemctl enable docker --now
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```

## Supabase Edge Functions (`@supabase/server`)

Edge Functions live in `supabase/functions/` and use `withSupabase` from `@supabase/server`.

```bash
cd supabase && npm install
supabase functions deploy
```

See **`supabase/README.md`** for auth modes, env vars, and local testing.

Required SDK env vars (Dashboard → **Connect**):
- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`
- `SUPABASE_SECRET_KEY`
- `SUPABASE_JWKS_URL`

---

## Quick setup (you already have a Supabase project)

On your machine (repo root), with **Supabase → Database → Connection string (URI)** in `.env`:

```bash
chmod +x scripts/setup-supabase.sh
./scripts/setup-supabase.sh
```

This will:
1. Generate security credentials into `.env` (`bootstrap_env.py`)
2. Create `public.document_store` in Supabase (`setup_supabase.py`)
3. Verify JSONB read/write works

Then deploy on Hostinger VPS:

```bash
./scripts/deploy-utilities-mw.sh
```

---

## 3) Create the Supabase project + table

1. Create a Supabase project (skip if you already have one).
2. Go to **Project Settings → Database → Connection string**.
3. Add to `.env`:

```bash
SUPABASE_DB_CONNECTION_STRING=postgresql://postgres:YOUR_PASSWORD@db.<project-ref>.supabase.co:5432/postgres?sslmode=require
```

4. Run setup (automated — preferred over manual SQL):

```bash
python3 scripts/setup_supabase.py
```

Or manually in **Supabase Dashboard → SQL Editor**, run:

```sql
-- Use backend/supabase/document_store.sql content
```

Copy the file contents from:
`backend/supabase/document_store.sql`

### Verify you have SSL
Most Supabase connection strings include `sslmode=require`. Keep it as-is.

## 4) Configure Supabase connection in your app env

On the VPS, create `.env`:

```bash
cp deploy/utilities.mw.env.example .env
```

Edit `.env` and set:
- `DB_BACKEND=supabase`
- `SUPABASE_DB_CONNECTION_STRING=...` (from step 3)

Then set your secrets:
- `JWT_SECRET`
- `FIELD_ENCRYPTION_KEY`
- `LOOKUP_PEPPER`
- `APP_MASTER_PASSWORD_HASH` (required if `APP_GUARD_ENABLED=true`)
- `PAYCHANGU_PUBLIC_KEY`, `PAYCHANGU_SECRET_KEY`, `PAYCHANGU_WEBHOOK_SECRET`
- `SENDGRID_API_KEY` (or `SMTP_USER`, `SMTP_PASSWORD` as fallback)

> Never commit `.env` to GitHub.

## 5) (Optional) Migrate existing Mongo data into Supabase

If you already have data in MongoDB and want it in Supabase:

```bash
# Ensure you have:
# - MONGO_URL and DB_NAME pointing to Mongo
# - SUPABASE_DB_CONNECTION_STRING pointing to Supabase
python scripts/migrate_mongo_to_supabase.py
```

Notes:
- The migration is best-effort for docs without an `id` field (most should already have `id`).
- After migration, redeploy the backend.

## 6) Point DNS + enable HTTPS

1. Set DNS `A` record: `utilities.mw` → VPS IP
2. (Optional) Set DNS `A` record: `www.utilities.mw` → same IP
3. Issue TLS with Let’s Encrypt (pick one):

```bash
sudo certbot --nginx -d utilities.mw -d www.utilities.mw
```

## 7) Deploy (Docker)

From the repo root:

```bash
./scripts/deploy-utilities-mw.sh
```

Expected checks:

```bash
curl https://utilities.mw/health
curl https://utilities.mw/api/paychangu/status
```

## 8) Update workflow (easy changes)

When you push code changes:

```bash
ssh <vps-user>@<vps-ip>
cd /path/to/repo
git pull
./scripts/deploy-utilities-mw.sh
```

For smoother updates, set up GitHub Actions with SSH deploy keys.

## 9) Security checklist

Minimum hardening:
- Use HTTPS only
- Set strong `JWT_SECRET`
- Set `FIELD_ENCRYPTION_KEY` + `LOOKUP_PEPPER`
- Keep `.env` permissions tight (`chmod 600 .env`)
- Restrict VPS firewall to only required ports (22/80/443)

## Troubleshooting

### Container exits immediately on startup
Likely causes:
- missing `SUPABASE_DB_CONNECTION_STRING`
- missing `FIELD_ENCRYPTION_KEY` / `LOOKUP_PEPPER`
- `REQUIRE_INTEGRATIONS=true` but PayChangu/email (SendGrid or SMTP) not configured

Check logs:

```bash
docker compose logs -f app
```

