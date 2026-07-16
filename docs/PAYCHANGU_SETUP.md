# PayChangu live setup — utilities.mw

## Configured in app (gitignored `.env`)

| Variable | Purpose |
|----------|---------|
| `PAYCHANGU_PUBLIC_KEY` | `pub-live-...` — from Dashboard → API keys |
| `PAYCHANGU_SECRET_KEY` | `sec-live-...` — API calls (`Authorization: Bearer …`) |
| `PAYCHANGU_WEBHOOK_SECRET` | **Separate** signing secret from Dashboard → API & Webhooks (not the same as `sec-live-*`) |

Mode: **live** (real MWK payments).

**Current account (updated):** use the `pub-live-` / `sec-live-` pair in your gitignored `backend/.env` and production host env. After switching PayChangu accounts, you **must** set a new `PAYCHANGU_WEBHOOK_SECRET` from the new dashboard.

**Business email** (PayChangu dashboard, support contact): `support@utilities.mw`  
**Sender** (OTP, receipts): `noreply@utilities.mw` — set `SENDER_EMAIL` / `SENDER_NAME` in `.env`.

---

## Production payment flow (utilities app)

This matches PayChangu’s merchant model: **collect → verify → deliver service → settle to your bank on a schedule**.

```
Customer (app) → PayChangu checkout → PayChangu holds funds
        │
        ├── Webhook POST /api/webhook/paychangu  (trust this, not the browser alone)
        ├── Verify API GET /verify-payment/{tx_ref}  (backup if webhook delayed)
        │
        ▼
Your backend: payment status = processing
        │
        ├── POST /bills/pay (utility amount only) → ESCOM / LWB / … token
        └── 4% platform fee remains in your PayChangu merchant wallet
        │
        ▼
PayChangu automatic bank/mobile settlement (T+1 or T+2 business days)
        → your linked bank or mobile money account (merchant dashboard)
```

### What your app is responsible for

| Step | Owner |
|------|--------|
| Create checkout + store `tx_ref` | Your FastAPI backend |
| Confirm payment (webhook signature + verify API) | Your backend |
| Issue real utility token (`bills/pay`) | Your backend |
| Transfer net revenue to your **bank** | PayChangu (automatic settlement cycle) |
| KYC, payout bank/mobile details | You (PayChangu dashboard) |

**Never** mark a payment successful from the frontend alone. Only trust verified webhook / server-side verify.

### Payment status vs settlement status (database)

| Field | Meaning |
|-------|---------|
| `status` | `pending` → `processing` → `success` / `failed` / `fulfillment_failed` |
| `settlement_status` | `not_settled` until PayChangu pays out to your bank (T+1/T+2); `settled` / `settlement_failed` for finance reconciliation |

Token delivery (`success`) can happen while `settlement_status` is still `not_settled` — that is normal.

---

## Merchant setup (required for automatic settlement)

1. Log in: [PayChangu Dashboard](https://dashboard.paychangu.com)
2. **Settings → Payouts & Settlements** (or equivalent)
3. Add **bank account** or **mobile money** payout details
4. Complete **KYC** (ID, business docs if applicable)
5. Wait for approval

After approval, successful charges move through PayChangu’s settlement cycle (typically **T+1 or T+2 business days**) to your linked account. You can also **withdraw** available balance manually from the dashboard.

Help: [PayChangu Help Center — Settlements & Withdrawals](https://paychangu.com/help) (or in-dashboard support).

---

## Two different “balances” (API vs bank)

### 1. Bank settlement (automatic, T+1/T+2)

Customer money eventually lands in **your bank or mobile money** account. You reconcile using:

- PayChangu dashboard → Transactions / Settlements  
- Your bank statement  
- App `settlement_status` on each transaction  

### 2. PayChangu API wallet (immediate token delivery)

For **instant utility tokens**, this app uses PayChangu’s API wallet:

| Balance | Role |
|---------|------|
| `collection_balance` | Checkout deposits land here first |
| `main_balance` | `POST /bills/pay` debits here (utility amount only) |

If checkout credits **collection** but `main_balance` is too low, token delivery waits (status `processing`). In the dashboard, ensure wallet funds are available for bill pay, or contact PayChangu support to align collection → spendable balance for API bill payments.

Your **4% fee** stays in the merchant wallet after `bills/pay` (only the utility amount is sent to the provider).

```
Customer pays MWK 1,040 (1,000 utility + 40 fee)
  → collection_balance (+1,040)
  → main_balance must cover MWK 1,000 for bills/pay
  → ~MWK 40 remains as platform revenue in PayChangu
  → net amounts settle to your bank on T+1/T+2 per merchant settings
```

---

## Webhook setup (most important)

PayChangu signs each webhook with **HMAC SHA-256** of the **raw JSON body**, sent in the `Signature` HTTP header. This app already implements that (same as [PayChangu’s Node.js recipe](https://developer.paychangu.com/recipes/webhook-authentication-in-javascript-nodejs)) in `backend/utils/paychangu_webhook.py` and `POST /api/webhook/paychangu`.

### Step 1 — Production URL must be HTTPS

PayChangu cannot call `localhost`. Use your live API:

```text
https://utilities.mw/api/webhook/paychangu
```

(`BACKEND_URL` in `.env` must be `https://utilities.mw` so `integration_status()` reports the same URL.)

### Step 2 — PayChangu dashboard (new account)

1. Log in: [PayChangu Dashboard](https://dashboard.paychangu.com) (the **new** merchant account).
2. Go to **Settings → API & Webhooks**: [direct link](https://dashboard.paychangu.com/manage/settings).
3. Under **Webhooks**, set:
   - **Webhook URL:** `https://utilities.mw/api/webhook/paychangu`
   - Enable events for **successful / completed payments** (wording may vary by dashboard version).
4. Copy the **Webhook secret** (signing key). This is **not** your `sec-live-…` API secret.
5. Paste into `backend/.env` and production env, then restart the API:

   ```env
   PAYCHANGU_WEBHOOK_SECRET=paste-webhook-secret-from-dashboard
   ```

### Step 3 — Deploy env (if using Docker / VPS)

Set on the server (same values as local):

```env
PAYCHANGU_PUBLIC_KEY=pub-live-...
PAYCHANGU_SECRET_KEY=sec-live-...
PAYCHANGU_WEBHOOK_SECRET=<from step 2>
```

Restart: `docker compose up -d --build` (or your process manager).

### Step 4 — Verify

```bash
curl https://utilities.mw/api/paychangu/status
```

Expect: `"paychangu": true`, `"paychangu_mode": "live"`, `"paychangu_webhook_secret_set": true`, `"paychangu_webhook_url": "https://utilities.mw/api/webhook/paychangu"`.

Make a small test payment. In server logs you should see `PayChangu webhook event: …`. If payments stay `pending`, the webhook URL or secret is wrong.

### How signature verification works (already in this repo)

| PayChangu sends | Your app does |
|-----------------|---------------|
| Raw JSON body | Reads `await request.body()` (bytes, not re-serialized JSON) |
| Header `Signature` | `HMAC-SHA256(webhook_secret, raw_body)` → hex, compared with `hmac.compare_digest` |
| Invalid / missing signature | HTTP **401** |

If `PAYCHANGU_WEBHOOK_SECRET` is empty, the server **accepts webhooks without checking** (dev only — always set in production).

### Local development (optional tunnel)

Webhooks to your laptop need a public HTTPS tunnel, e.g. ngrok:

```bash
ngrok http 8001
# Use https://xxxx.ngrok-free.app/api/webhook/paychangu in PayChangu dashboard
# Set BACKEND_URL to that ngrok URL temporarily
```

Without a tunnel, rely on the browser **return URL** + `GET /verify-payment/{tx_ref}` on the payment callback page (already implemented).

---

## URLs the app sends to PayChangu

| Purpose | URL (production) |
|---------|------------------|
| Webhook (IPN) | `https://utilities.mw/api/webhook/paychangu` |
| Browser after pay (web) | `https://utilities.mw/api/payment/return?tx_ref={reference}` → redirects to SPA `/payment/callback` |
| Browser after pay (Flutter) | `https://utilities.mw/api/payment/app-return?tx_ref={reference}` → `myutilities://payment/callback?tx_ref=…` |

Built from `BACKEND_URL` and `FRONTEND_URL` in `.env`.

---

## Local development

```env
FRONTEND_URL=http://localhost:3000
BACKEND_URL=http://localhost:8001
ENV=development
```

- Open the app at **http://localhost:3000** (not bare `http://localhost` unless nginx on :80 serves the SPA — see `deployment/nginx.conf`).
- PayChangu return: `http://localhost:8001/api/payment/return?tx_ref=...` → redirects to `:3000/payment/callback`.
- **PayChangu strips ports** on localhost (`:8001` / `:3000` become bare `http://localhost` on port 80). Run the port-80 redirect proxy while testing live checkout locally:

```bash
sudo python3 scripts/dev-localhost80-redirect.py
```

Keep backend (:8001) and frontend (:3000) running. Then `http://localhost/payment/callback?tx_ref=...` works after PayChangu redirect.

---

## Troubleshooting

| Situation | Cause | Action |
|-----------|--------|--------|
| App stays `pending` | Webhook not received | Fix webhook URL + secret; open payment callback (syncs via verify API). |
| `processing`, no token | Wallet: collection vs main | Dashboard wallet / support; Admin → **Stuck payments** → Retry token. |
| Blank / connection error `http://localhost/...` after pay | PayChangu uses port 80; nothing listening | Run `sudo python3 scripts/dev-localhost80-redirect.py` or open `:8001/api/payment/return?tx_ref=...` manually. |
| Blank `http://localhost/payment/callback` | Port 80 not running | Use `:3000` or `:8001/api/payment/return?tx_ref=...`. |
| Money not in bank yet | Normal T+1/T+2 | Check PayChangu Settlements; `settlement_status` stays `not_settled` until payout. |
| Validation timeout | Slow `/bills/validate` | App allows degraded continue; meter rechecked at payment. |

---

## Security

- Live keys only in gitignored `.env` files.
- Verify webhook signatures (`PAYCHANGU_WEBHOOK_SECRET`) before trusting events.
- HTTPS in production; rate limiting and transaction logging recommended.

---

## Verify after deploy

```bash
curl https://utilities.mw/api/paychangu/status
```

Expected: `"paychangu": true`, `"paychangu_mode": "live"`.

---

## Admin settlement reconciliation

PayChangu does **not** expose a bulk settlements list API. The app reconciles using your transaction ledger plus `GET /verify-payment/{tx_ref}` per payment.

**Admin → Settlements**

1. **Sync PayChangu charges** — pulls `amount` and `charges` from verify-payment for open rows.
2. Compare with [PayChangu Dashboard → Settlements](https://dashboard.paychangu.com) and your bank statement (T+1/T+2).
3. Select rows → **Mark settled** (optional note: bank ref, payout date) or **Mark failed**.

**API**

| Endpoint | Purpose |
|----------|---------|
| `GET /api/admin/settlements/reconciliation` | Summary + transaction list |
| `POST /api/admin/settlements/sync-charges` | Refresh PayChangu fees from verify API |
| `POST /api/admin/settlements/mark-settled` | Record bank payout matched |
| `GET /api/admin/settlements/history` | Audit log (`settlement_records`) |

Transaction fields: `settlement_status`, `settled_at`, `settlement_note`, `paychangu_charges_mwk`, `paychangu_amount_charged_mwk`.
