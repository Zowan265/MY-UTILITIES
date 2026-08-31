"""Unit tests for the WhatsApp bill-pay chatbot."""
import asyncio
import hashlib
import hmac
import json
from unittest.mock import AsyncMock, patch
from fastapi import FastAPI
from fastapi.testclient import TestClient

from routes.whatsapp import router as whatsapp_router
from services.whatsapp_bot import (
    extract_inbound_messages,
    handle_inbound,
    help_message,
    main_menu,
    resolve_command,
)
from utils.whatsapp import (
    looks_like_pin_leak,
    parse_amount_mwk,
    verify_meta_signature,
    wa_id_to_e164,
    wa_id_to_local_momo,
)


class _FakeCursor:
    def __init__(self, docs):
        self._docs = list(docs)

    def sort(self, *_args, **_kwargs):
        return self

    async def to_list(self, length):
        return self._docs[:length]


class FakeCollection:
    def __init__(self):
        self.docs = []

    async def find_one(self, query, projection=None):
        for doc in self.docs:
            if _matches(doc, query):
                return dict(doc)
        return None

    async def insert_one(self, document):
        self.docs.append(dict(document))
        return True

    async def update_one(self, query, update, upsert=False):
        for i, doc in enumerate(self.docs):
            if _matches(doc, query):
                if "$set" in update:
                    self.docs[i] = {**doc, **update["$set"]}
                return True
        if upsert:
            base = dict(query)
            if "$set" in update:
                base.update(update["$set"])
            self.docs.append(base)
        return True

    def find(self, query, projection=None):
        return _FakeCursor([d for d in self.docs if _matches(d, query)])


class FakeDB:
    def __init__(self):
        self.whatsapp_sessions = FakeCollection()
        self.whatsapp_inbound = FakeCollection()
        self.users = FakeCollection()
        self.providers = FakeCollection()
        self.transactions = FakeCollection()
        self.providers.docs.append({
            "code": "ESCOM",
            "name": "ESCOM Prepaid",
            "type": "electricity",
            "account_label": "Meter Number",
            "min_amount": 500,
            "max_amount": 500000,
            "is_active": True,
        })


def _matches(doc, query):
    if not query:
        return True
    for key, expected in query.items():
        actual = doc.get(key)
        if isinstance(expected, dict) and "$ne" in expected:
            if actual == expected["$ne"]:
                return False
            continue
        if actual != expected:
            return False
    return True


class TestPhoneAndAmount:
    def test_wa_id_to_e164(self):
        assert wa_id_to_e164("265991234567") == "+265991234567"
        assert wa_id_to_e164("0991234567") == "+265991234567"
        assert wa_id_to_e164("991234567") == "+265991234567"

    def test_wa_id_to_local_momo(self):
        assert wa_id_to_local_momo("265991234567") == "0991234567"
        assert wa_id_to_local_momo("0991234567") == "0991234567"

    def test_parse_amount(self):
        assert parse_amount_mwk("5000") == 5000
        assert parse_amount_mwk("MWK 5,000") == 5000
        assert parse_amount_mwk("k5000") == 5000
        assert parse_amount_mwk("hello") is None
        assert parse_amount_mwk("0") is None

    def test_pin_leak_detection(self):
        assert looks_like_pin_leak("my pin is 1234")
        assert looks_like_pin_leak("PIN: 998877")
        assert not looks_like_pin_leak("meter 1415161718")
        assert not looks_like_pin_leak("5000")


class TestCommands:
    def test_menu_words(self):
        assert resolve_command("hi") == "cmd:menu"
        assert resolve_command("Moni") == "cmd:menu"
        assert resolve_command("menu") == "cmd:menu"

    def test_cancel_and_handoff(self):
        assert resolve_command("cancel") == "cmd:cancel"
        assert resolve_command("agent") == "cmd:handoff"
        assert resolve_command("support") == "cmd:handoff"

    def test_aliases_and_buttons(self):
        assert resolve_command("escom") == "cat:electricity"
        assert resolve_command("water") == "cat:water"
        assert resolve_command("", "p:ESCOM") == "p:ESCOM"
        assert resolve_command("1") == "cat:electricity"

    def test_menu_has_bill_options(self):
        menu = main_menu()
        ids = [row[0] for row in menu.list_rows]
        assert "cat:electricity" in ids
        assert "cat:water" in ids
        help_msg = help_message()
        assert "never ask for your PIN" in help_msg.text


class TestWebhookPayload:
    def test_extracts_text_and_skips_statuses(self):
        payload = {
            "object": "whatsapp_business_account",
            "entry": [{
                "changes": [{
                    "value": {
                        "contacts": [{"wa_id": "265991234567", "profile": {"name": "Chisomo"}}],
                        "messages": [{
                            "from": "265991234567",
                            "id": "wamid.abc",
                            "type": "text",
                            "text": {"body": "hi"},
                        }],
                        "statuses": [{"id": "wamid.other", "status": "delivered"}],
                    }
                }]
            }],
        }
        messages = extract_inbound_messages(payload)
        assert len(messages) == 1
        assert messages[0]["wa_id"] == "265991234567"
        assert messages[0]["text"] == "hi"
        assert messages[0]["profile_name"] == "Chisomo"

    def test_extracts_list_reply(self):
        payload = {
            "entry": [{
                "changes": [{
                    "value": {
                        "messages": [{
                            "from": "265991234567",
                            "id": "wamid.list",
                            "type": "interactive",
                            "interactive": {
                                "type": "list_reply",
                                "list_reply": {"id": "cat:electricity", "title": "Electricity"},
                            },
                        }]
                    }
                }]
            }]
        }
        messages = extract_inbound_messages(payload)
        assert messages[0]["button_id"] == "cat:electricity"


class TestSignature:
    def test_accepts_valid_hmac(self):
        body = b'{"object":"whatsapp_business_account"}'
        secret = "test-app-secret"
        digest = hmac.new(secret.encode(), body, hashlib.sha256).hexdigest()
        with patch("utils.whatsapp.WHATSAPP_APP_SECRET", secret), patch("utils.whatsapp.IS_PRODUCTION", False):
            assert verify_meta_signature(body, f"sha256={digest}") is True
            assert verify_meta_signature(body, "sha256=deadbeef") is False
            assert verify_meta_signature(body, None) is False

    def test_dev_without_secret_allows(self):
        with patch("utils.whatsapp.WHATSAPP_APP_SECRET", None), patch("utils.whatsapp.IS_PRODUCTION", False):
            assert verify_meta_signature(b"{}", None) is True

    def test_production_without_secret_rejects(self):
        with patch("utils.whatsapp.WHATSAPP_APP_SECRET", None), patch("utils.whatsapp.IS_PRODUCTION", True):
            assert verify_meta_signature(b"{}", "sha256=abc") is False


def test_pin_leak_never_starts_payment():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake):
            replies = await handle_inbound("265991234567", "my pin is 4455")
        assert len(replies) == 1
        assert "never ask" in replies[0].text.lower()
        assert fake.whatsapp_sessions.docs == []

    asyncio.run(_run())


def test_greeting_opens_menu():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake):
            replies = await handle_inbound("265991234567", "hi")
        assert replies
        assert replies[0].list_rows
        assert any(row[0] == "cat:electricity" for row in replies[0].list_rows)

    asyncio.run(_run())


def test_handoff_stops_bot_until_menu():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake):
            first = await handle_inbound("265991234567", "agent")
            assert "person will reply" in first[0].text.lower()
            silent = await handle_inbound("265991234567", "escom")
            assert silent == []
            resume = await handle_inbound("265991234567", "menu")
            assert resume[0].list_rows

    asyncio.run(_run())


def test_electricity_asks_for_meter():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake), patch(
            "services.whatsapp_bot.find_user_by_identifier",
            new=AsyncMock(return_value=None),
        ):
            replies = await handle_inbound(
                "265991234567",
                "Electricity",
                button_id="p:ESCOM",
                profile_name="Chisomo",
            )
        assert "Meter Number" in replies[0].text
        assert fake.users.docs, "guest user should be created"
        assert fake.users.docs[0].get("auth_provider") == "whatsapp"
        assert "pin_hash" not in fake.users.docs[0]

    asyncio.run(_run())


def test_full_confirm_path_with_mocked_validate():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake), patch(
            "services.whatsapp_bot.find_user_by_identifier",
            new=AsyncMock(return_value=None),
        ), patch(
            "services.whatsapp_bot.validate_bill",
            new=AsyncMock(return_value={
                "success": True,
                "valid": True,
                "customer_name": "Jane Banda",
            }),
        ), patch(
            "services.whatsapp_bot.validate_payment_amount",
            new=AsyncMock(return_value=5000),
        ):
            await handle_inbound("265991234567", "", button_id="p:ESCOM", profile_name="Jane")
            await handle_inbound("265991234567", "1415161718")
            replies = await handle_inbound("265991234567", "5000")
        body = replies[0].text
        assert "Jane Banda" in body
        assert "5,000" in body
        assert "never ask for your PIN" in body
        ids = [b[0] for b in replies[0].buttons]
        assert "confirm:yes" in ids

    asyncio.run(_run())


def test_demo_mode_does_not_charge():
    fake = FakeDB()

    async def _run():
        with patch("services.whatsapp_bot.db", fake), patch(
            "services.whatsapp_bot.find_user_by_identifier",
            new=AsyncMock(return_value=None),
        ), patch(
            "services.whatsapp_bot.validate_bill",
            new=AsyncMock(return_value={"success": True, "valid": True, "customer_name": "Jane"}),
        ), patch(
            "services.whatsapp_bot.validate_payment_amount",
            new=AsyncMock(return_value=5000),
        ), patch("services.whatsapp_bot.DEMO_MODE", True), patch(
            "services.whatsapp_bot.is_paychangu_configured", return_value=True
        ), patch(
            "services.whatsapp_bot.initiate_hosted_checkout", new=AsyncMock()
        ) as checkout:
            await handle_inbound("265991234567", "", button_id="p:ESCOM")
            await handle_inbound("265991234567", "1415161718")
            await handle_inbound("265991234567", "5000")
            await handle_inbound("265991234567", "", button_id="confirm:yes")
            replies = await handle_inbound("265991234567", "", button_id="pay:link")
        checkout.assert_not_called()
        assert "not available" in replies[0].text.lower() or "website" in replies[0].text.lower()

    asyncio.run(_run())


class TestWebhookHttp:
    def test_verify_handshake(self):
        app = FastAPI()
        app.include_router(whatsapp_router, prefix="/api")
        client = TestClient(app)
        with patch("routes.whatsapp.WHATSAPP_VERIFY_TOKEN", "secret-token"):
            res = client.get(
                "/api/whatsapp/webhook",
                params={
                    "hub.mode": "subscribe",
                    "hub.verify_token": "secret-token",
                    "hub.challenge": "challenge-123",
                },
            )
        assert res.status_code == 200
        assert res.text == "challenge-123"

    def test_verify_rejects_bad_token(self):
        app = FastAPI()
        app.include_router(whatsapp_router, prefix="/api")
        client = TestClient(app)
        with patch("routes.whatsapp.WHATSAPP_VERIFY_TOKEN", "secret-token"):
            res = client.get(
                "/api/whatsapp/webhook",
                params={
                    "hub.mode": "subscribe",
                    "hub.verify_token": "wrong",
                    "hub.challenge": "challenge-123",
                },
            )
        assert res.status_code == 403

    def test_post_acks_and_ignores_when_unconfigured(self):
        app = FastAPI()
        app.include_router(whatsapp_router, prefix="/api")
        client = TestClient(app)
        payload = {"object": "whatsapp_business_account", "entry": []}
        body = json.dumps(payload).encode()
        with patch("routes.whatsapp.verify_meta_signature", return_value=True), patch(
            "routes.whatsapp.is_whatsapp_configured", return_value=False
        ):
            res = client.post("/api/whatsapp/webhook", content=body, headers={"Content-Type": "application/json"})
        assert res.status_code == 200
        assert res.json()["status"] == "ok"
