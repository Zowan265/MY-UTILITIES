# Deployment Guide — utilities.mw

See also **[PRE_LAUNCH.md](PRE_LAUNCH.md)** for PayChangu, SMTP, and DNS steps.

Production site: **https://utilities.mw**  
API (same host): **https://utilities.mw/api**

Nginx serves the React build at `/` and proxies `/api/` to FastAPI.

## What you still need to provide

| Variable | Action |
|----------|--------|
| `JWT_SECRET` | `openssl rand -hex 32` |
| `PAYCHANGU_SECRET_KEY` / `PAYCHANGU_PUBLIC_KEY` | PayChangu dashboard |
| `SMTP_USER` / `SMTP_PASSWORD` | For registration & PIN reset OTP email |
| DNS | Point `utilities.mw` (and optional `www`) to your server |
| TLS | HTTPS certificate (Let's Encrypt on the host or load balancer) |

## Quick deploy (Docker)

```bash
# 1. Secrets and env
cp deploy/utilities.mw.env.example .env
# Edit .env — set JWT_SECRET, PayChangu, SMTP

# 2. Frontend lockfile (first time only)
cd frontend && npm install && cd ..

# 3. Build and run
docker compose build --build-arg REACT_APP_BACKEND_URL=https://utilities.mw
docker compose up -d
```

## Environment reference

See `.env.example` and `deploy/utilities.mw.env.example`.

| Variable | Production value |
|----------|------------------|
| `REACT_APP_BACKEND_URL` | `https://utilities.mw` |
| `FRONTEND_URL` | `https://utilities.mw` |
| `BACKEND_URL` | `https://utilities.mw` |
| `CORS_ORIGINS` | `https://utilities.mw` (add `https://www.utilities.mw` if needed) |

## Local development

```bash
cp .env.example backend/.env
# In backend/.env use ENV=development, ALLOW_DEV_OTP=true, DEMO_MODE=true

cd backend && uvicorn server:app --reload --port 8001

cd frontend
echo "REACT_APP_BACKEND_URL=http://localhost:8001" > .env
npm install && npm start
```

## Flutter mobile (utilities.mw)

```bash
flutter build apk \
  --dart-define=API_BASE_URL=https://utilities.mw/api \
  --dart-define=USE_LOCAL_BACKEND=false

# iOS
flutter build ios \
  --dart-define=API_BASE_URL=https://utilities.mw/api \
  --dart-define=USE_LOCAL_BACKEND=false
```

Default release URL in code is `https://utilities.mw/api` when not using local backend.

## DNS checklist

1. `A` record: `utilities.mw` → server IP  
2. Optional: `www.utilities.mw` → same IP (add to `CORS_ORIGINS` if used)  
3. Enable HTTPS before going live (PayChangu callbacks require valid URLs)

## Health check

`GET https://utilities.mw/health`

## Render (Blueprint)

This repo includes `render.yaml` for one-click deploy on [Render](https://render.com).

1. Push this branch, then **Render Dashboard → Blueprints → New Blueprint Instance** (or sync an existing service).
2. On first deploy, fill in secrets prompted for `sync: false` vars (copy from your local `.env`).
3. **Build arg / env:** `REACT_APP_BACKEND_URL=https://utilities.mw`.
4. **Custom domain:** add `utilities.mw` in service Settings → point DNS CNAME to `*.onrender.com`.
5. Nginx binds to Render's `PORT` automatically via `deployment/start.sh` — no manual `PORT=80` needed.
6. **Login:** use `https://utilities.mw/login`. The default `*.onrender.com` host redirects there (except `/health`) so Google Sign-In does not hit `origin_mismatch`.

See `render.yaml` for the full service definition (Frankfurt region, Starter plan, `/health` check).

## Components

| Path | Deploy? |
|------|---------|
| Docker (`frontend` + `backend`) | Yes |
| `flutter/` | App Store / Play Store (separate) |
| `static/` | No — offline demo only |
