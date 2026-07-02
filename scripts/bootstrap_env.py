#!/usr/bin/env python3
"""
Create or update repo-root .env with generated security credentials.

Does NOT overwrite existing secret values. Only fills empty / placeholder fields.

Usage:
  python3 scripts/bootstrap_env.py
"""
from __future__ import annotations

import base64
import os
import secrets
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ENV_FILE = ROOT / ".env"
TEMPLATE = ROOT / "deploy" / "utilities.mw.env.example"


PLACEHOLDERS = {
    "",
    "REPLACE_WITH_openssl_rand_hex_32",
    "change-me-before-production",
    "change-me-to-a-long-random-string",
}


def generate_credentials() -> dict[str, str]:
    """Run backend credential generator and parse output."""
    script = ROOT / "backend" / "scripts" / "generate_security_credentials.py"
    if not script.exists():
        raise SystemExit(f"Missing {script}")

    # Import inline to avoid subprocess parsing
    sys.path.insert(0, str(ROOT / "backend" / "scripts"))
    # Run as subprocess to keep output clean and use existing script
    proc = subprocess.run(
        [sys.executable, str(script)],
        capture_output=True,
        text=True,
        check=True,
    )
    out = proc.stdout
    creds: dict[str, str] = {}
    for line in out.splitlines():
        if line.startswith("FIELD_ENCRYPTION_KEY="):
            creds["FIELD_ENCRYPTION_KEY"] = line.split("=", 1)[1]
        elif line.startswith("LOOKUP_PEPPER="):
            creds["LOOKUP_PEPPER"] = line.split("=", 1)[1]
        elif line.startswith("JWT_SECRET="):
            creds["JWT_SECRET"] = line.split("=", 1)[1]
        elif line.startswith("APP_MASTER_PASSWORD_HASH="):
            creds["APP_MASTER_PASSWORD_HASH"] = line.split("=", 1)[1]

    # Extract passphrase for operator
    passphrase = None
    lines = out.splitlines()
    for i, line in enumerate(lines):
        if "32-WORD MASTER PASSPHRASE" in line and i + 1 < len(lines):
            passphrase = lines[i + 1].strip()
            break

    if passphrase:
        creds["_PASSPHRASE_NOTE"] = passphrase

    if len(creds) < 4:
        # Fallback generation
        creds.setdefault("FIELD_ENCRYPTION_KEY", base64.urlsafe_b64encode(os.urandom(32)).decode())
        creds.setdefault("LOOKUP_PEPPER", base64.urlsafe_b64encode(os.urandom(32)).decode())
        creds.setdefault("JWT_SECRET", secrets.token_hex(32))

    creds.setdefault("DB_BACKEND", "supabase")
    return creds


def read_env(path: Path) -> list[str]:
    if path.exists():
        return path.read_text(encoding="utf-8").splitlines()
    if TEMPLATE.exists():
        return TEMPLATE.read_text(encoding="utf-8").splitlines()
    raise SystemExit("No .env or deploy/utilities.mw.env.example found")


def upsert_key(lines: list[str], key: str, value: str) -> list[str]:
    prefix = f"{key}="
    for i, line in enumerate(lines):
        if line.startswith(prefix):
            current = line.split("=", 1)[1] if "=" in line else ""
            if current.strip() in PLACEHOLDERS:
                lines[i] = f"{key}={value}"
            return lines
    # Append if missing
    lines.append(f"{key}={value}")
    return lines


def main() -> None:
    creds = generate_credentials()
    lines = read_env(ENV_FILE)

    for key in ("DB_BACKEND", "JWT_SECRET", "FIELD_ENCRYPTION_KEY", "LOOKUP_PEPPER", "APP_MASTER_PASSWORD_HASH"):
        if key in creds and not key.startswith("_"):
            lines = upsert_key(lines, key, creds[key])

    # Ensure security keys exist in template
    if not any(l.startswith("FIELD_ENCRYPTION_KEY=") for l in lines):
        lines.append(f"FIELD_ENCRYPTION_KEY={creds['FIELD_ENCRYPTION_KEY']}")
    if not any(l.startswith("LOOKUP_PEPPER=") for l in lines):
        lines.append(f"LOOKUP_PEPPER={creds['LOOKUP_PEPPER']}")
    if not any(l.startswith("APP_MASTER_PASSWORD_HASH=") for l in lines):
        if "APP_MASTER_PASSWORD_HASH" in creds:
            lines.append(f"APP_MASTER_PASSWORD_HASH={creds['APP_MASTER_PASSWORD_HASH']}")
    if not any(l.startswith("APP_GUARD_ENABLED=") for l in lines):
        lines.append("APP_GUARD_ENABLED=true")

    ENV_FILE.write_text("\n".join(lines) + "\n", encoding="utf-8")
    os.chmod(ENV_FILE, 0o600)

    backend_env = ROOT / "backend" / ".env"
    backend_env.write_text("\n".join(lines) + "\n", encoding="utf-8")
    os.chmod(backend_env, 0o600)

    print(f"✓ Wrote {ENV_FILE}")
    print(f"✓ Wrote {backend_env}")
    print("  Filled: JWT_SECRET, FIELD_ENCRYPTION_KEY, LOOKUP_PEPPER, APP_MASTER_PASSWORD_HASH")
    if "_PASSPHRASE_NOTE" in creds:
        print()
        print("IMPORTANT — save this 32-word master passphrase offline (not in git):")
        print(creds["_PASSPHRASE_NOTE"])
    print()
    if not any(l.startswith("SUPABASE_DB_CONNECTION_STRING=") and l.split("=", 1)[1].strip() for l in lines):
        print("Still needed in .env:")
        print("  SUPABASE_DB_CONNECTION_STRING=postgresql://postgres:...@db.<ref>.supabase.co:5432/postgres?sslmode=require")
        print("  PAYCHANGU_* and SMTP_* for production payments/email")


if __name__ == "__main__":
    main()
