#!/usr/bin/env python3
"""Print integration readiness for utilities.mw (run from repo root)."""
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
os.chdir(Path(__file__).resolve().parents[1] / "backend")

from dotenv import load_dotenv
load_dotenv(".env")
load_dotenv("../.env")

from utils.config import integration_status, validate_production_config, IS_PRODUCTION

print("=== utilities.mw integration check ===\n")
for k, v in integration_status().items():
    icon = "OK" if v is True else ("—" if v is False else v)
    print(f"  {k}: {icon}")

print("\nNotes:")
status = integration_status()
if not status["paychangu"]:
    print("  • Add PAYCHANGU_SECRET_KEY to .env before live payments")
if not status["smtp"]:
    print("  • Add SMTP_USER + SMTP_PASSWORD for OTP emails")
if IS_PRODUCTION:
    try:
        validate_production_config()
        print("\nProduction config: PASS")
    except SystemExit:
        print("\nProduction config: FAIL (see errors above)")
