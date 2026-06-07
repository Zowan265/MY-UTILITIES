"""Security hardening unit tests."""
import pytest
from pydantic import ValidationError

from utils.sanitize import (
    sanitize_email,
    sanitize_identifier,
    sanitize_name,
    sanitize_otp,
    sanitize_pin,
    sanitize_reference,
    sanitize_text,
)
from utils.rbac import PlatformRole, require_role, require_same_user
from fastapi import HTTPException
from models.schemas import LoginRequest, ResetPINRequest, RegisterRequest


class TestSanitize:
    def test_sanitize_text_strips_control_chars(self):
        assert sanitize_text("hello\x00world") == "helloworld"

    def test_sanitize_name_rejects_short(self):
        with pytest.raises(ValueError):
            sanitize_name("A")

    def test_sanitize_email_valid(self):
        assert sanitize_email("User@Example.com") == "user@example.com"

    def test_sanitize_pin_valid(self):
        assert sanitize_pin("1234") == "1234"

    def test_sanitize_pin_invalid(self):
        with pytest.raises(ValueError):
            sanitize_pin("12ab")

    def test_sanitize_otp(self):
        assert sanitize_otp("123456") == "123456"

    def test_sanitize_reference(self):
        assert sanitize_reference("TX-abc_123") == "TX-abc_123"


class TestSchemas:
    def test_login_request_sanitizes(self):
        req = LoginRequest(identifier="0991234567", pin="1234")
        assert req.pin == "1234"

    def test_register_request_rejects_bad_name(self):
        with pytest.raises(ValidationError):
            RegisterRequest(email="a@b.com", full_name="<script>", pin="1234")

    def test_reset_pin_validates_otp(self):
        with pytest.raises(ValidationError):
            ResetPINRequest(identifier="a@b.com", code="abc", new_pin="1234")


class TestRBAC:
    def test_require_same_user_allows_owner(self):
        require_same_user({"id": "u1", "is_admin": False}, "u1")

    def test_require_same_user_blocks_other_user(self):
        with pytest.raises(HTTPException) as exc:
            require_same_user({"id": "u1", "is_admin": False}, "u2")
        assert exc.value.status_code == 403

    def test_require_same_user_allows_admin(self):
        require_same_user({"id": "admin", "is_admin": True}, "u2")

    def test_require_role_admin(self):
        user = require_role({"id": "a", "is_admin": True}, PlatformRole.ADMIN)
        assert user["id"] == "a"

    def test_require_role_denies_user(self):
        with pytest.raises(HTTPException) as exc:
            require_role({"id": "u", "is_admin": False}, PlatformRole.ADMIN)
        assert exc.value.status_code == 403
