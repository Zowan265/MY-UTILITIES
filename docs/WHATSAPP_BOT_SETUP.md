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

The **phone number** (e.g. `+265 994 123 079`) is **not** any of these four values. You still need a Meta developer app, then copy IDs and secrets from that dashboard.

### Where each value comes from

Do this once at [developers.facebook.com](https://developers.facebook.com/):

1. Create (or open) a **Meta app**. Type: **Business**. Link it to your Meta Business account.
2. Add the **WhatsApp** product (App dashboard → Add product → WhatsApp).
3. Open **WhatsApp → API Setup**.

Then:

| Variable | You invent it or copy it? | Exact place |
|----------|---------------------------|-------------|
| `WHATSAPP_VERIFY_TOKEN` | **You invent it.** Any long random string, e.g. from `openssl rand -hex 24`. | Paste the **same** string into WhatsApp → **Configuration** → Webhooks → Verify token. Meta sends it back on the first GET handshake. |
| `WHATSAPP_APP_SECRET` | Copy from Meta. | App dashboard → **App settings → Basic → App secret** (click Show). This is **not** the access token. |
| `WHATSAPP_PHONE_NUMBER_ID` | Copy from Meta. | WhatsApp → **API Setup**. Next to the number there is a numeric **Phone number ID** (15-ish digits). That ID is what we store, not `+265…`. |
| `WHATSAPP_ACCESS_TOKEN` | Copy from Meta. | **Testing:** API Setup → Generate access token (expires in ~24 hours). **Production:** Business settings → **Users → System users** → create an Admin system user → Generate token with `whatsapp_business_messaging`, `whatsapp_business_management`, and `business_management`. Starts with `EAA…`. |

Webhook callback URL to paste in WhatsApp → Configuration:

```text
https://utilities.mw/api/whatsapp/webhook
```

Subscribe the webhook to the **messages** field.

### Important about “I already have the number”

- `REACT_APP_SUPPORT_WHATSAPP_NUMBER` is the public `wa.me` number customers tap. Keep that as-is.
- Cloud API needs that number **registered on a WhatsApp Business Account** in Meta, not only installed on a phone.
- If the SIM is logged into the regular WhatsApp / WhatsApp Business **app**, Meta often will not let you attach it to Cloud API (unless coexistence is enabled for that account). You may need a dedicated number, or to migrate the existing Business number into Cloud API from API Setup → Add phone number.
- After adding the number, Meta sends an SMS/voice OTP to prove you own it. Then the **Phone number ID** appears on API Setup.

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
