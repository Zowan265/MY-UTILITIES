"""WhatsApp bot parsing and phone normalization tests."""
from services.whatsapp_bot import (
    PIN_PATTERN,
    QUICK_PAY_PATTERN,
    STATUS_PATTERN,
    main_menu,
)
from services.whatsapp_service import normalize_whatsapp_address, to_whatsapp_address


class TestWhatsAppPhoneNormalization:
    def test_strips_whatsapp_prefix(self):
        assert normalize_whatsapp_address("whatsapp:+265994123079") == "+265994123079"

    def test_local_malawi_number(self):
        assert normalize_whatsapp_address("0994123079") == "+265994123079"

    def test_to_whatsapp_address(self):
        assert to_whatsapp_address("0994123079") == "whatsapp:+265994123079"


class TestQuickPayPattern:
    def test_parses_escom_payment(self):
        match = QUICK_PAY_PATTERN.match("PAY ESCOM 1234567890 5000")
        assert match
        provider, account, amount = match.groups()
        assert provider.upper() == "ESCOM"
        assert account == "1234567890"
        assert amount == "5000"

    def test_rejects_invalid_format(self):
        assert QUICK_PAY_PATTERN.match("PAY ESCOM 123") is None


class TestStatusPattern:
    def test_status_without_reference(self):
        match = STATUS_PATTERN.match("STATUS")
        assert match
        assert match.group(1) is None

    def test_status_with_reference(self):
        match = STATUS_PATTERN.match("STATUS AB12CD34")
        assert match
        assert match.group(1) == "AB12CD34"


class TestMainMenu:
    def test_includes_quick_pay_hint(self):
        menu = main_menu()
        assert "PAY ESCOM" in menu
        assert "ESCOM" in menu


class TestPinPattern:
    def test_accepts_four_digit_pin(self):
        assert PIN_PATTERN.match("1234")

    def test_accepts_six_digit_pin(self):
        assert PIN_PATTERN.match("123456")

    def test_rejects_short_pin(self):
        assert PIN_PATTERN.match("123") is None

    def test_rejects_non_numeric(self):
        assert PIN_PATTERN.match("12ab") is None
