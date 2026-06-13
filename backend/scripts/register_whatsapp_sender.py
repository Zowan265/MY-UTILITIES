#!/usr/bin/env python3
"""
Register the Utilities MW WhatsApp Business sender with Twilio.

Usage (from backend/):
  source .venv/bin/activate
  python scripts/register_whatsapp_sender.py
  python scripts/register_whatsapp_sender.py --verify 123456 --sender-sid XE...

Requires TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN in .env
"""
import argparse
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

try:
    from dotenv import load_dotenv
except ImportError:
    venv_python = ROOT / ".venv" / "bin" / "python"
    if venv_python.is_file():
        os.execv(str(venv_python), [str(venv_python), *sys.argv])
    print(
        "Missing Python dependencies. From backend/, run:\n"
        "  python3 -m venv .venv && source .venv/bin/activate\n"
        "  pip install -r requirements.txt",
        file=sys.stderr,
    )
    raise SystemExit(1)

load_dotenv(ROOT / ".env")

from twilio.base.exceptions import TwilioRestException
from twilio.rest import Client

from utils.config import (
    TWILIO_ACCOUNT_SID,
    TWILIO_AUTH_TOKEN,
    TWILIO_WHATSAPP_FROM,
    TWILIO_WHATSAPP_WABA_ID,
)


def _senders_api(client: Client):
    """Twilio Python SDK 9.x uses messaging.v2.channels_senders (not channels.senders)."""
    return client.messaging.v2.channels_senders


def main() -> int:
    parser = argparse.ArgumentParser(description="Register WhatsApp Business sender on Twilio")
    parser.add_argument(
        "--verify",
        metavar="CODE",
        help="Submit SMS/voice OTP after initial registration",
    )
    parser.add_argument(
        "--sender-sid",
        help="Existing sender SID when submitting verification code",
    )
    parser.add_argument(
        "--waba-id",
        help="WhatsApp Business Account ID (required for first sender on account)",
    )
    args = parser.parse_args()

    if not TWILIO_ACCOUNT_SID or not TWILIO_AUTH_TOKEN:
        print(
            "Missing Twilio credentials in backend/.env\n\n"
            "1. Open https://console.twilio.com\n"
            "2. Copy Account SID and Auth Token from the dashboard\n"
            "3. Add to backend/.env:\n"
            "     TWILIO_ACCOUNT_SID=ACxxxxxxxx\n"
            "     TWILIO_AUTH_TOKEN=your_auth_token\n"
            "     WHATSAPP_BUSINESS_NUMBER=0994123079\n\n"
            "For sandbox testing first, also set:\n"
            "     TWILIO_WHATSAPP_SANDBOX=true\n"
            "See backend/docs/WHATSAPP_SETUP.md",
            file=sys.stderr,
        )
        return 1

    if not TWILIO_WHATSAPP_FROM:
        print("Set WHATSAPP_BUSINESS_NUMBER or TWILIO_WHATSAPP_FROM in backend/.env", file=sys.stderr)
        return 1

    client = Client(TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN)
    senders = _senders_api(client)
    Config = senders.MessagingV2ChannelsSenderConfiguration
    CreateReq = senders.MessagingV2ChannelsSenderRequestsCreate
    UpdateReq = senders.MessagingV2ChannelsSenderRequestsUpdate

    try:
        if args.verify:
            if not args.sender_sid:
                print("Pass --sender-sid from the initial registration step", file=sys.stderr)
                return 1
            update_req = UpdateReq(
                {
                    "configuration": Config({"verification_code": args.verify}),
                }
            )
            sender = senders(args.sender_sid).update(update_req)
            print(f"Sender {sender.sid} status: {sender.status}")
            return 0

        create_req = CreateReq(
            {
                "sender_id": TWILIO_WHATSAPP_FROM,
                "configuration": Config(
                    {
                        "verification_method": "sms",
                        **(
                            {"waba_id": args.waba_id or TWILIO_WHATSAPP_WABA_ID}
                            if (args.waba_id or TWILIO_WHATSAPP_WABA_ID)
                            else {}
                        ),
                    }
                ),
            }
        )
        sender = senders.create(create_req)
        print(f"Registration started for {TWILIO_WHATSAPP_FROM}")
        print(f"Sender SID: {sender.sid}")
        print(f"Status: {sender.status}")
        print(
            f"\nWhen you receive the OTP on {TWILIO_WHATSAPP_FROM}, run:\n"
            f"  python3 scripts/register_whatsapp_sender.py "
            f"--sender-sid {sender.sid} --verify <code>"
        )
        return 0
    except TwilioRestException as exc:
        print(f"Twilio error {exc.status}: {exc.msg}", file=sys.stderr)
        if exc.code:
            print(f"Error code: {exc.code}", file=sys.stderr)
        if exc.code == 63100:
            print(
                "\nWhatsApp Business Account ID (WABA) required.\n"
                "Twilio Console → Messaging → Senders → WhatsApp senders → "
                "copy the WABA ID, then either:\n"
                "  TWILIO_WHATSAPP_WABA_ID=your_waba_id   (in backend/.env)\n"
                "  python3 scripts/register_whatsapp_sender.py --waba-id your_waba_id\n"
                "\nOr register the sender in Twilio Console UI (easier for first setup).",
                file=sys.stderr,
            )
        elif exc.status == 403:
            print(
                "\nTrial accounts cannot register production WhatsApp senders.\n"
                "Upgrade at https://console.twilio.com/billing/upgrade or use sandbox:\n"
                "  TWILIO_WHATSAPP_SANDBOX=true",
                file=sys.stderr,
            )
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
