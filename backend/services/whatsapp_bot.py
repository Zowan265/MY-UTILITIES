"""
WhatsApp conversational bot for utility payments and token purchases.
"""
import logging
import re
import uuid
from datetime import datetime, timezone, timedelta
from typing import Optional

import httpx

from models.schemas import Transaction
from services.paychangu_service import validate_bill, provider_to_biller
from services.whatsapp_service import normalize_whatsapp_address
from utils.config import (
    BACKEND_URL,
    BUSINESS_EMAIL,
    DEMO_MODE,
    FRONTEND_URL,
    PAYCHANGU_BASE_URL,
    PAYCHANGU_SECRET_KEY,
    PAYMENT_TIMEOUT_MINUTES,
    SITE_DISPLAY_NAME,
    WHATSAPP_PIN_MAX_ATTEMPTS,
    WHATSAPP_PIN_REQUIRED,
    is_paychangu_configured,
    is_twilio_configured,
)
from utils.database import db
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.field_encryption import decrypt_value
from utils.pin import verify_pin
from utils.transaction_crypto import prepare_transaction_for_storage
from utils.user_crypto import decrypt_user_for_api, find_user_by_identifier
from services.emergency_credit_service import compute_checkout_with_credit

logger = logging.getLogger(__name__)

QUICK_PAY_PATTERN = re.compile(
    r"^PAY\s+([A-Za-z0-9]+)\s+(\S+)\s+(\d+(?:\.\d+)?)$",
    re.IGNORECASE,
)
STATUS_PATTERN = re.compile(r"^STATUS(?:\s+(\S+))?$", re.IGNORECASE)
PIN_PATTERN = re.compile(r"^\d{4,6}$")


def main_menu() -> str:
    return (
        f"*{SITE_DISPLAY_NAME} — WhatsApp*\n\n"
        "Buy tokens or pay utilities from this chat.\n\n"
        "Reply with a number:\n"
        "1 — ESCOM electricity token\n"
        "2 — Water bill (LWB / BWB / NRWB)\n"
        "3 — TV subscription (DStv / GOtv / StarTimes)\n"
        "4 — Check payment status\n"
        "5 — Help\n\n"
        "Quick pay:\n"
        "PAY ESCOM 1234567890 5000\n"
        "(PAY <provider> <meter/account> <amount MWK>)"
    )


def help_text() -> str:
    return (
        f"*{SITE_DISPLAY_NAME} help*\n\n"
        "• Register at "
        f"{FRONTEND_URL} with the same phone number as your WhatsApp account.\n"
        "• Reply MENU anytime to see options.\n"
        "• Quick pay: PAY ESCOM 1234567890 5000\n"
        "• Check status: STATUS or STATUS ABCD1234\n"
        "• Your account PIN is required before any payment.\n"
        "• Payments use PayChangu (Airtel Money / TNM Mpamba / bank).\n"
        "• A 4% platform fee applies to all payments."
    )


def water_menu() -> str:
    return (
        "Choose your water board:\n"
        "1 — Lilongwe (LWB)\n"
        "2 — Blantyre (BWB)\n"
        "3 — Northern Region (NRWB)\n\n"
        "Reply MENU to go back."
    )


def tv_menu() -> str:
    return (
        "Choose your TV provider:\n"
        "1 — DStv\n"
        "2 — GOtv\n"
        "3 — StarTimes\n\n"
        "Reply MENU to go back."
    )


async def _get_session(phone: str) -> dict:
    session = await db.whatsapp_sessions.find_one({"phone": phone}, {"_id": 0})
    if session:
        return session
    session = {
        "phone": phone,
        "state": "idle",
        "provider_code": None,
        "account_number": None,
        "amount": None,
        "customer_name": None,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.whatsapp_sessions.insert_one({**session, "id": str(uuid.uuid4())})
    return session


async def _save_session(session: dict) -> None:
    session["updated_at"] = datetime.now(timezone.utc).isoformat()
    await db.whatsapp_sessions.update_one(
        {"phone": session["phone"]},
        {"$set": {k: v for k, v in session.items() if k != "id"}},
        upsert=True,
    )


async def _reset_session(phone: str) -> dict:
    session = {
        "phone": phone,
        "state": "idle",
        "provider_code": None,
        "account_number": None,
        "amount": None,
        "customer_name": None,
        "pin_attempts": 0,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.whatsapp_sessions.update_one(
        {"phone": phone},
        {"$set": session},
        upsert=True,
    )
    return session


async def _resolve_user(phone: str) -> Optional[dict]:
    user = await find_user_by_identifier("phone", phone)
    if not user:
        return None
    return decrypt_user_for_api(user)


async def _get_user_with_pin(phone: str) -> Optional[dict]:
    """Return user document including pin_hash for PIN verification."""
    return await find_user_by_identifier("phone", phone)


def _pin_prompt() -> str:
    return (
        "Enter your 4–6 digit account PIN to authorize this payment.\n"
        "Reply MENU to cancel."
    )


async def _arm_payment_with_pin(session: dict) -> str:
    session["state"] = "await_pin"
    session["pin_attempts"] = 0
    await _save_session(session)
    return _pin_prompt()


async def _verify_pin_and_pay(session: dict, pin: str) -> str:
    user = await _get_user_with_pin(session["phone"])
    if not user:
        await _reset_session(session["phone"])
        return f"No account linked to {session['phone']}. Register at {FRONTEND_URL} first."

    if not PIN_PATTERN.match(pin):
        return "PIN must be 4–6 digits. Try again or reply MENU to cancel."

    if not user.get("pin_hash"):
        await _reset_session(session["phone"])
        return "PIN not set on your account. Reset your PIN in the app, then try again."

    if not verify_pin(pin, user.get("pin_hash", "")):
        attempts = int(session.get("pin_attempts") or 0) + 1
        session["pin_attempts"] = attempts
        if attempts >= WHATSAPP_PIN_MAX_ATTEMPTS:
            await _reset_session(session["phone"])
            return (
                f"Too many incorrect PIN attempts ({WHATSAPP_PIN_MAX_ATTEMPTS}). "
                "Payment cancelled. Reply MENU to start again."
            )
        await _save_session(session)
        remaining = WHATSAPP_PIN_MAX_ATTEMPTS - attempts
        return f"Incorrect PIN. {remaining} attempt(s) left.\n\n{_pin_prompt()}"

    decrypted_user = decrypt_user_for_api(user) or user
    return await _confirm_and_pay(session, decrypted_user)


async def _get_provider(code: str) -> Optional[dict]:
    return await db.providers.find_one(
        {"code": code.upper(), "is_active": {"$ne": False}},
        {"_id": 0},
    )


def _parse_amount(text: str) -> Optional[float]:
    cleaned = text.strip().replace(",", "").replace("MWK", "").replace("mk", "")
    try:
        amount = float(cleaned)
    except ValueError:
        return None
    if amount <= 0:
        return None
    return amount


def _paychangu_return_urls(reference: str) -> tuple[str, str]:
    backend_url = BACKEND_URL.rstrip("/")
    pay_return = f"{backend_url}/api/payment/return?tx_ref={reference}"
    pay_cancel = f"{backend_url}/api/payment/return?tx_ref={reference}&status=cancelled"
    return pay_return, pay_cancel


async def _initiate_paychangu(tx: dict, user: dict) -> tuple[bool, str]:
    if DEMO_MODE:
        return False, "Demo mode is on — real payments are disabled."
    if not is_paychangu_configured():
        return False, "Payment service is not configured yet. Please try again later."

    provider = await _get_provider(tx["provider_code"])
    provider_name = provider["name"] if provider else tx["provider_code"]
    description = f"{provider_name} - {decrypt_value(tx.get('account_number', ''))}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {decrypt_value(tx.get('account_number', ''))}"

    pay_return, pay_cancel = _paychangu_return_urls(tx["reference"])
    charge_total = int(tx.get("total") or calculate_total_with_fee(tx["amount"]))
    credit_repayment = int(tx.get("credit_repayment") or 0)
    utility_amount = int(tx["amount"])
    account_plain = decrypt_value(tx.get("account_number", ""))

    payload = {
        "amount": str(charge_total),
        "currency": "MWK",
        "email": user.get("email") or BUSINESS_EMAIL,
        "first_name": (user.get("full_name") or "Customer").split()[0],
        "last_name": (user.get("full_name") or "Customer").split()[-1],
        "callback_url": pay_return,
        "return_url": pay_cancel,
        "tx_ref": tx["reference"],
        "customization": {
            "title": SITE_DISPLAY_NAME,
            "description": description,
        },
        "meta": {
            "transaction_id": tx["id"],
            "provider": tx["provider_code"],
            "account_number": account_plain,
            "user_id": user["id"],
            "channel": "whatsapp",
            "utility_amount_mwk": utility_amount,
            "credit_repayment_mwk": credit_repayment,
            "credit_id": tx.get("credit_id"),
            "platform_fee_mwk": int(
                tx.get("fee") or calculate_platform_fee(tx.get("charge_base") or tx["amount"])
            ),
            "total_charged_mwk": charge_total,
        },
    }

    try:
        async with httpx.AsyncClient() as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/payment",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json",
                },
                timeout=30.0,
            )
        if response.status_code not in (200, 201):
            logger.error("PayChangu WhatsApp payment error: %s", response.text)
            return False, "Could not start payment. Please try again."

        data = response.json()
        payment_url = (
            data.get("data", {}).get("checkout_url")
            or data.get("data", {}).get("link")
            or data.get("link")
        )
        if not payment_url:
            return False, "Payment link was not returned. Please try again."

        await db.transactions.update_one(
            {"id": tx["id"]},
            {"$set": {"payment_url": payment_url}},
        )
        return True, payment_url
    except httpx.HTTPError as exc:
        logger.error("PayChangu request failed for WhatsApp tx %s: %s", tx.get("reference"), exc)
        return False, "Payment service is unavailable. Please try again later."


async def _create_whatsapp_transaction(
    user: dict,
    phone: str,
    provider_code: str,
    account_number: str,
    amount: float,
    customer_name: Optional[str] = None,
) -> tuple[Optional[dict], str]:
    provider = await _get_provider(provider_code)
    if not provider:
        return None, f"Unknown provider {provider_code}. Reply MENU for options."

    min_amount = provider.get("min_amount", 500)
    max_amount = provider.get("max_amount", 500000)
    if amount < min_amount or amount > max_amount:
        return None, (
            f"Amount must be between MWK {min_amount:,.0f} and MWK {max_amount:,.0f} "
            f"for {provider_code}."
        )

    expires_at = None
    if provider.get("type") == "tv":
        expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()

    payment_expires_at = (
        datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)
    ).isoformat()

    transaction = Transaction(
        user_id=user["id"],
        provider_code=provider_code.upper(),
        account_number=account_number.strip(),
        amount=amount,
        customer_name=customer_name,
        expires_at=expires_at,
    )
    tx_dict = transaction.model_dump()
    checkout = await compute_checkout_with_credit(user["id"], amount)
    tx_dict["fee"] = checkout["fee"]
    tx_dict["total"] = checkout["total"]
    tx_dict["credit_repayment"] = checkout["credit_repayment"]
    tx_dict["credit_id"] = checkout["credit_id"]
    tx_dict["charge_base"] = checkout["charge_base"]
    tx_dict["payment_expires_at"] = payment_expires_at
    tx_dict["channel"] = "whatsapp"
    tx_dict["whatsapp_phone"] = phone

    stored = prepare_transaction_for_storage(tx_dict)
    await db.transactions.insert_one(stored)

    ok, result = await _initiate_paychangu(stored, user)
    if not ok:
        await db.transactions.update_one({"id": stored["id"]}, {"$set": {"status": "failed"}})
        return None, result

    fee = checkout["fee"]
    total = checkout["total"]
    return stored, (
        f"*{provider['name']} — MWK {amount:,.0f}*\n"
        f"Account: {account_number}\n"
        f"Fee (4%): MWK {fee:,.0f}\n"
        f"Total: MWK {total:,.0f}\n"
        f"Reference: {stored['reference']}\n\n"
        f"Pay here:\n{result}\n\n"
        f"Complete payment within {PAYMENT_TIMEOUT_MINUTES} minutes. "
        f"We will send your token here when payment succeeds."
    )


async def _handle_status(phone: str, reference: Optional[str]) -> str:
    user = await _resolve_user(phone)
    if not user:
        return (
            f"No account found for {phone}. Register at {FRONTEND_URL} first, "
            "then reply MENU."
        )

    query = {"user_id": user["id"], "channel": "whatsapp"}
    if reference:
        query["reference"] = reference.upper()
        tx = await db.transactions.find_one(query, {"_id": 0})
        if not tx:
            return f"No WhatsApp payment found for reference {reference.upper()}."
        txs = [tx]
    else:
        txs = await db.transactions.find(query, {"_id": 0}).sort("created_at", -1).to_list(3)

    if not txs:
        return "No recent WhatsApp payments found. Reply MENU to start a payment."

    lines = ["*Recent payments*"]
    for tx in txs:
        status = tx.get("status", "pending")
        amount = tx.get("amount", 0)
        ref = tx.get("reference", "")
        line = f"\n{tx.get('provider_code')} MWK {amount:,.0f} — {status.upper()}\nRef: {ref}"
        if tx.get("token") and status == "success":
            line += f"\nToken: {tx['token']}"
        lines.append(line)
    lines.append("\nUse STATUS <reference> for one payment.")
    return "".join(lines)


async def _start_provider_flow(session: dict, provider_code: str) -> str:
    provider = await _get_provider(provider_code)
    if not provider:
        await _reset_session(session["phone"])
        return f"Provider {provider_code} is not available. Reply MENU."

    session["state"] = "await_account"
    session["provider_code"] = provider_code.upper()
    session["account_number"] = None
    session["amount"] = None
    session["customer_name"] = None
    await _save_session(session)
    label = provider.get("account_label") or "Account number"
    return (
        f"*{provider['name']}*\n\n"
        f"Send your {label}.\n"
        f"Min MWK {provider.get('min_amount', 500):,.0f} — "
        f"max MWK {provider.get('max_amount', 500000):,.0f}.\n\n"
        f"Reply MENU to cancel."
    )


async def _confirm_and_pay(session: dict, user: dict) -> str:
    provider_code = session.get("provider_code")
    account_number = session.get("account_number")
    amount = session.get("amount")
    if not provider_code or not account_number or not amount:
        await _reset_session(session["phone"])
        return "Session expired. Reply MENU to start again."

    tx, message = await _create_whatsapp_transaction(
        user=user,
        phone=session["phone"],
        provider_code=provider_code,
        account_number=account_number,
        amount=float(amount),
        customer_name=session.get("customer_name"),
    )
    await _reset_session(session["phone"])
    if not tx:
        return message
    return message


async def _process_quick_pay(phone: str, provider_code: str, account: str, amount: float) -> str:
    user = await _resolve_user(phone)
    if not user:
        return (
            f"No account linked to {phone}.\n"
            f"Register at {FRONTEND_URL} using this phone number, then try again."
        )

    provider = await _get_provider(provider_code)
    if not provider:
        return f"Unknown provider {provider_code}. Reply MENU for options."

    min_amount = provider.get("min_amount", 500)
    max_amount = provider.get("max_amount", 500000)
    if amount < min_amount or amount > max_amount:
        return (
            f"Amount must be between MWK {min_amount:,.0f} and MWK {max_amount:,.0f} "
            f"for {provider_code.upper()}."
        )

    checkout = await compute_checkout_with_credit(user["id"], amount)
    session = await _get_session(phone)
    session["provider_code"] = provider_code.upper()
    session["account_number"] = account
    session["amount"] = amount
    session["customer_name"] = None

    if WHATSAPP_PIN_REQUIRED:
        return (
            f"*{provider['name']} — MWK {amount:,.0f}*\n"
            f"Account: {account}\n"
            f"Fee: MWK {checkout['fee']:,.0f}\n"
            f"Total: MWK {checkout['total']:,.0f}\n\n"
            + await _arm_payment_with_pin(session)
        )

    _, message = await _create_whatsapp_transaction(
        user=user,
        phone=phone,
        provider_code=provider_code,
        account_number=account,
        amount=amount,
    )
    await _reset_session(phone)
    return message


async def handle_whatsapp_message(from_address: str, body: str) -> str:
    """Process an inbound WhatsApp message and return the reply text."""
    if not is_twilio_configured():
        return f"{SITE_DISPLAY_NAME} WhatsApp is not configured yet. Please use the app or website."

    phone = normalize_whatsapp_address(from_address)
    text = (body or "").strip()
    upper = text.upper()

    if not text or upper in {"MENU", "HI", "HELLO", "START", "0"}:
        await _reset_session(phone)
        return main_menu()

    if upper in {"HELP", "5"}:
        return help_text()

    if upper in {"4", "STATUS"} or STATUS_PATTERN.match(text):
        match = STATUS_PATTERN.match(text)
        reference = match.group(1) if match else None
        return await _handle_status(phone, reference)

    quick = QUICK_PAY_PATTERN.match(text)
    if quick:
        provider_code, account, amount_raw = quick.groups()
        amount = _parse_amount(amount_raw)
        if amount is None:
            return "Invalid amount. Example: PAY ESCOM 1234567890 5000"
        return await _process_quick_pay(phone, provider_code, account, amount)

    session = await _get_session(phone)
    state = session.get("state", "idle")

    if state == "idle":
        if text == "1":
            return await _start_provider_flow(session, "ESCOM")
        if text == "2":
            session["state"] = "await_water_provider"
            await _save_session(session)
            return water_menu()
        if text == "3":
            session["state"] = "await_tv_provider"
            await _save_session(session)
            return tv_menu()
        return (
            "I didn't understand that.\n\n"
            + main_menu()
        )

    user = await _resolve_user(phone)
    if not user:
        await _reset_session(phone)
        return (
            f"No account linked to {phone}.\n"
            f"Create an account at {FRONTEND_URL} with this phone number, "
            "then reply MENU to pay utilities."
        )

    if state == "await_water_provider":
        mapping = {"1": "LWB", "2": "BWB", "3": "NRWB"}
        if text not in mapping:
            return water_menu()
        return await _start_provider_flow(session, mapping[text])

    if state == "await_tv_provider":
        mapping = {"1": "DSTV", "2": "GOTV", "3": "STARTIMES"}
        if text not in mapping:
            return tv_menu()
        return await _start_provider_flow(session, mapping[text])

    if state == "await_account":
        account = text.replace(" ", "")
        if len(account) < 4:
            return "Please send a valid meter or account number."

        provider = await _get_provider(session["provider_code"])
        validation = await validate_bill(
            biller_id=provider_to_biller(session["provider_code"]),
            account_number=account,
        )
        customer_name = None
        if validation.get("success"):
            customer_name = validation.get("customer_name") or validation.get("account_name")

        session["account_number"] = account
        session["customer_name"] = customer_name
        session["state"] = "await_amount"
        await _save_session(session)

        name_line = f"\nAccount name: {customer_name}" if customer_name else ""
        return (
            f"Account: {account}{name_line}\n\n"
            f"Send the amount in MWK (e.g. 5000)."
        )

    if state == "await_amount":
        amount = _parse_amount(text)
        if amount is None:
            return "Send a valid amount in MWK, e.g. 5000."

        provider = await _get_provider(session["provider_code"])
        if provider:
            min_amount = provider.get("min_amount", 500)
            max_amount = provider.get("max_amount", 500000)
            if amount < min_amount or amount > max_amount:
                return (
                    f"Amount must be between MWK {min_amount:,.0f} and "
                    f"MWK {max_amount:,.0f}."
                )

        checkout = await compute_checkout_with_credit(user["id"], amount)
        session["amount"] = amount
        session["state"] = "await_confirm"
        await _save_session(session)

        return (
            f"Confirm payment?\n"
            f"Provider: {session['provider_code']}\n"
            f"Account: {session['account_number']}\n"
            f"Amount: MWK {amount:,.0f}\n"
            f"Fee: MWK {checkout['fee']:,.0f}\n"
            f"Total: MWK {checkout['total']:,.0f}\n\n"
            f"Reply YES to continue"
            f"{(' (PIN required)' if WHATSAPP_PIN_REQUIRED else '')} or NO to cancel."
        )

    if state == "await_confirm":
        if upper in {"YES", "Y", "CONFIRM", "OK"}:
            if WHATSAPP_PIN_REQUIRED:
                return await _arm_payment_with_pin(session)
            return await _confirm_and_pay(session, user)
        if upper in {"NO", "N", "CANCEL"}:
            await _reset_session(phone)
            return "Payment cancelled. Reply MENU for options."
        return "Reply YES to continue or NO to cancel."

    if state == "await_pin":
        if upper in {"MENU", "CANCEL", "NO"}:
            await _reset_session(phone)
            return "Payment cancelled. Reply MENU for options."
        return await _verify_pin_and_pay(session, text)

    await _reset_session(phone)
    return main_menu()
