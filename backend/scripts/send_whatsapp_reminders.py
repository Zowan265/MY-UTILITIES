#!/usr/bin/env python3
"""
Send WhatsApp payment reminders for pending checkouts.

Usage (from backend/):
  python3 scripts/send_whatsapp_reminders.py
  python3 scripts/send_whatsapp_reminders.py --min-age 5
"""
import argparse
import asyncio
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
    print("Activate backend venv: source .venv/bin/activate", file=sys.stderr)
    raise SystemExit(1)

load_dotenv(ROOT / ".env")


async def main() -> int:
    parser = argparse.ArgumentParser(description="Send WhatsApp payment reminders")
    parser.add_argument(
        "--min-age",
        type=int,
        default=1,
        help="Only remind transactions at least N minutes old (default: 1)",
    )
    args = parser.parse_args()

    from services.whatsapp_service import remind_pending_whatsapp_payments

    sent = await remind_pending_whatsapp_payments(max_age_minutes=args.min_age)
    print(f"Sent {sent} WhatsApp payment reminder(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
