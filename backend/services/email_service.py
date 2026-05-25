"""
Email service for sending OTP and notifications
"""
import logging
import smtplib
import re
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart

from utils.config import (
    SMTP_HOST,
    SMTP_PORT,
    SMTP_USER,
    SMTP_PASSWORD,
    SENDER_EMAIL,
    SENDER_NAME,
    SITE_DISPLAY_NAME,
    BUSINESS_EMAIL,
    DEFAULT_SITE_URL,
    is_smtp_configured,
)

logger = logging.getLogger(__name__)


def send_email_sync(to_email: str, subject: str, html_body: str) -> bool:
    """Send email via SMTP."""
    if not is_smtp_configured():
        logger.warning(
            "SMTP not configured (set SMTP_USER and SMTP_PASSWORD) — email not sent to %s",
            to_email,
        )
        return False

    try:
        msg = MIMEMultipart('alternative')
        msg['Subject'] = subject
        msg['From'] = f"{SENDER_NAME} <{SENDER_EMAIL}>"
        msg['To'] = to_email

        plain_text = html_body.replace('<br>', '\n').replace('</p>', '\n')
        plain_text = re.sub('<[^<]+?>', '', plain_text)

        msg.attach(MIMEText(plain_text, 'plain'))
        msg.attach(MIMEText(html_body, 'html'))

        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=15) as server:
            server.starttls()
            server.login(SMTP_USER, SMTP_PASSWORD)
            server.sendmail(SENDER_EMAIL, [to_email], msg.as_string())

        logger.info("Email sent to %s", to_email)
        return True
    except Exception as e:
        logger.error("Failed to send email to %s: %s", to_email, e)
        return False


def send_otp_email(to_email: str, otp_code: str, purpose: str = "verification") -> bool:
    """Send OTP verification email."""
    subject_map = {
        "registration": f"Your {SITE_DISPLAY_NAME} verification code",
        "verification": f"Your {SITE_DISPLAY_NAME} verification code",
        "password_reset": f"Reset your {SITE_DISPLAY_NAME} PIN",
        "login": f"Your {SITE_DISPLAY_NAME} login code",
    }

    subject = subject_map.get(purpose, f"Your {SITE_DISPLAY_NAME} verification code")

    html_body = f"""
    <!DOCTYPE html>
    <html>
    <head><meta charset="UTF-8"></head>
    <body style="font-family: system-ui, sans-serif; background: #f4f4f4; padding: 24px;">
      <div style="max-width: 560px; margin: 0 auto; background: #fff; border-radius: 12px; padding: 32px;">
        <h1 style="color: #059669; margin: 0 0 8px;">{SITE_DISPLAY_NAME}</h1>
        <p style="color: #6b7280;">Your verification code for {purpose.replace('_', ' ')}:</p>
        <p style="font-size: 36px; font-weight: bold; letter-spacing: 8px; color: #059669; font-family: monospace;">{otp_code}</p>
        <p style="color: #6b7280; font-size: 14px;">Expires in 2 minutes. Never share this code.</p>
        <p style="color: #9ca3af; font-size: 12px; margin-top: 24px;">
          {DEFAULT_SITE_URL} · {BUSINESS_EMAIL}
        </p>
      </div>
    </body>
    </html>
    """

    return send_email_sync(to_email, subject, html_body)


def send_payment_confirmation_email(
    to_email: str, transaction: dict, provider_name: str, token: str = None
) -> bool:
    """Send payment confirmation email with optional token."""
    amount = transaction.get('amount', 0)
    account = transaction.get('account_number', 'N/A')
    reference = transaction.get('reference', transaction.get('id', 'N/A'))

    token_section = ""
    if token:
        token_section = f'<p style="font-size: 24px; font-weight: bold; color: #059669;">Token: {token}</p>'

    html_body = f"""
    <html><body style="font-family: system-ui, sans-serif;">
      <h2>Payment successful — {SITE_DISPLAY_NAME}</h2>
      <p><strong>Provider:</strong> {provider_name}</p>
      <p><strong>Account:</strong> {account}</p>
      <p><strong>Amount:</strong> MWK {amount:,.0f}</p>
      <p><strong>Reference:</strong> {reference}</p>
      {token_section}
      <p style="color: #6b7280;">Thank you for using {SITE_DISPLAY_NAME}. Questions? {BUSINESS_EMAIL}</p>
    </body></html>
    """

    subject = f"Payment confirmation — {provider_name} — MWK {amount:,.0f}"
    return send_email_sync(to_email, subject, html_body)
