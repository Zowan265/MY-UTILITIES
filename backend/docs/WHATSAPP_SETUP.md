# WhatsApp Business — Setup & Sandbox Guide

Business line: **0994123079** (`+265994123079`)

## Architecture

- **Twilio** receives WhatsApp messages and POSTs to your API
- **Bot** (`services/whatsapp_bot.py`) guides users through utility payments
- **PIN** is verified before PayChangu checkout
- **PayChangu** handles mobile money / card payment
- **Token** is delivered back on WhatsApp when bill pay succeeds

Webhook URL (production):

```
POST https://utilities.mw/api/webhook/whatsapp/incoming
```

Status check:

```
GET https://utilities.mw/api/whatsapp/status
```

---

## 1. Twilio sandbox (local testing)

Use the sandbox before registering the production number.

### Step 1 — Twilio account

1. Create account at [twilio.com](https://www.twilio.com)
2. Copy **Account SID** and **Auth Token** into `backend/.env`:

```env
TWILIO_ACCOUNT_SID=ACxxxxxxxx
TWILIO_AUTH_TOKEN=your_auth_token
TWILIO_WHATSAPP_SANDBOX=true
TWILIO_WHATSAPP_SANDBOX_FROM=whatsapp:+14155238886
```

### Step 2 — Join the sandbox

1. Twilio Console → **Messaging** → **Try it out** → **Send a WhatsApp message**
2. Note your sandbox code (e.g. `join happy-tiger`)
3. From your **personal test phone**, send WhatsApp to **+1 415 523 8886**:

```
join happy-tiger
```

Sandbox participants must re-join every 3 days.

### Step 3 — Expose local API with ngrok

```bash
cd backend
source .venv/bin/activate
uvicorn server:app --reload --port 8001

# New terminal
ngrok http 8001
```

Copy the HTTPS URL (e.g. `https://abc123.ngrok-free.app`).

### Step 4 — Configure sandbox webhook

Twilio Console → Sandbox settings → **When a message comes in**:

```
POST https://abc123.ngrok-free.app/api/webhook/whatsapp/incoming
```

Method: **POST**

### Step 5 — Test user account

Register on the app/website with the **same phone** as your WhatsApp test device (E.164: `+265...`).

Demo credentials (if seeded):

- Phone: `0999123456` → `+265999123456`
- PIN: `1234`

### Step 6 — Send test messages

Message the sandbox number **+1 415 523 8886**:

| Message | Expected |
|---------|----------|
| `MENU` | Main menu |
| `1` | ESCOM flow → meter → amount → YES → PIN → PayChangu link |
| `PAY ESCOM 1234567890 5000` | Quick pay → PIN → link |
| `STATUS` | Recent WhatsApp payments |

---

## 2. Production sender (+265994123079)

### Register the number

**Option A — Twilio Console (recommended for first setup)**

Twilio Console → **Messaging** → **Senders** → **WhatsApp senders** → register `+265994123079` and complete Meta verification in the UI.

**Option B — Script**

```bash
cd backend
python3 scripts/register_whatsapp_sender.py
# Submit OTP when received:
python3 scripts/register_whatsapp_sender.py --sender-sid XE... --verify 123456
```

First sender on a new account also needs your **WhatsApp Business Account ID (WABA)**:

```env
TWILIO_WHATSAPP_WABA_ID=your_waba_id
```

Or pass `--waba-id your_waba_id` on the command line. Find it in Twilio Console under WhatsApp senders.

### Production `.env`

```env
TWILIO_WHATSAPP_SANDBOX=false
WHATSAPP_BUSINESS_NUMBER=0994123079
TWILIO_WHATSAPP_FROM=whatsapp:+265994123079
```

Point the sender webhook to:

```
POST https://utilities.mw/api/webhook/whatsapp/incoming
```

---

## 3. PIN verification

Before any PayChangu checkout, users enter their **4–6 digit app PIN**.

| Variable | Default | Purpose |
|----------|---------|---------|
| `WHATSAPP_PIN_REQUIRED` | `true` | Require PIN before payment |
| `WHATSAPP_PIN_MAX_ATTEMPTS` | `3` | Lock session after failed attempts |

Flow:

```
Confirm (YES) → Enter PIN → PayChangu link
Quick pay     → Enter PIN → PayChangu link
```

---

## 4. Approved message templates

WhatsApp only allows **free-form replies within 24 hours** of the user's last message. For token delivery, payment reminders, or failure notices **outside** that window, use **approved Content templates**.

Create templates in Twilio Console → **Messaging** → **Content Template Builder** → submit for WhatsApp approval.

### Suggested templates

#### Token delivery (`TWILIO_WHATSAPP_TEMPLATE_TOKEN`)

```
Payment successful — {{1}}
Amount: MWK {{2}}
Reference: {{3}}

Your token:
{{4}}
Units: {{5}}

Enter this token on your meter. Reply MENU for more services.
```

Variables: `1=provider`, `2=amount`, `3=reference`, `4=token`, `5=units`

#### Payment reminder (`TWILIO_WHATSAPP_TEMPLATE_REMINDER`)

```
Utilities MW — payment reminder

{{1}} — MWK {{2}}
Reference: {{3}}

Complete payment:
{{4}}

Reply MENU for other services.
```

Variables: `1=provider`, `2=amount`, `3=reference`, `4=payment_url`

#### Payment failed (`TWILIO_WHATSAPP_TEMPLATE_FAILED`)

```
{{1}}
{{2}} — MWK {{3}}
Reference: {{4}}

Reply MENU to try again.
```

Variables: `1=reason`, `2=provider`, `3=amount`, `4=reference`

### Add Content SIDs to `.env`

```env
TWILIO_WHATSAPP_TEMPLATE_TOKEN=HXxxxxxxxx
TWILIO_WHATSAPP_TEMPLATE_REMINDER=HXxxxxxxxx
TWILIO_WHATSAPP_TEMPLATE_FAILED=HXxxxxxxxx
```

Inside the 24-hour window, the bot sends free-form text. Outside the window, it uses templates automatically.

---

## 5. Payment reminders (cron)

Remind users who received a PayChangu link but did not pay:

```bash
# Manual / cron (every 5 minutes)
curl -X POST http://localhost:8001/api/whatsapp/remind-pending

# Or script
cd backend && python3 scripts/send_whatsapp_reminders.py
```

Each transaction is reminded once (`whatsapp_reminder_sent` flag).

---

## 6. Troubleshooting

| Issue | Fix |
|-------|-----|
| No reply from bot | Check webhook URL, ngrok running, Twilio debugger logs |
| Invalid signature | Ensure webhook URL in Twilio matches exactly (https, no trailing slash mismatch) |
| User not found | Register app account with same `+265...` phone as WhatsApp |
| Incorrect PIN | Use app PIN; max 3 attempts per session |
| Message not delivered outside 24h | Configure Content template SIDs |
| PayChangu link fails | Set `PAYCHANGU_SECRET_KEY`, `DEMO_MODE=false` |
| Sandbox expired | Re-send `join <code>` to +1 415 523 8886 |

Twilio logs: Console → **Monitor** → **Logs** → **Errors & Warnings**
