#!/usr/bin/env python3
"""
Configure Google OAuth for SmartPay Utilities.

Usage:
  python3 scripts/setup-oauth.py --guide          # Print origins + console links
  python3 scripts/setup-oauth.py --open-consoles  # Open Google developer console
  python3 scripts/setup-oauth.py --interactive    # Prompt for credentials and write .env files

Non-interactive:
  GOOGLE_CLIENT_ID=... python3 scripts/setup-oauth.py --apply
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BACKEND_ENV = ROOT / "backend" / ".env"
FRONTEND_ENV = ROOT / "frontend" / ".env"


def _read_env_value(path: Path, key: str, default: str = "") -> str:
    if not path.exists():
        return default
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith(f"{key}="):
            return line.split("=", 1)[1].strip()
    return default


def site_urls() -> dict[str, str]:
    frontend = _read_env_value(BACKEND_ENV, "FRONTEND_URL", "https://utilities.mw").rstrip("/")
    local_web = "http://localhost:3000"
    return {
        "production": frontend,
        "local_web": local_web,
    }


CONSOLE_LINKS = {
    "Google Cloud OAuth": "https://console.cloud.google.com/apis/credentials",
}


def print_guide() -> None:
    urls = site_urls()
    print("\n=== Google OAuth (Web client) ===\n")
    print("Authorized JavaScript origins:")
    print(f"  - {urls['production']}")
    if "www." not in urls["production"]:
        print(f"  - {urls['production'].replace('https://', 'https://www.')}")
    print(f"  - {urls['local_web']}")
    print("\nAuthorized redirect URIs: leave empty (GIS button + ID token flow)")
    print("\nProduction env (Render / hosting):")
    print("  GOOGLE_CLIENT_ID=<web client id>")
    print("  REACT_APP_GOOGLE_CLIENT_ID=<same value — baked into frontend at Docker build>")
    print("\nFlutter app:")
    print("  Android uses the web client as serverClientId (from /api/auth/oauth/status).")
    print("  Register package com.example.smartpay and the app SHA-1 on this Google project.")
    print("  iPhone needs a separate iOS OAuth client:")
    print("  GOOGLE_IOS_CLIENT_ID=<ios client id>   # public; returned by /auth/oauth/status")
    print("  Add reversed client id com.googleusercontent.apps.<prefix> as a URL scheme")
    print("  in flutter/ios/Runner/Info.plist (required for the native redirect).")
    print("\n=== Developer console ===\n")
    for name, link in CONSOLE_LINKS.items():
        print(f"  {name}: {link}")
    print()


def open_consoles() -> None:
    for link in CONSOLE_LINKS.values():
        try:
            if sys.platform == "darwin":
                subprocess.run(["open", link], check=False)
            elif sys.platform.startswith("linux"):
                subprocess.run(["xdg-open", link], check=False)
            else:
                print(f"Open manually: {link}")
        except Exception as exc:
            print(f"Could not open {link}: {exc}")


def _upsert_env(path: Path, updates: dict[str, str]) -> None:
    lines: list[str] = []
    seen: set[str] = set()
    if path.exists():
        lines = path.read_text(encoding="utf-8").splitlines()

    new_lines: list[str] = []
    for line in lines:
        matched = False
        for key, value in updates.items():
            if line.startswith(f"{key}="):
                new_lines.append(f"{key}={value}")
                seen.add(key)
                matched = True
                break
        if not matched:
            new_lines.append(line)

    missing = [k for k in updates if k not in seen]
    if missing:
        if new_lines and new_lines[-1].strip():
            new_lines.append("")
        new_lines.append("# --- OAuth (Google sign-in) ---")
        for key in missing:
            new_lines.append(f"{key}={updates[key]}")

    path.write_text("\n".join(new_lines) + "\n", encoding="utf-8")
    print(f"Updated {path}")


def _strip_legacy_oauth_keys(path: Path) -> None:
    legacy = {
        "FACEBOOK_APP_ID",
        "FACEBOOK_APP_SECRET",
        "YAHOO_CLIENT_ID",
        "YAHOO_CLIENT_SECRET",
        "REACT_APP_FACEBOOK_APP_ID",
        "REACT_APP_YAHOO_OAUTH_ENABLED",
    }
    if not path.exists():
        return
    lines = [
        line for line in path.read_text(encoding="utf-8").splitlines()
        if not any(line.startswith(f"{key}=") for key in legacy)
    ]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def collect_credentials(interactive: bool) -> dict[str, str]:
    key = "GOOGLE_CLIENT_ID"
    env_val = os.environ.get(key, "").strip()
    if env_val:
        return {key: env_val}
    if not interactive:
        return {}
    val = input(f"{key} (leave blank to skip): ").strip()
    return {key: val} if val else {}


def apply_credentials(creds: dict[str, str]) -> None:
    if not creds.get("GOOGLE_CLIENT_ID"):
        print("No GOOGLE_CLIENT_ID provided. Run with --interactive or set env var.")
        return

    _upsert_env(BACKEND_ENV, {"GOOGLE_CLIENT_ID": creds["GOOGLE_CLIENT_ID"]})
    _upsert_env(FRONTEND_ENV, {"REACT_APP_GOOGLE_CLIENT_ID": creds["GOOGLE_CLIENT_ID"]})
    _strip_legacy_oauth_keys(BACKEND_ENV)
    _strip_legacy_oauth_keys(FRONTEND_ENV)

    print("\nEnabled providers:")
    print("  Google: yes")
    print("\nRestart backend and frontend dev servers to pick up changes.")
    print("Production: set GOOGLE_CLIENT_ID + REACT_APP_GOOGLE_CLIENT_ID on Render, then redeploy.")


def main() -> int:
    parser = argparse.ArgumentParser(description="Google OAuth setup for SmartPay Utilities")
    parser.add_argument("--guide", action="store_true", help="Print JavaScript origins and console URL")
    parser.add_argument("--open-consoles", action="store_true", help="Open Google Cloud console")
    parser.add_argument("--interactive", action="store_true", help="Prompt for credentials")
    parser.add_argument("--apply", action="store_true", help="Write credentials from env or prompts")
    args = parser.parse_args()

    if not any([args.guide, args.open_consoles, args.interactive, args.apply]):
        args.guide = True
        args.open_consoles = True

    if args.guide:
        print_guide()

    if args.open_consoles:
        open_consoles()

    if args.interactive or args.apply:
        creds = collect_credentials(interactive=args.interactive)
        apply_credentials(creds)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
