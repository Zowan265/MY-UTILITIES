"""
Email service for sending OTP and notifications
"""
import logging
import smtplib
import re
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart

from ..utils.config import SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, SENDER_EMAIL, SENDER_NAME

logger = logging.getLogger(__name__)


def send_email_sync(to_email: str, subject: str, html_body: str) -> bool:
    """Send email via SMTP (synchronous version for background tasks)"""
    if not SMTP_PASSWORD:
        logger.warning("SMTP_PASSWORD not set - email sending disabled, logging OTP instead")
        return False
    
    try:
        msg = MIMEMultipart('alternative')
        msg['Subject'] = subject
        msg['From'] = f"{SENDER_NAME} <{SENDER_EMAIL}>"
        msg['To'] = to_email
        
        # Create plain text version
        plain_text = html_body.replace('<br>', '\n').replace('</p>', '\n')
        plain_text = re.sub('<[^<]+?>', '', plain_text)
        
        part1 = MIMEText(plain_text, 'plain')
        part2 = MIMEText(html_body, 'html')
        
        msg.attach(part1)
        msg.attach(part2)
        
        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=10) as server:
            server.starttls()
            server.login(SMTP_USER, SMTP_PASSWORD)
            server.sendmail(SENDER_EMAIL, [to_email], msg.as_string())
        
        logger.info(f"Email sent successfully to {to_email}")
        return True
    except Exception as e:
        logger.error(f"Failed to send email to {to_email}: {e}")
        return False


def send_otp_email(to_email: str, otp_code: str, purpose: str = "verification"):
    """Send OTP verification email"""
    subject_map = {
        "registration": "Your Utilities MW Verification Code",
        "verification": "Your Utilities MW Verification Code",
        "password_reset": "Reset Your Utilities MW PIN",
        "login": "Your Utilities MW Login Code"
    }
    
    subject = subject_map.get(purpose, "Your Utilities MW Verification Code")
    
    html_body = f"""
    <!DOCTYPE html>
    <html>
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
    </head>
    <body style="margin: 0; padding: 0; font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #f4f4f4;">
        <table role="presentation" style="width: 100%; border-collapse: collapse;">
            <tr>
                <td align="center" style="padding: 40px 0;">
                    <table role="presentation" style="width: 600px; border-collapse: collapse; background-color: #ffffff; border-radius: 12px; box-shadow: 0 4px 6px rgba(0, 0, 0, 0.1);">
                        <tr>
                            <td style="padding: 40px 40px 20px 40px; text-align: center; background: linear-gradient(135deg, #10b981 0%, #059669 100%); border-radius: 12px 12px 0 0;">
                                <h1 style="margin: 0; color: #ffffff; font-size: 28px; font-weight: 700;">Utilities MW</h1>
                                <p style="margin: 10px 0 0 0; color: rgba(255,255,255,0.9); font-size: 14px;">Secure Payment Platform</p>
                            </td>
                        </tr>
                        <tr>
                            <td style="padding: 40px;">
                                <h2 style="margin: 0 0 20px 0; color: #1f2937; font-size: 22px; font-weight: 600;">Verification Code</h2>
                                <p style="margin: 0 0 30px 0; color: #6b7280; font-size: 16px; line-height: 1.6;">
                                    Use the following code to complete your {purpose.replace('_', ' ')}. This code will expire in <strong>2 minutes</strong>.
                                </p>
                                <div style="background: linear-gradient(135deg, #f0fdf4 0%, #dcfce7 100%); border: 2px solid #10b981; border-radius: 12px; padding: 30px; text-align: center; margin: 0 0 30px 0;">
                                    <p style="margin: 0 0 10px 0; color: #6b7280; font-size: 14px; text-transform: uppercase; letter-spacing: 1px;">Your Code</p>
                                    <h1 style="margin: 0; color: #059669; font-size: 42px; font-weight: 700; letter-spacing: 8px; font-family: 'Courier New', monospace;">{otp_code}</h1>
                                </div>
                                <p style="margin: 0 0 20px 0; color: #6b7280; font-size: 14px; line-height: 1.6;">
                                    If you didn't request this code, please ignore this email or contact support if you have concerns.
                                </p>
                                <div style="background-color: #fef3c7; border-left: 4px solid #f59e0b; padding: 15px; border-radius: 0 8px 8px 0;">
                                    <p style="margin: 0; color: #92400e; font-size: 13px;">
                                        <strong>Security Tip:</strong> Never share this code with anyone. Utilities MW will never ask for your verification code.
                                    </p>
                                </div>
                            </td>
                        </tr>
                        <tr>
                            <td style="padding: 30px 40px; background-color: #f9fafb; border-radius: 0 0 12px 12px; text-align: center;">
                                <p style="margin: 0 0 10px 0; color: #6b7280; font-size: 13px;">
                                    This email was sent by Utilities MW
                                </p>
                                <p style="margin: 0; color: #9ca3af; font-size: 12px;">
                                    &copy; 2024 Utilities MW. All rights reserved.
                                </p>
                            </td>
                        </tr>
                    </table>
                </td>
            </tr>
        </table>
    </body>
    </html>
    """
    
    return send_email_sync(to_email, subject, html_body)


def send_payment_confirmation_email(to_email: str, transaction: dict, provider_name: str, token: str = None):
    """Send payment confirmation email with optional token"""
    amount = transaction.get('amount', 0)
    account = transaction.get('account_number', 'N/A')
    reference = transaction.get('reference', transaction.get('id', 'N/A'))
    
    token_section = ""
    if token:
        token_section = f"""
        <div style="background: linear-gradient(135deg, #f0fdf4 0%, #dcfce7 100%); border: 2px solid #10b981; border-radius: 12px; padding: 25px; text-align: center; margin: 20px 0;">
            <p style="margin: 0 0 10px 0; color: #6b7280; font-size: 14px; text-transform: uppercase; letter-spacing: 1px;">Your Token</p>
            <h1 style="margin: 0; color: #059669; font-size: 28px; font-weight: 700; letter-spacing: 4px; font-family: 'Courier New', monospace;">{token}</h1>
            <p style="margin: 10px 0 0 0; color: #6b7280; font-size: 12px;">Keep this token safe. You'll need it to activate your service.</p>
        </div>
        """
    
    html_body = f"""
    <!DOCTYPE html>
    <html>
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
    </head>
    <body style="margin: 0; padding: 0; font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background-color: #f4f4f4;">
        <table role="presentation" style="width: 100%; border-collapse: collapse;">
            <tr>
                <td align="center" style="padding: 40px 0;">
                    <table role="presentation" style="width: 600px; border-collapse: collapse; background-color: #ffffff; border-radius: 12px; box-shadow: 0 4px 6px rgba(0, 0, 0, 0.1);">
                        <tr>
                            <td style="padding: 40px 40px 20px 40px; text-align: center; background: linear-gradient(135deg, #10b981 0%, #059669 100%); border-radius: 12px 12px 0 0;">
                                <div style="width: 60px; height: 60px; background-color: rgba(255,255,255,0.2); border-radius: 50%; margin: 0 auto 15px; display: flex; align-items: center; justify-content: center;">
                                    <span style="font-size: 30px;">✓</span>
                                </div>
                                <h1 style="margin: 0; color: #ffffff; font-size: 24px; font-weight: 700;">Payment Successful!</h1>
                            </td>
                        </tr>
                        <tr>
                            <td style="padding: 40px;">
                                <p style="margin: 0 0 25px 0; color: #6b7280; font-size: 16px; line-height: 1.6;">
                                    Your payment has been processed successfully. Here are the details:
                                </p>
                                <table style="width: 100%; border-collapse: collapse; margin-bottom: 25px;">
                                    <tr>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #6b7280;">Provider</td>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #1f2937; font-weight: 600; text-align: right;">{provider_name}</td>
                                    </tr>
                                    <tr>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #6b7280;">Account Number</td>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #1f2937; font-weight: 600; text-align: right;">{account}</td>
                                    </tr>
                                    <tr>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #6b7280;">Amount</td>
                                        <td style="padding: 12px 0; border-bottom: 1px solid #e5e7eb; color: #059669; font-weight: 700; font-size: 18px; text-align: right;">MWK {amount:,.0f}</td>
                                    </tr>
                                    <tr>
                                        <td style="padding: 12px 0; color: #6b7280;">Reference</td>
                                        <td style="padding: 12px 0; color: #1f2937; font-family: 'Courier New', monospace; font-size: 13px; text-align: right;">{reference}</td>
                                    </tr>
                                </table>
                                {token_section}
                                <p style="margin: 20px 0 0 0; color: #6b7280; font-size: 14px; line-height: 1.6;">
                                    Thank you for using Utilities MW. If you have any questions, please contact our support team.
                                </p>
                            </td>
                        </tr>
                        <tr>
                            <td style="padding: 30px 40px; background-color: #f9fafb; border-radius: 0 0 12px 12px; text-align: center;">
                                <p style="margin: 0 0 10px 0; color: #6b7280; font-size: 13px;">
                                    Questions? Contact us at info@utilitiesmw.com
                                </p>
                                <p style="margin: 0; color: #9ca3af; font-size: 12px;">
                                    &copy; 2024 Utilities MW. All rights reserved.
                                </p>
                            </td>
                        </tr>
                    </table>
                </td>
            </tr>
        </table>
    </body>
    </html>
    """
    
    subject = f"Payment Confirmation - {provider_name} - MWK {amount:,.0f}"
    return send_email_sync(to_email, subject, html_body)
