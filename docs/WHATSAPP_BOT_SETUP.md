# WhatsApp bill-pay chatbot — setup

Customers can pay ESCOM, water boards, DStv/GOtv/StarTimes, and MRA from WhatsApp.
Payment never happens *inside* the chat: they approve **Airtel Money / TNM Mpamba**
on their phone, or open a **PayChangu checkout link**. Tokens and receipts are
delivered back in the same thread.

We **never** ask for a SmartPay PIN, card number, or OTP on WhatsApp.

## What you need

1. A [Meta Business](https://business.facebook.com/) account
2. A WhatsApp Business Account + a phone number (can be the existing support number)
3. An app in [Meta for Developers](https://developers.facebook.com/) with the **WhatsApp** product
4. Live PayChangu keys (same ones the website already uses)

## Environment variables

Add these to `backend/.env` and production host env (never commit them):

```env
WHATSAPP_VERIFY_TOKEN=long-random-string-you-invent
WHATSAPP_APP_SECRET=meta-app-secret-from-app-settings
WHATSAPP_ACCESS_TOKEN=permanent-system-user-token
WHATSAPP_PHONE_NUMBER_ID=123456789012345
# optional, default v21.0
WHATSAPP_GRAPH_VERSION=v21.0
```

| Variable | Where to get it |
|----------|-----------------|
| `WHATSAPP_VERIFY_TOKEN` | Invent a long random string. You paste the **same** value into Meta's webhook settings. |
| `WHATSAPP_APP_SECRET` | Meta app → Settings → Basic → App secret. Used to verify `X-Hub-Signature-256`. |
| `WHATSAPP_ACCESS_TOKEN` | WhatsApp → API Setup → temporary token for testing, then a **permanent** System User token for production. |
| `WHATSAPP_PHONE_NUMBER_ID` | WhatsApp → API Setup → Phone number ID (not the display number). |

Webhook URL (production):

```text
https://utilities.mw/api/whatsapp/webhook
```

Meta will:

1. **GET** that URL with `hub.mode=subscribe`, `hub.verify_token`, `hub.challenge` — we echo the challenge when the token matches.
2. **POST** inbound messages as JSON, signed with HMAC-SHA256 of the raw body.

Subscribe to the **messages** field on your WhatsApp Business Account.

## Customer flow

1. Customer messages the business number (or taps the site's WhatsApp button).
2. Bot shows a menu: electricity, water, TV, tax.
3. Customer sends meter/account + amount. Bot validates via PayChangu when live.
4. Customer confirms the account name. **No PIN.**
5. Customer picks Airtel Money, TNM Mpamba, or a payment link.
6. PayChangu webhook fulfills the bill as usual; the bot texts the token or receipt back.

Type **agent** to pause the bot and talk to a person. Type **menu** to resume.

## Security notes

- Webhook signature is required in production (`WHATSAPP_APP_SECRET`).
- Inbound messages are rate-limited per WhatsApp id.
- Guest accounts can be created from a WhatsApp number (`auth_provider=whatsapp`, no PIN) so first-time customers can pay without installing the app. They can later register on the website with the same phone.
- Payment limits and the 4% platform fee are the same as the website.

## Local testing without Meta

Leave the WhatsApp env vars empty. Unit tests cover the conversation engine and webhook handshake. To try a live sandbox number, use Meta's test number from API Setup and a tunnel (ngrok) pointed at:

```text
https://<tunnel>/api/whatsapp/webhook
```

Check `GET /api/health` — `integrations.whatsapp` should be `true` once the token and phone number id are set.
