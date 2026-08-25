"""
Email service for sending OTP and notifications.

All user-facing mail is sent from the configured noreply address with no
Reply-To override, so client "Reply" goes back to an unmonitored mailbox.
Support contact details stay in the body as a deliberate new message, not a reply.
"""
import logging
import smtplib
import re
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart

from utils.config import (
    SENDGRID_API_KEY,
    SMTP_HOST,
    SMTP_PORT,
    SMTP_USER,
    SMTP_PASSWORD,
    SENDER_EMAIL,
    SENDER_NAME,
    SITE_DISPLAY_NAME,
    BUSINESS_EMAIL,
    DEFAULT_SITE_URL,
    OTP_TIMEOUT_MINUTES,
    is_sendgrid_configured,
    is_smtp_configured,
    is_email_configured,
)

logger = logging.getLogger(__name__)

# Headers that mark mail as automated / suppress vacation replies.
_AUTO_HEADERS = {
    "Auto-Submitted": "auto-generated",
    "X-Auto-Response-Suppress": "All",
    "Precedence": "bulk",
}

_DO_NOT_REPLY_NOTICE = (
    "This is an automated message — please do not reply to this email."
)


def _html_to_plain_text(html_body: str) -> str:
    plain_text = html_body.replace('<br>', '\n').replace('</p>', '\n')
    return re.sub('<[^<]+?>', '', plain_text)


def _support_footer_html() -> str:
    return (
        f'{_DO_NOT_REPLY_NOTICE}<br>'
        f'{DEFAULT_SITE_URL} · Need help? Email {BUSINESS_EMAIL} in a new message.'
    )


def _send_via_sendgrid(to_email: str, subject: str, html_body: str, plain_text: str) -> bool:
    from sendgrid import SendGridAPIClient
    from sendgrid.helpers.mail import Mail, Email, To, Content, Header

    message = Mail(
        from_email=Email(SENDER_EMAIL, SENDER_NAME),
        to_emails=To(to_email),
        subject=subject,
    )
    message.add_content(Content("text/plain", plain_text))
    message.add_content(Content("text/html", html_body))
    # No Reply-To — replies stay on SENDER_EMAIL (noreply@…), not support@.
    try:
        for name, value in _AUTO_HEADERS.items():
            message.add_header(Header(name, value))
    except Exception as header_err:
        logger.warning("Could not attach auto-response headers: %s", header_err)

    sg = SendGridAPIClient(SENDGRID_API_KEY)
    response = sg.send(message)
    if response.status_code in (200, 201, 202):
        logger.info("Email sent via SendGrid to %s", to_email)
        return True

    logger.error(
        "SendGrid failed for %s: status=%s body=%s",
        to_email,
        response.status_code,
        response.body,
    )
    return False


def _send_via_smtp(to_email: str, subject: str, html_body: str, plain_text: str) -> bool:
    msg = MIMEMultipart('alternative')
    msg['Subject'] = subject
    msg['From'] = f"{SENDER_NAME} <{SENDER_EMAIL}>"
    msg['To'] = to_email
    # Intentionally omit Reply-To so replies target noreply From, not support.
    for name, value in _AUTO_HEADERS.items():
        msg[name] = value

    msg.attach(MIMEText(plain_text, 'plain'))
    msg.attach(MIMEText(html_body, 'html'))

    with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=15) as server:
        server.starttls()
        server.login(SMTP_USER, SMTP_PASSWORD)
        server.sendmail(SENDER_EMAIL, [to_email], msg.as_string())

    logger.info("Email sent via SMTP to %s", to_email)
    return True


def send_email_sync(to_email: str, subject: str, html_body: str) -> bool:
    """Send email via SendGrid API (preferred) with SMTP fallback."""
    if not is_email_configured():
        logger.warning(
            "Email not configured (set SENDGRID_API_KEY or SMTP_USER/SMTP_PASSWORD) — "
            "email not sent to %s",
            to_email,
        )
        return False

    plain_text = _html_to_plain_text(html_body)
    errors: list[str] = []

    if is_sendgrid_configured():
        try:
            if _send_via_sendgrid(to_email, subject, html_body, plain_text):
                return True
            errors.append("SendGrid returned a non-success status")
        except Exception as e:
            errors.append(f"SendGrid: {e}")
            logger.error("SendGrid error for %s: %s", to_email, e)

    if is_smtp_configured():
        try:
            if _send_via_smtp(to_email, subject, html_body, plain_text):
                return True
            errors.append("SMTP send failed")
        except Exception as e:
            errors.append(f"SMTP: {e}")
            logger.error("SMTP error for %s: %s", to_email, e)

    if errors:
        logger.error("All email channels failed for %s: %s", to_email, "; ".join(errors))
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
        <p style="color: #6b7280; font-size: 14px;">Expires in {OTP_TIMEOUT_MINUTES} minutes. Never share this code.</p>
        <p style="color: #9ca3af; font-size: 12px; margin-top: 24px;">
          {_support_footer_html()}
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
      <p style="color: #6b7280;">Thank you for using {SITE_DISPLAY_NAME}.</p>
      <p style="color: #9ca3af; font-size: 12px;">{_support_footer_html()}</p>
    </body></html>
    """

    subject = f"Payment confirmation — {provider_name} — MWK {amount:,.0f}"
    return send_email_sync(to_email, subject, html_body)
