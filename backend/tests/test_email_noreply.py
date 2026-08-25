"""Unit tests for noreply outbound email behaviour."""
import importlib.util
import smtplib
import sys
import types
from email import message_from_string
from pathlib import Path
from unittest.mock import MagicMock, patch

import pytest

BACKEND = Path(__file__).resolve().parents[1]


def _load_email_service():
    """Load email_service without pulling in DB/motor via package __init__."""
    fake_config = types.ModuleType("utils.config")
    fake_config.SENDGRID_API_KEY = None
    fake_config.SMTP_HOST = "smtp.example.com"
    fake_config.SMTP_PORT = 587
    fake_config.SMTP_USER = "user"
    fake_config.SMTP_PASSWORD = "pass"
    fake_config.SENDER_EMAIL = "noreply@utilities.mw"
    fake_config.SENDER_NAME = "utilities.mw"
    fake_config.SITE_DISPLAY_NAME = "Utilities MW"
    fake_config.BUSINESS_EMAIL = "support@utilities.mw"
    fake_config.DEFAULT_SITE_URL = "https://utilities.mw"
    fake_config.OTP_TIMEOUT_MINUTES = 10
    fake_config.is_sendgrid_configured = lambda: False
    fake_config.is_smtp_configured = lambda: True
    fake_config.is_email_configured = lambda: True

    fake_utils = types.ModuleType("utils")
    fake_utils.config = fake_config

    sys.modules["utils"] = fake_utils
    sys.modules["utils.config"] = fake_config

    # Avoid a stale services package __init__ that imports DB-backed modules.
    sys.modules.pop("services", None)
    sys.modules.pop("services.email_service", None)

    spec = importlib.util.spec_from_file_location(
        "services.email_service",
        BACKEND / "services" / "email_service.py",
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules["services.email_service"] = module
    spec.loader.exec_module(module)
    return module


email_service = _load_email_service()


@pytest.fixture(autouse=True)
def _reset_channels(monkeypatch):
    monkeypatch.setattr(email_service, "is_email_configured", lambda: True)
    monkeypatch.setattr(email_service, "is_sendgrid_configured", lambda: False)
    monkeypatch.setattr(email_service, "is_smtp_configured", lambda: True)
    monkeypatch.setattr(email_service, "SENDER_EMAIL", "noreply@utilities.mw")
    monkeypatch.setattr(email_service, "SENDER_NAME", "utilities.mw")
    monkeypatch.setattr(email_service, "BUSINESS_EMAIL", "support@utilities.mw")
    monkeypatch.setattr(email_service, "SITE_DISPLAY_NAME", "Utilities MW")
    monkeypatch.setattr(email_service, "DEFAULT_SITE_URL", "https://utilities.mw")
    monkeypatch.setattr(email_service, "OTP_TIMEOUT_MINUTES", 10)


def _capture_smtp_message():
    captured = {}

    class FakeSMTP:
        def __init__(self, *args, **kwargs):
            pass

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def starttls(self):
            return None

        def login(self, user, password):
            return None

        def sendmail(self, from_addr, to_addrs, msg_str):
            captured["from_addr"] = from_addr
            captured["to_addrs"] = to_addrs
            captured["msg"] = message_from_string(msg_str)

    return captured, FakeSMTP


def test_otp_email_has_no_reply_to_and_uses_noreply_from():
    captured, FakeSMTP = _capture_smtp_message()

    with patch.object(smtplib, "SMTP", FakeSMTP):
        ok = email_service.send_otp_email(
            "user@example.com", "045405", purpose="password_reset"
        )

    assert ok is True
    assert captured["from_addr"] == "noreply@utilities.mw"
    msg = captured["msg"]
    assert "noreply@utilities.mw" in msg["From"]
    assert msg.get("Reply-To") is None
    assert msg["Auto-Submitted"] == "auto-generated"
    assert msg["X-Auto-Response-Suppress"] == "All"
    body = msg.get_payload()[0].get_payload(decode=True).decode()
    assert "do not reply" in body.lower()
    assert "support@utilities.mw" in body


def test_payment_confirmation_email_has_no_reply_to():
    captured, FakeSMTP = _capture_smtp_message()

    with patch.object(smtplib, "SMTP", FakeSMTP):
        ok = email_service.send_payment_confirmation_email(
            "user@example.com",
            {"amount": 1000, "account_number": "123", "reference": "REF1"},
            "ESCOM",
        )

    assert ok is True
    msg = captured["msg"]
    assert msg.get("Reply-To") is None
    assert "noreply@utilities.mw" in msg["From"]
    body = msg.get_payload()[0].get_payload(decode=True).decode()
    assert "do not reply" in body.lower()


def test_sendgrid_path_does_not_set_reply_to(monkeypatch):
    monkeypatch.setattr(email_service, "is_sendgrid_configured", lambda: True)
    monkeypatch.setattr(email_service, "is_smtp_configured", lambda: False)
    monkeypatch.setattr(email_service, "SENDGRID_API_KEY", "SG.test")

    fake_mail_mod = MagicMock()
    fake_mail_instance = MagicMock(spec=["add_content", "add_header"])
    fake_mail_mod.Mail.return_value = fake_mail_instance
    fake_mail_mod.Email = MagicMock()
    fake_mail_mod.To = MagicMock()
    fake_mail_mod.Content = MagicMock()
    fake_mail_mod.Header = MagicMock(side_effect=lambda n, v: (n, v))
    fake_mail_mod.ReplyTo = MagicMock()

    fake_sg = MagicMock()
    fake_sg.SendGridAPIClient.return_value.send.return_value.status_code = 202

    with patch.dict(
        "sys.modules",
        {
            "sendgrid": fake_sg,
            "sendgrid.helpers": MagicMock(),
            "sendgrid.helpers.mail": fake_mail_mod,
        },
    ):
        ok = email_service.send_email_sync(
            "user@example.com", "Subject", "<p>Hello</p>"
        )

    assert ok is True
    fake_mail_mod.ReplyTo.assert_not_called()
    assert not hasattr(fake_mail_instance, "reply_to")
