"""WhatsApp bill-pay conversation engine.

People pay ESCOM / water / TV / MRA from chat. Payment always leaves WhatsApp
(PayChangu checkout link or a mobile-money prompt). We never collect a PIN,
card number, or CVV in this channel.
"""
from __future__ import annotations

import logging
import uuid
from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi import HTTPException

from models.schemas import Transaction
from services.paychangu_service import (
    PROVIDER_TO_BILLER,
    get_mobile_money_operators,
    initiate_direct_charge,
    initiate_hosted_checkout,
    normalize_account_type,
    validate_bill,
)
from services.whatsapp_service import OutgoingMessage, send_outgoing, send_text
from utils.amount_limits import validate_payment_amount
from utils.config import (
    BACKEND_URL,
    BUSINESS_EMAIL,
    DEMO_MODE,
    FRONTEND_URL,
    PAYMENT_TIMEOUT_MINUTES,
    SITE_DISPLAY_NAME,
    is_paychangu_configured,
)
from utils.database import db
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.field_encryption import decrypt_value, encrypt_value
from utils.rate_limit import try_acquire_rate
from utils.transaction_crypto import (
    decrypt_transaction_for_api,
    prepare_transaction_for_storage,
)
from utils.user_crypto import (
    decrypt_user_for_api,
    find_user_by_identifier,
    prepare_user_for_storage,
)
from utils.whatsapp import (
    looks_like_pin_leak,
    parse_amount_mwk,
    wa_id_to_e164,
    wa_id_to_local_momo,
)

logger = logging.getLogger(__name__)

SESSION_TTL_MINUTES = 30
HISTORY_LIMIT = 5
MENU_RATE_LIMIT = 20
MENU_RATE_WINDOW = 60

STATE_IDLE = "idle"
STATE_ACCOUNT = "await_account"
STATE_AMOUNT = "await_amount"
STATE_CONFIRM = "await_confirm"
STATE_PAY = "await_pay_method"
STATE_MOMO = "await_momo_number"
STATE_HANDOFF = "handoff"

CATEGORIES = {
    "cat:electricity": [
        ("ESCOM", "ESCOM prepaid", "Meter token"),
        ("ESCOM_POSTPAID", "ESCOM postpaid", "Account bill"),
    ],
    "cat:water": [
        ("LWB_PREPAID", "LWB prepaid", "Lilongwe meter"),
        ("LWB", "LWB postpaid", "Lilongwe account"),
        ("BWB_PREPAID", "BWB prepaid", "Blantyre meter"),
        ("BWB", "BWB postpaid", "Blantyre account"),
        ("NRWB_PREPAID", "NRWB prepaid", "North meter"),
        ("NRWB", "NRWB postpaid", "North account"),
    ],
    "cat:tv": [
        ("DSTV", "DStv", "Smart card"),
        ("GOTV", "GOtv", "IUC number"),
        ("STARTIMES", "StarTimes", "Smart card"),
    ],
    "cat:tax": [
        ("MRA", "MRA tax", "PRN or TPIN"),
    ],
}

TEXT_ALIASES = {
    "electricity": "cat:electricity",
    "escom": "cat:electricity",
    "power": "cat:electricity",
    "units": "cat:electricity",
    "light": "cat:electricity",
    "lights": "cat:electricity",
    "water": "cat:water",
    "lwb": "cat:water",
    "bwb": "cat:water",
    "nrwb": "cat:water",
    "tv": "cat:tv",
    "dstv": "cat:tv",
    "gotv": "cat:tv",
    "startimes": "cat:tv",
    "tax": "cat:tax",
    "mra": "cat:tax",
    "duty": "cat:tax",
    "history": "cmd:history",
    "receipt": "cmd:history",
    "receipts": "cmd:history",
    "token": "cmd:token",
    "help": "cmd:help",
}

MENU_WORDS = {
    "hi", "hello", "hey", "menu", "start", "begin", "moni", "bwanji",
    "hiya", "hola",
}
CANCEL_WORDS = {"cancel", "stop", "reset", "nevermind", "never mind"}
HANDOFF_WORDS = {"agent", "human", "person", "support", "operator"}

PIN_WARNING = (
    "We never ask for your SmartPay PIN, card number, or OTP on WhatsApp. "
    "If you typed a PIN here, change it in the app. Type *menu* to pay a bill."
)

WELCOME = (
    f"Hi, I'm {SITE_DISPLAY_NAME} on WhatsApp.\n\n"
    "Pay electricity, water, TV, or tax from this chat. "
    "You will confirm on Airtel Money / TNM Mpamba, or open a secure payment link — "
    "we never take your PIN here.\n\n"
    "Type *agent* anytime to talk to a person. Type *cancel* to start over."
)


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _iso(dt: datetime | None = None) -> str:
    return (dt or _now()).isoformat()


def resolve_command(text: str, button_id: Optional[str] = None) -> Optional[str]:
    """Map inbound text or a WhatsApp interactive id to a command / category id."""
    if button_id:
        return button_id.strip()
    raw = (text or "").strip()
    if not raw:
        return None
    lower = raw.lower()
    if lower in MENU_WORDS:
        return "cmd:menu"
    if lower in CANCEL_WORDS:
        return "cmd:cancel"
    if lower in HANDOFF_WORDS:
        return "cmd:handoff"
    if lower in TEXT_ALIASES:
        return TEXT_ALIASES[lower]
    if lower in {"1", "one"}:
        return "cat:electricity"
    if lower in {"2", "two"}:
        return "cat:water"
    if lower in {"3", "three"}:
        return "cat:tv"
    return None


def main_menu() -> OutgoingMessage:
    return OutgoingMessage(
        text=WELCOME,
        list_button="Choose a bill",
        list_section_title="Pay a bill",
        list_rows=[
            ("cat:electricity", "Electricity", "ESCOM prepaid or postpaid"),
            ("cat:water", "Water", "LWB, BWB, NRWB"),
            ("cat:tv", "TV packages", "DStv, GOtv, StarTimes"),
            ("cat:tax", "Tax", "MRA PRN or TPIN"),
            ("cmd:history", "Recent bills", "Last payments in this chat"),
            ("cmd:help", "Help", "How paying here works"),
        ],
    )


def help_message() -> OutgoingMessage:
    return OutgoingMessage(
        text=(
            "How to pay on WhatsApp:\n"
            "1. Pick electricity, water, TV, or tax.\n"
            "2. Send the meter or account number.\n"
            "3. Send the amount in MWK.\n"
            "4. Confirm the name we show you.\n"
            "5. Approve Airtel Money / TNM Mpamba on your phone, or open the payment link.\n\n"
            "Your token or receipt comes back in this chat.\n\n"
            "We never ask for your PIN here. Type *agent* for a person, *menu* to start."
        ),
        buttons=[("cmd:menu", "Main menu"), ("cmd:handoff", "Talk to a person")],
    )


async def handle_inbound(
    wa_id: str,
    text: str,
    *,
    button_id: Optional[str] = None,
    profile_name: Optional[str] = None,
    message_id: Optional[str] = None,
) -> list[OutgoingMessage]:
    """Process one inbound WhatsApp message and return replies (not yet sent)."""
    retry = try_acquire_rate(f"whatsapp:{wa_id}", MENU_RATE_LIMIT, MENU_RATE_WINDOW)
    if retry:
        return [OutgoingMessage(text=f"Easy — too many messages. Try again in {retry}s.")]

    if looks_like_pin_leak(text or ""):
        logger.warning("WhatsApp PIN-like message ignored for wa_id ending %s", wa_id[-4:])
        return [OutgoingMessage(text=PIN_WARNING)]

    if message_id:
        existing = await db.whatsapp_inbound.find_one({"id": message_id}, {"_id": 0, "id": 1})
        if existing:
            return []
        await db.whatsapp_inbound.insert_one(
            {"id": message_id, "wa_id": wa_id, "created_at": _iso()}
        )

    session = await _load_session(wa_id)
    command = resolve_command(text, button_id)

    if command == "cmd:handoff":
        session["state"] = STATE_HANDOFF
        session["handoff"] = True
        await _save_session(session)
        return [OutgoingMessage(
            text=(
                "A person will reply in this chat. "
                "Type *menu* if you want the bot back."
            )
        )]

    if session.get("handoff") and command not in {"cmd:menu", "cmd:cancel"}:
        return []

    if command in {"cmd:menu", "cmd:cancel"} or (
        session.get("state") in (STATE_IDLE, STATE_HANDOFF) and command is None and not (text or "").strip()
    ):
        session = _fresh_session(wa_id, session.get("user_id"))
        if command == "cmd:cancel":
            await _save_session(session)
            return [
                OutgoingMessage(text="Cancelled. Nothing was charged."),
                main_menu(),
            ]
        await _save_session(session)
        return [main_menu()]

    if command == "cmd:help":
        return [help_message()]

    if command == "cmd:history":
        user = await _user_for_wa(wa_id, profile_name)
        session["user_id"] = user["id"]
        await _save_session(session)
        return [await _history_message(user["id"])]

    if command == "cmd:token":
        user = await _user_for_wa(wa_id, profile_name)
        return [await _last_token_message(user["id"])]

    if command and command.startswith("cat:"):
        return await _start_category(session, wa_id, command, profile_name)

    if command and command.startswith("p:"):
        return await _start_provider(session, wa_id, command[2:], profile_name)

    state = session.get("state") or STATE_IDLE

    if state == STATE_ACCOUNT:
        return await _capture_account(session, text)
    if state == STATE_AMOUNT:
        return await _capture_amount(session, text)
    if state == STATE_CONFIRM:
        return await _capture_confirm(session, command, text)
    if state == STATE_PAY:
        return await _capture_pay_method(session, command, text)
    if state == STATE_MOMO:
        if command == "pay:link":
            return await _start_checkout(session)
        return await _capture_momo(session, command, text)

    if command is None and (text or "").strip():
        if session.get("state") in (STATE_IDLE, None) and (text or "").strip().isdigit() and 4 <= len((text or "").strip()) <= 6:
            return [OutgoingMessage(text=PIN_WARNING)]
        return [main_menu()]

    await _save_session(session)
    return [main_menu()]


async def process_and_reply(
    wa_id: str,
    text: str,
    *,
    button_id: Optional[str] = None,
    profile_name: Optional[str] = None,
    message_id: Optional[str] = None,
) -> None:
    replies = await handle_inbound(
        wa_id,
        text,
        button_id=button_id,
        profile_name=profile_name,
        message_id=message_id,
    )
    for reply in replies:
        await send_outgoing(wa_id, reply)


async def notify_whatsapp_payment(
    tx: dict,
    *,
    kind: str,
    token: Optional[str] = None,
    extra: Optional[str] = None,
) -> None:
    """Push payment result back into the originating WhatsApp chat."""
    wa_id = (tx or {}).get("whatsapp_wa_id")
    if not wa_id or (tx or {}).get("channel") != "whatsapp":
        return
    provider = tx.get("provider_code") or "bill"
    amount = tx.get("amount")
    try:
        amount_label = f"MWK {float(amount):,.0f}"
    except (TypeError, ValueError):
        amount_label = "your bill"
    account = decrypt_value(tx.get("account_number", "")) or ""
    account_tail = account[-4:] if len(account) >= 4 else account

    if kind == "success":
        if token:
            body = (
                f"Payment confirmed for {provider} ({amount_label}, meter …{account_tail}).\n\n"
                f"Token:\n{token}\n\n"
                "Keep this message. Type *menu* to pay another bill."
            )
        else:
            body = (
                f"Payment confirmed for {provider} ({amount_label}, account …{account_tail}). "
                "The biller has been paid. Type *menu* for another bill."
            )
    elif kind == "pending":
        body = (
            extra
            or f"Payment received for {provider}. We are still issuing your token — we will message you here."
        )
    else:
        body = extra or (
            f"The {provider} payment did not go through. Nothing extra was taken. "
            "Type *menu* to try again."
        )

    await send_text(wa_id, body)
    session = await _load_session(wa_id)
    session = _fresh_session(wa_id, session.get("user_id") or tx.get("user_id"))
    await _save_session(session)


def extract_inbound_messages(payload: dict) -> list[dict]:
    """Flatten a Meta Cloud API webhook into chat messages (skip delivery receipts)."""
    out = []
    for entry in payload.get("entry") or []:
        for change in entry.get("changes") or []:
            value = change.get("value") or {}
            contacts = {c.get("wa_id"): c for c in (value.get("contacts") or []) if c.get("wa_id")}
            for msg in value.get("messages") or []:
                wa_id = msg.get("from") or ""
                if not wa_id:
                    continue
                profile = ((contacts.get(wa_id) or {}).get("profile") or {}).get("name")
                text = ""
                button_id = None
                msg_type = msg.get("type")
                if msg_type == "text":
                    text = ((msg.get("text") or {}).get("body") or "").strip()
                elif msg_type == "interactive":
                    interactive = msg.get("interactive") or {}
                    if interactive.get("type") == "button_reply":
                        button_id = (interactive.get("button_reply") or {}).get("id")
                        text = (interactive.get("button_reply") or {}).get("title") or ""
                    elif interactive.get("type") == "list_reply":
                        button_id = (interactive.get("list_reply") or {}).get("id")
                        text = (interactive.get("list_reply") or {}).get("title") or ""
                elif msg_type == "button":
                    button_id = (msg.get("button") or {}).get("payload")
                    text = (msg.get("button") or {}).get("text") or ""
                out.append({
                    "wa_id": wa_id,
                    "text": text,
                    "button_id": button_id,
                    "profile_name": profile,
                    "message_id": msg.get("id"),
                })
    return out


def _fresh_session(wa_id: str, user_id: Optional[str] = None) -> dict:
    return {
        "wa_id": wa_id,
        "user_id": user_id,
        "state": STATE_IDLE,
        "handoff": False,
        "provider_code": None,
        "account_number": None,
        "customer_name": None,
        "amount": None,
        "transaction_id": None,
        "updated_at": _iso(),
    }


async def _load_session(wa_id: str) -> dict:
    doc = await db.whatsapp_sessions.find_one({"wa_id": wa_id}, {"_id": 0})
    if not doc:
        return _fresh_session(wa_id)
    updated = doc.get("updated_at") or ""
    try:
        stamp = datetime.fromisoformat(updated.replace("Z", "+00:00"))
        if stamp.tzinfo is None:
            stamp = stamp.replace(tzinfo=timezone.utc)
        if _now() - stamp > timedelta(minutes=SESSION_TTL_MINUTES):
            return _fresh_session(wa_id, doc.get("user_id"))
    except ValueError:
        pass
    if doc.get("account_number"):
        doc["account_number"] = decrypt_value(doc["account_number"]) or doc["account_number"]
    return doc


async def _save_session(session: dict) -> None:
    stored = dict(session)
    stored["updated_at"] = _iso()
    if stored.get("account_number"):
        stored["account_number"] = encrypt_value(str(stored["account_number"]))
    await db.whatsapp_sessions.update_one(
        {"wa_id": stored["wa_id"]},
        {"$set": stored},
        upsert=True,
    )


async def _user_for_wa(wa_id: str, profile_name: Optional[str]) -> dict:
    e164 = wa_id_to_e164(wa_id)
    user = await find_user_by_identifier("phone", e164) if e164 else None
    if not user:
        local = wa_id_to_local_momo(wa_id)
        if local:
            user = await find_user_by_identifier("phone", f"+265{local.lstrip('0')}")
    if user:
        return decrypt_user_for_api(user)

    name = (profile_name or "WhatsApp customer").strip()[:80] or "WhatsApp customer"
    raw = {
        "id": str(uuid.uuid4()),
        "phone": e164,
        "full_name": name,
        "email": None,
        "created_at": _iso(),
        "is_verified": True,
        "is_admin": False,
        "auth_provider": "whatsapp",
        "needs_pin_setup": True,
        "created_via": "whatsapp_bot",
    }
    stored = prepare_user_for_storage(raw)
    await db.users.insert_one(stored)
    logger.info("Created WhatsApp guest user for %s", e164)
    return decrypt_user_for_api(stored)


async def _start_category(session: dict, wa_id: str, category_id: str, profile_name: Optional[str]) -> list[OutgoingMessage]:
    providers = CATEGORIES.get(category_id) or []
    if not providers:
        return [main_menu()]
    if len(providers) == 1:
        return await _start_provider(session, wa_id, providers[0][0], profile_name)
    rows = [(f"p:{code}", title, desc) for code, title, desc in providers]
    session["state"] = STATE_IDLE
    await _save_session(session)
    return [OutgoingMessage(
        text="Which account are you paying?",
        list_button="Pick provider",
        list_section_title="Providers",
        list_rows=rows,
    )]


async def _start_provider(session: dict, wa_id: str, provider_code: str, profile_name: Optional[str]) -> list[OutgoingMessage]:
    provider = await db.providers.find_one({"code": provider_code, "is_active": {"$ne": False}}, {"_id": 0})
    if not provider:
        return [OutgoingMessage(text="That provider is not available right now. Type *menu*.")]
    user = await _user_for_wa(wa_id, profile_name)
    session.update({
        "user_id": user["id"],
        "state": STATE_ACCOUNT,
        "provider_code": provider_code,
        "account_number": None,
        "customer_name": None,
        "amount": None,
        "transaction_id": None,
        "handoff": False,
    })
    await _save_session(session)
    label = provider.get("account_label") or "account number"
    return [OutgoingMessage(
        text=f"Send the {label} for {provider.get('name') or provider_code}.",
        buttons=[("cmd:cancel", "Cancel")],
    )]


async def _capture_account(session: dict, text: str) -> list[OutgoingMessage]:
    account = "".join(ch for ch in (text or "") if ch.isalnum())
    if len(account) < 6:
        return [OutgoingMessage(text="That looks too short. Send the full meter or account number.")]
    if looks_like_pin_leak(text or ""):
        return [OutgoingMessage(text=PIN_WARNING)]
    session["account_number"] = account
    session["state"] = STATE_AMOUNT
    await _save_session(session)
    provider = await db.providers.find_one({"code": session["provider_code"]}, {"_id": 0}) or {}
    min_amt = int(provider.get("min_amount") or 100)
    max_amt = int(provider.get("max_amount") or 1_000_000)
    return [OutgoingMessage(
        text=(
            f"How much in MWK? Minimum {min_amt:,}, maximum {max_amt:,}. "
            "Send a number only, e.g. 5000."
        ),
        buttons=[("cmd:cancel", "Cancel")],
    )]


async def _capture_amount(session: dict, text: str) -> list[OutgoingMessage]:
    amount = parse_amount_mwk(text or "")
    if amount is None:
        return [OutgoingMessage(text="Send the amount as a number, e.g. 5000.")]
    provider = await db.providers.find_one({"code": session["provider_code"]}, {"_id": 0})
    if not provider:
        session["state"] = STATE_IDLE
        await _save_session(session)
        return [OutgoingMessage(text="That provider is unavailable. Type *menu*.")]
    try:
        await validate_payment_amount(
            session["user_id"],
            amount,
            provider_code=session["provider_code"],
        )
    except HTTPException as exc:
        return [OutgoingMessage(text=str(exc.detail))]

    session["amount"] = float(amount)
    account = session.get("account_number") or ""
    biller = PROVIDER_TO_BILLER.get(session["provider_code"], (session["provider_code"] or "").lower())
    account_type = normalize_account_type(session["provider_code"], None)
    validation = await validate_bill(
        biller_id=biller,
        account_number=account,
        amount=amount,
        account_type=account_type,
    )
    if validation.get("success") and validation.get("valid") is False:
        session["state"] = STATE_ACCOUNT
        session["account_number"] = None
        await _save_session(session)
        return [OutgoingMessage(
            text=validation.get("message") or "That meter/account was not recognised. Send it again."
        )]
    customer_name = validation.get("customer_name")
    session["customer_name"] = customer_name
    session["state"] = STATE_CONFIRM
    await _save_session(session)

    fee = calculate_platform_fee(amount)
    total = calculate_total_with_fee(amount)
    name_line = f"Name: {customer_name}\n" if customer_name else ""
    warn = ""
    if not validation.get("success"):
        warn = "\nWe could not double-check the name just now. Please still confirm the number is yours.\n"
    return [OutgoingMessage(
        text=(
            f"Please check this is right. We never ask for your PIN here.\n\n"
            f"{provider.get('name') or session['provider_code']}\n"
            f"Account: {account}\n"
            f"{name_line}"
            f"Amount: MWK {amount:,.0f}\n"
            f"Fee (4%): MWK {fee:,.0f}\n"
            f"Total: MWK {total:,.0f}"
            f"{warn}\n"
            "Tap Confirm to pay."
        ),
        buttons=[("confirm:yes", "Confirm"), ("confirm:no", "Cancel")],
    )]


async def _capture_confirm(session: dict, command: Optional[str], text: str) -> list[OutgoingMessage]:
    lower = (text or "").strip().lower()
    if command == "confirm:no" or lower in CANCEL_WORDS or lower in {"no", "n"}:
        session = _fresh_session(session["wa_id"], session.get("user_id"))
        await _save_session(session)
        return [OutgoingMessage(text="Cancelled. Nothing was charged."), main_menu()]
    if command != "confirm:yes" and lower not in {"yes", "y", "confirm", "ok"}:
        return [OutgoingMessage(
            text="Tap Confirm if this bill is correct, or Cancel to stop.",
            buttons=[("confirm:yes", "Confirm"), ("confirm:no", "Cancel")],
        )]
    session["state"] = STATE_PAY
    await _save_session(session)
    return [OutgoingMessage(
        text=(
            "How would you like to pay? Airtel Money and TNM Mpamba send a prompt "
            "to your phone. Pay link opens a secure PayChangu page."
        ),
        buttons=[
            ("pay:airtel", "Airtel Money"),
            ("pay:tnm", "TNM Mpamba"),
            ("pay:link", "Pay link"),
        ],
    )]


async def _capture_pay_method(session: dict, command: Optional[str], text: str) -> list[OutgoingMessage]:
    lower = (text or "").strip().lower()
    method = command or ""
    if lower in {"airtel", "airtel money"}:
        method = "pay:airtel"
    elif lower in {"tnm", "mpamba", "tnm mpamba"}:
        method = "pay:tnm"
    elif lower in {"link", "pay link", "checkout", "card"}:
        method = "pay:link"

    if method == "pay:link":
        return await _start_checkout(session)
    if method in {"pay:airtel", "pay:tnm"}:
        session["momo_operator"] = "airtel" if method == "pay:airtel" else "tnm"
        session["state"] = STATE_MOMO
        await _save_session(session)
        default = wa_id_to_local_momo(session["wa_id"])
        display = default or "your number"
        return [OutgoingMessage(
            text=(
                f"We'll send the {session['momo_operator'].upper()} prompt to {display}. "
                "Reply YES to use it, or send a different mobile-money number "
                "(e.g. 0991234567)."
            ),
            buttons=[("momo:yes", "Use this number"), ("cmd:cancel", "Cancel")],
        )]
    return [OutgoingMessage(
        text="Pick Airtel Money, TNM Mpamba, or Pay link.",
        buttons=[
            ("pay:airtel", "Airtel Money"),
            ("pay:tnm", "TNM Mpamba"),
            ("pay:link", "Pay link"),
        ],
    )]


async def _capture_momo(session: dict, command: Optional[str], text: str) -> list[OutgoingMessage]:
    lower = (text or "").strip().lower()
    mobile = wa_id_to_local_momo(session["wa_id"])
    use_default = command == "momo:yes" or lower in {"yes", "y", "ok", "use this number"}
    if not use_default:
        candidate = wa_id_to_local_momo(text or "")
        if len(candidate) == 10 and candidate.startswith("0"):
            mobile = candidate
        else:
            return [OutgoingMessage(
                text="Send a mobile-money number like 0991234567, or YES to use this WhatsApp number."
            )]
    return await _start_direct_charge(session, mobile)


async def _create_pending_transaction(session: dict) -> dict:
    provider_code = session["provider_code"]
    amount = float(session["amount"])
    account = session["account_number"]
    user_id = session["user_id"]
    payment_expires_at = (_now() + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)).isoformat()
    tx = Transaction(
        user_id=user_id,
        provider_code=provider_code,
        account_number=account,
        account_type=normalize_account_type(provider_code, None),
        amount=amount,
        customer_name=session.get("customer_name"),
    )
    tx_dict = tx.model_dump()
    tx_dict["fee"] = calculate_platform_fee(amount)
    tx_dict["total"] = calculate_total_with_fee(amount)
    tx_dict["payment_expires_at"] = payment_expires_at
    tx_dict["channel"] = "whatsapp"
    tx_dict["whatsapp_wa_id"] = session["wa_id"]
    stored = prepare_transaction_for_storage(tx_dict)
    await db.transactions.insert_one(stored)
    session["transaction_id"] = tx_dict["id"]
    await _save_session(session)
    return tx_dict


def _payments_offline_message() -> OutgoingMessage:
    site = (FRONTEND_URL or "https://utilities.mw").rstrip("/")
    return OutgoingMessage(
        text=(
            "Live payments from WhatsApp are not available right now. "
            f"You can still pay on {site} — we will not take a PIN in this chat."
        ),
        preview_url=True,
    )


async def _start_checkout(session: dict) -> list[OutgoingMessage]:
    if DEMO_MODE or not is_paychangu_configured():
        session["state"] = STATE_IDLE
        await _save_session(session)
        return [_payments_offline_message()]
    tx = await _create_pending_transaction(session)
    user = await db.users.find_one({"id": session["user_id"]}, {"_id": 0})
    plain_user = decrypt_user_for_api(user) or {}
    name_parts = (plain_user.get("full_name") or "Customer").split()
    backend = (BACKEND_URL or FRONTEND_URL or "https://utilities.mw").rstrip("/")
    pay_return = f"{backend}/api/payment/return?tx_ref={tx['reference']}"
    result = await initiate_hosted_checkout(
        amount=int(tx["total"]),
        tx_ref=tx["reference"],
        email=plain_user.get("email") or BUSINESS_EMAIL,
        first_name=name_parts[0],
        last_name=name_parts[-1] if len(name_parts) > 1 else "User",
        callback_url=pay_return,
        return_url=f"{pay_return}&status=cancelled",
        title=SITE_DISPLAY_NAME,
        description=f"{tx['provider_code']} - {tx['account_number']}",
        meta={
            "transaction_id": tx["id"],
            "provider": tx["provider_code"],
            "channel": "whatsapp",
            "user_id": tx["user_id"],
            "utility_amount_mwk": int(tx["amount"]),
        },
    )
    if not result.get("success"):
        return [OutgoingMessage(
            text=result.get("message") or "Could not open a payment link. Try Airtel Money or type *menu*."
        )]
    payment_url = result["payment_url"]
    await db.transactions.update_one(
        {"id": tx["id"]},
        {"$set": {"payment_url": payment_url, "payment_method": "paychangu_checkout"}},
    )
    session["state"] = STATE_IDLE
    await _save_session(session)
    total = tx["total"]
    return [OutgoingMessage(
        text=(
            f"Open this secure link and pay MWK {total:,.0f}. "
            "Your token or receipt will come back in this chat.\n\n"
            f"{payment_url}"
        ),
        preview_url=True,
    )]


async def _start_direct_charge(session: dict, mobile: str) -> list[OutgoingMessage]:
    if DEMO_MODE or not is_paychangu_configured():
        session["state"] = STATE_IDLE
        await _save_session(session)
        return [_payments_offline_message()]
    if len(mobile) != 10 or not mobile.startswith("0"):
        return [OutgoingMessage(text="Enter a valid mobile money number, e.g. 0991234567")]

    operators_result = await get_mobile_money_operators()
    operators = operators_result.get("operators") or []
    wanted = (session.get("momo_operator") or "airtel").lower()
    operator_ref_id = ""
    for op in operators:
        if wanted in (op.get("short_code") or "").lower() or wanted in (op.get("name") or "").lower():
            operator_ref_id = op.get("ref_id") or ""
            break
    if not operator_ref_id:
        return [OutgoingMessage(
            text=operators_result.get("message")
            or "Mobile money is unavailable right now. Try the pay link instead.",
            buttons=[("pay:link", "Pay link"), ("cmd:cancel", "Cancel")],
        )]

    tx = await _create_pending_transaction(session)
    user = await db.users.find_one({"id": session["user_id"]}, {"_id": 0})
    plain_user = decrypt_user_for_api(user) or {}
    name_parts = (plain_user.get("full_name") or "Customer").split()
    result = await initiate_direct_charge(
        mobile=mobile,
        operator_ref_id=operator_ref_id,
        amount=int(tx["total"]),
        charge_id=tx["reference"],
        email=plain_user.get("email") or BUSINESS_EMAIL,
        first_name=name_parts[0],
        last_name=name_parts[-1] if len(name_parts) > 1 else None,
    )
    if not result.get("success"):
        return [OutgoingMessage(
            text=result.get("message") or "Could not start mobile money. Try the pay link.",
            buttons=[("pay:link", "Pay link"), ("cmd:cancel", "Cancel")],
        )]
    await db.transactions.update_one(
        {"id": tx["id"]},
        {
            "$set": {
                "payment_method": "mobile_money_direct",
                "momo_mobile": encrypt_value(mobile),
                "momo_operator": wanted,
                "direct_charge_initiated_at": _iso(),
            }
        },
    )
    session["state"] = STATE_IDLE
    await _save_session(session)
    return [OutgoingMessage(
        text=(
            f"Approve the MWK {tx['total']:,.0f} prompt on {mobile}. "
            "When it goes through, your token or receipt arrives in this chat. "
            "Type *menu* if you need to start over."
        )
    )]


async def _history_message(user_id: str) -> OutgoingMessage:
    rows = await db.transactions.find(
        {"user_id": user_id},
        {"_id": 0},
    ).sort("created_at", -1).to_list(HISTORY_LIMIT)
    if not rows:
        return OutgoingMessage(text="No bills paid from this number yet. Type *menu* to start.")
    lines = ["Recent bills:"]
    for raw in rows:
        tx = decrypt_transaction_for_api(raw)
        status = tx.get("status") or "pending"
        try:
            amt = f"MWK {float(tx.get('amount') or 0):,.0f}"
        except (TypeError, ValueError):
            amt = ""
        lines.append(f"• {tx.get('provider_code')} {amt} — {status}")
    lines.append("\nType *token* for your latest electricity token. Type *menu* to pay.")
    return OutgoingMessage(text="\n".join(lines))


async def _last_token_message(user_id: str) -> OutgoingMessage:
    rows = await db.transactions.find(
        {"user_id": user_id, "status": "success"},
        {"_id": 0},
    ).sort("completed_at", -1).to_list(10)
    for raw in rows:
        tx = decrypt_transaction_for_api(raw)
        token = tx.get("token")
        if token:
            return OutgoingMessage(
                text=(
                    f"Latest {tx.get('provider_code')} token:\n{token}\n\n"
                    "Type *menu* to pay another bill."
                )
            )
    return OutgoingMessage(text="No electricity token on file yet. Type *menu* to buy units.")
