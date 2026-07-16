# Pre-launch checklist — utilities.mw

Code is ready; **hosting, DNS, TLS, PayChangu, and SMTP** are left for you.

## Already configured in code

- Domain: `utilities.mw` and `www.utilities.mw`
- CORS, nginx `server_name`, Docker defaults
- PayChangu routes: `GET /api/paychangu/billers`, `POST /api/paychangu/validate`, `GET /api/paychangu/status`
- Payment webhook: `POST /api/webhook/paychangu`
- SMTP OTP + payment emails (when credentials are set)
- Flutter default API: `https://utilities.mw/api`

## When you have hosting details

1. Point DNS `A` records for `utilities.mw` and `www.utilities.mw` to your server.
2. Enable HTTPS (Certbot or cloud load balancer).
3. Copy env and deploy:

```bash
cp deploy/utilities.mw.env.example .env
# Fill JWT_SECRET, PAYCHANGU_*, SMTP_*
./scripts/deploy-utilities-mw.sh
```

4. After PayChangu + SMTP work, set in `.env`:

```bash
REQUIRE_INTEGRATIONS=true
```

5. Verify:

```bash
curl https://utilities.mw/health
curl https://utilities.mw/api/paychangu/status
```

## PayChangu

Live keys are in gitignored `.env`. See **[docs/PAYCHANGU_SETUP.md](docs/PAYCHANGU_SETUP.md)**.

**You still need to do in PayChangu dashboard** (once `utilities.mw` is live):

1. [Settings → API & Webhooks](https://dashboard.paychangu.com/manage/settings)
2. Webhook URL: `https://utilities.mw/api/webhook/paychangu`
3. Copy **Webhook secret** → `PAYCHANGU_WEBHOOK_SECRET` in `.env`
4. Save and enable notification events

## Email (SendGrid)

Configured in **gitignored** `backend/.env` and root `.env`:

- **Sender (OTP, receipts, notifications):** `noreply@utilities.mw` — display name `utilities.mw` (`SENDER_EMAIL`, `SENDER_NAME`)
- **Support / contact:** `support@utilities.mw` (`BUSINESS_EMAIL`, `REACT_APP_CONTACT_EMAIL`)
- **API:** SendGrid (`SENDGRID_API_KEY`) — `sendgrid` package in `backend/requirements.txt`

Verify `noreply@utilities.mw` in SendGrid **Sender Authentication** (domain or single sender) before going live.

OTP and payment emails send from the noreply address with reply-to support at `support@utilities.mw`. `ALLOW_DEV_OTP=false` so codes are not returned in API responses.

Optional SMTP fallback: set `SMTP_USER` + `SMTP_PASSWORD` if SendGrid is unavailable.

## Flutter store build

```bash
flutter build apk \
  --dart-define=API_BASE_URL=https://utilities.mw/api \
  --dart-define=USE_LOCAL_BACKEND=false
```

## Optional before go-live

- [ ] Remove demo login UI from Flutter release (`kDebugMode` gated — already)
- [ ] Do not deploy `static/` folder as production site
- [ ] Run `cd frontend && npm install` and commit `package-lock.json`
