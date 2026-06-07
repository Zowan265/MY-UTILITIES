#!/usr/bin/env python3
"""
Probe PayChangu /bills/validate for ESCOM and print raw + parsed fields.
Usage:
  cd backend && .venv/bin/python scripts/probe_paychangu_validate.py [meter_number]
"""
import asyncio
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from dotenv import load_dotenv

load_dotenv(ROOT / ".env")

from services.paychangu_service import parse_validate_meter_status, validate_bill
from services.meter_live_provider import fetch_live_meter_status
from utils.config import DEMO_MODE, is_paychangu_configured


async def main():
    meter = (sys.argv[1] if len(sys.argv) > 1 else "54321012345").strip()
    print(f"DEMO_MODE={DEMO_MODE} paychangu_configured={is_paychangu_configured()}")
    print(f"Probing ESCOM meter: {meter}\n")

    raw = await validate_bill("escom", meter, amount=1000)
    print("=== validate_bill() response ===")
    print(json.dumps(raw, indent=2, default=str))

    status_input = {
        "valid": raw.get("valid"),
        "message": raw.get("message"),
        "data": raw.get("data") or {},
        "customer_name": raw.get("customer_name"),
    }
    parsed = parse_validate_meter_status(status_input)
    print("\n=== parse_validate_meter_status() ===")
    print(json.dumps(parsed, indent=2, default=str))

    live = await fetch_live_meter_status("ESCOM", meter)
    print("\n=== fetch_live_meter_status() ===")
    # Omit large raw blob in summary
    summary = {k: v for k, v in live.items() if k != "raw"}
    print(json.dumps(summary, indent=2, default=str))
    if live.get("raw"):
        print("\n=== live.raw (truncated) ===")
        print(json.dumps(live["raw"], indent=2, default=str)[:4000])


if __name__ == "__main__":
    asyncio.run(main())
