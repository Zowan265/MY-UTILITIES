"""
OAuth identity verification and user provisioning (Google).
"""
from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

from fastapi import HTTPException
from google.auth.transport import requests as google_requests
from google.oauth2 import id_token as google_id_token

from utils.config import GOOGLE_CLIENT_ID, GOOGLE_IOS_CLIENT_ID
from utils.database import db
from utils.user_crypto import (
    decrypt_user_for_api,
    find_user_by_identifier,
    prepare_user_for_storage,
)

logger = logging.getLogger(__name__)

_GOOGLE_ISSUERS = {"accounts.google.com", "https://accounts.google.com"}


def oauth_status() -> dict[str, Any]:
    enabled = bool(GOOGLE_CLIENT_ID)
    payload: dict[str, Any] = {"google": enabled}
    if enabled:
        payload["google_client_id"] = GOOGLE_CLIENT_ID
    if GOOGLE_IOS_CLIENT_ID:
        payload["google_ios_client_id"] = GOOGLE_IOS_CLIENT_ID
    return payload


def verify_google_id_token(token: str) -> dict[str, Any]:
    if not GOOGLE_CLIENT_ID:
        raise HTTPException(status_code=503, detail="Google sign-in is not configured on the server")
    try:
        payload = google_id_token.verify_oauth2_token(
            token, google_requests.Request(), GOOGLE_CLIENT_ID
        )
    except ValueError as exc:
        logger.warning("Google token verification failed: %s", exc)
        raise HTTPException(status_code=401, detail="Invalid or expired Google sign-in token") from exc

    if payload.get("iss") not in _GOOGLE_ISSUERS:
        raise HTTPException(status_code=401, detail="Invalid Google token issuer")
    if not payload.get("email"):
        raise HTTPException(status_code=400, detail="Google account must share an email address")
    if payload.get("email_verified") is False:
        raise HTTPException(status_code=400, detail="Google email is not verified")
    return payload


async def _find_oauth_user(provider: str, subject_id: str) -> Optional[dict]:
    return await db.users.find_one(
        {"oauth_provider": provider, "oauth_subject_id": subject_id},
        {"_id": 0},
    )


def _needs_pin_setup(user: dict) -> bool:
    return not bool(user.get("pin_hash"))


async def find_or_create_oauth_user(
    provider: str,
    subject_id: str,
    email: Optional[str],
    full_name: str,
) -> tuple[dict, bool]:
    """
    Resolve an OAuth identity to a user document.
    Returns (user_doc, created).
    """
    existing = await _find_oauth_user(provider, subject_id)
    if existing:
        return existing, False

    normalized_email = email.strip().lower() if email else None
    if normalized_email:
        by_email = await find_user_by_identifier("email", normalized_email)
        if by_email:
            other_provider = by_email.get("oauth_provider")
            other_subject = by_email.get("oauth_subject_id")
            if other_provider and other_subject and (
                other_provider != provider or other_subject != subject_id
            ):
                raise HTTPException(
                    status_code=409,
                    detail="This email is linked to a different sign-in method. Log in with your PIN instead.",
                )
            await db.users.update_one(
                {"id": by_email["id"]},
                {
                    "$set": {
                        "oauth_provider": provider,
                        "oauth_subject_id": subject_id,
                        "is_verified": True,
                        "updated_at": datetime.now(timezone.utc).isoformat(),
                    }
                },
            )
            linked = await db.users.find_one({"id": by_email["id"]}, {"_id": 0})
            return linked, False

    now = datetime.now(timezone.utc).isoformat()
    user = {
        "id": str(uuid.uuid4()),
        "email": normalized_email,
        "phone": None,
        "full_name": full_name.strip() or "User",
        "pin_hash": None,
        "is_verified": True,
        "is_admin": False,
        "oauth_provider": provider,
        "oauth_subject_id": subject_id,
        "created_at": now,
        "updated_at": now,
    }
    stored = prepare_user_for_storage(user)
    await db.users.insert_one(stored)
    stored.pop("_id", None)
    return stored, True


def user_api_payload(user: dict) -> dict:
    plain = decrypt_user_for_api(user) or {}
    payload = {k: v for k, v in plain.items() if k != "pin_hash"}
    payload["needs_pin_setup"] = _needs_pin_setup(user)
    payload["auth_provider"] = user.get("oauth_provider")
    return payload
