# PayChangu live setup — utilities.mw

## Configured in app (gitignored `.env`)

| Variable | Purpose |
|----------|---------|
| `PAYCHANGU_PUBLIC_KEY` | `pub-live-...` (client / dashboard) |
| `PAYCHANGU_SECRET_KEY` | `sec-live-...` (API + payment initiation) |
| `PAYCHANGU_WEBHOOK_SECRET` | From dashboard — **you must add this** for signed webhooks |

Mode: **live** (real MWK payments).

## Register webhook in PayChangu dashboard

1. Open [PayChangu Dashboard → Settings → API & Webhooks](https://dashboard.paychangu.com/manage/settings)
2. Set **Webhook URL** to:

   ```
   https://utilities.mw/api/webhook/paychangu
   ```

3. Copy the **Webhook secret** shown there into `.env`:

   ```env
   PAYCHANGU_WEBHOOK_SECRET=your-webhook-secret-from-dashboard
   ```

4. Enable payment / charge notification events and save.

## URLs the app sends to PayChangu

| Purpose | URL |
|---------|-----|
| Webhook (IPN) | `https://utilities.mw/api/webhook/paychangu` |
| User return after pay | `https://utilities.mw/payment/callback?tx={transaction_id}` |

These are built from `BACKEND_URL` and `FRONTEND_URL` in `.env`.

## Verify after deploy

```bash
curl https://utilities.mw/api/paychangu/status
```

Expected: `"paychangu": true`, `"paychangu_mode": "live"`, `"paychangu_webhook_url": "https://utilities.mw/api/webhook/paychangu"`.

## Security

- Live keys are only in gitignored env files — never commit them.
- Webhooks without `PAYCHANGU_WEBHOOK_SECRET` are accepted with a warning (add the secret before go-live).
- Rotate keys in PayChangu if they were exposed in chat.
