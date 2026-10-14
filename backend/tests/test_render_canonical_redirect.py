"""Render default hostname must redirect to the Google-authorized domain."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TEMPLATE = ROOT / "deployment" / "nginx.conf.template"
START = ROOT / "deployment" / "start.sh"


def test_onrender_host_redirects_to_custom_domain():
    text = TEMPLATE.read_text(encoding="utf-8")
    assert r"server_name ~^.+\.onrender\.com$;" in text
    assert "return 301 https://${SITE_DOMAIN}$request_uri;" in text
    assert "location = /health" in text


def test_start_script_substitutes_site_domain():
    text = START.read_text(encoding="utf-8")
    assert "SITE_DOMAIN=" in text
    assert "${SITE_DOMAIN}" in text
    assert "${NGINX_PORT} ${SITE_DOMAIN}" in text
