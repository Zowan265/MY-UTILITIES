from fastapi import FastAPI, APIRouter, HTTPException, Depends, BackgroundTasks, Request
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from fastapi.responses import StreamingResponse
from dotenv import load_dotenv
from starlette.middleware.cors import CORSMiddleware
from motor.motor_asyncio import AsyncIOMotorClient
import os
import logging
import random
import string
import httpx
import io
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from pathlib import Path
from pydantic import BaseModel, Field, ConfigDict
from typing import List, Optional
import uuid
from datetime import datetime, timezone, timedelta
from jose import jwt, JWTError
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import inch, mm
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, HRFlowable
from reportlab.lib.enums import TA_CENTER, TA_RIGHT

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# MongoDB connection
mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

# JWT Config
JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
JWT_EXPIRATION_HOURS = 24 * 7  # 7 days

# Timeout Config (in minutes)
OTP_TIMEOUT_MINUTES = 2  # OTP expires in 2 minutes
PAYMENT_TIMEOUT_MINUTES = 2  # Payment session expires in 2 minutes

# PayChangu Config
PAYCHANGU_SECRET_KEY = os.environ.get('PAYCHANGU_SECRET_KEY')
PAYCHANGU_PUBLIC_KEY = os.environ.get('PAYCHANGU_PUBLIC_KEY')
PAYCHANGU_BASE_URL = os.environ.get('PAYCHANGU_BASE_URL', 'https://api.paychangu.com')

# Demo Mode - Set to "true" for offline/local testing without real PayChangu API
DEMO_MODE = os.environ.get('DEMO_MODE', 'false').lower() == 'true'

# Platform Fee Configuration (4% deducted from payments)
PLATFORM_FEE_PERCENT = 4.0  # 4% platform fee
REWARDS_PERCENT = 2.0  # 2% rewards points (2 points per K1 spent)

# Create the main app
app = FastAPI(title="My Utilities API", version="1.0.0")

# Create a router with the /api prefix
api_router = APIRouter(prefix="/api")

# Security
security = HTTPBearer(auto_error=False)

# Email Configuration
SMTP_HOST = os.environ.get('SMTP_HOST', 'smtp.gmail.com')
SMTP_PORT = int(os.environ.get('SMTP_PORT', '587'))
SMTP_USER = os.environ.get('SMTP_USER', '')
SMTP_PASSWORD = os.environ.get('SMTP_PASSWORD', '')
SENDER_EMAIL = os.environ.get('SENDER_EMAIL', 'info@utilitiesmw.com')
SENDER_NAME = os.environ.get('SENDER_NAME', 'Utilities MW')

# Logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# ============== MODELS ==============

class OTPRequest(BaseModel):
    identifier: str  # Email or phone
    purpose: str = "register"  # register, recovery, verify_email

class OTPVerify(BaseModel):
    identifier: str  # Email or phone
    code: str

class LoginRequest(BaseModel):
    identifier: str  # Email or phone
    pin: str

class RegisterRequest(BaseModel):
    email: Optional[str] = None
    phone: Optional[str] = None
    full_name: str
    pin: str  # 4-6 digit PIN

class PINSetup(BaseModel):
    pin: str  # 4-6 digit PIN

class ForgotPINRequest(BaseModel):
    identifier: str  # Email or phone

class ResetPINRequest(BaseModel):
    identifier: str
    code: str
    new_pin: str

class UserCreate(BaseModel):
    phone: str
    full_name: str
    email: Optional[str] = None

class UserResponse(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str
    phone: str
    full_name: str
    email: Optional[str] = None
    created_at: str
    is_verified: bool = False
    is_admin: bool = False

class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse

class Provider(BaseModel):
    model_config = ConfigDict(extra="ignore")
    code: str
    name: str
    type: str  # electricity, water, tv
    is_active: bool = True
    locations: List[dict] = []
    packages: Optional[List[dict]] = None
    account_label: Optional[str] = None

class SavedAccount(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    nickname: str
    location: Optional[dict] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class SavedAccountCreate(BaseModel):
    provider_code: str
    account_number: str
    nickname: str
    location: Optional[dict] = None

class Transaction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    amount: float
    currency: str = "MWK"
    status: str = "pending"  # pending, success, failed
    token: Optional[str] = None
    token_units: Optional[float] = None
    reference: str = Field(default_factory=lambda: ''.join(random.choices(string.ascii_uppercase + string.digits, k=12)))
    payment_url: Optional[str] = None
    package_name: Optional[str] = None
    expires_at: Optional[str] = None
    reminder_sent: bool = False
    fee: Optional[float] = None
    fee_percent: Optional[float] = None
    total_amount: Optional[float] = None
    points_earned: Optional[int] = None
    points_to_earn: Optional[int] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    completed_at: Optional[str] = None

class TransactionCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    location: Optional[dict] = None
    package_name: Optional[str] = None

class LocationData(BaseModel):
    name: str
    code: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None

class PushSubscription(BaseModel):
    endpoint: str
    keys: dict

class NotificationSettings(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    push_subscription: Optional[dict] = None
    payment_notifications: bool = True
    expiry_notifications: bool = True
    expiry_days_before: int = 3  # Notify X days before expiry
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== METER MONITORING MODELS ==============

class MeterReading(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    reading_type: str = "electricity"  # electricity, water
    current_reading: float
    previous_reading: Optional[float] = None
    units_used: Optional[float] = None
    balance_units: Optional[float] = None
    balance_amount: Optional[float] = None
    daily_average: Optional[float] = None
    estimated_days_remaining: Optional[int] = None
    last_recharge_date: Optional[str] = None
    last_recharge_amount: Optional[float] = None
    reading_date: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class MeterAlert(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    alert_type: str  # low_balance, high_usage, disconnection_warning
    threshold: float
    is_active: bool = True
    last_triggered: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class UsageHistory(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    period_type: str  # daily, weekly, monthly
    period_start: str
    period_end: str
    units_consumed: float
    cost: float
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== ORGANIZATION/CHEQUE PAYMENT MODELS ==============

class Organization(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    name: str
    registration_number: str
    tax_id: Optional[str] = None
    address: str
    city: str
    contact_person: str
    contact_phone: str
    contact_email: str
    bank_name: Optional[str] = None
    bank_account: Optional[str] = None
    credit_limit: float = 0
    current_balance: float = 0  # Negative means they owe
    status: str = "pending"  # pending, approved, suspended
    approved_by: Optional[str] = None
    approved_at: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class OrganizationMeter(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    organization_id: str
    meter_number: str
    provider_code: str
    meter_type: str  # electricity, water
    location_name: str
    address: Optional[str] = None
    is_active: bool = True
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class ChequePaymentRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    organization_id: str
    request_number: str = Field(default_factory=lambda: f"CHQ-{datetime.now().strftime('%Y%m%d')}-{''.join(random.choices(string.digits, k=6))}")
    meters: List[dict]  # List of {meter_number, provider_code, amount}
    total_amount: float
    cheque_number: Optional[str] = None
    cheque_date: Optional[str] = None
    bank_name: Optional[str] = None
    notes: Optional[str] = None
    status: str = "pending"  # pending, approved, processing, completed, rejected
    submitted_by: str
    approved_by: Optional[str] = None
    approved_at: Optional[str] = None
    processed_at: Optional[str] = None
    rejection_reason: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class OrganizationInvoice(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    organization_id: str
    invoice_number: str = Field(default_factory=lambda: f"INV-{datetime.now().strftime('%Y%m%d')}-{''.join(random.choices(string.digits, k=6))}")
    cheque_request_id: Optional[str] = None
    meters: List[dict]
    subtotal: float
    tax_amount: float = 0
    total_amount: float
    due_date: str
    status: str = "unpaid"  # unpaid, partial, paid
    paid_amount: float = 0
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== SMART AUTOMATION MODELS ==============

class AutoPayRule(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    rule_name: str
    is_active: bool = True
    # Conditions
    trigger_type: str = "low_balance"  # low_balance, scheduled, usage_threshold
    balance_threshold: Optional[float] = None  # Pay when balance below this
    schedule_day: Optional[int] = None  # Day of month (1-28)
    usage_threshold: Optional[float] = None  # Pay when usage exceeds
    # Payment settings
    payment_amount: float  # Fixed amount to pay
    max_monthly_spend: Optional[float] = None  # Safety limit
    only_if_wallet_above: Optional[float] = None  # Only pay if user has balance
    # Tracking
    last_triggered: Optional[str] = None
    total_payments: int = 0
    total_amount_paid: float = 0
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class BillPrediction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    prediction_date: str
    predicted_amount: float
    predicted_units: float
    confidence_score: float  # 0-1
    factors: List[str]  # e.g., ["seasonal_increase", "usage_trend_up"]
    actual_amount: Optional[float] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class SmartReminder(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    reminder_type: str  # usage_spike, low_balance, predicted_runout, bill_due
    message: str
    priority: str = "normal"  # low, normal, high, urgent
    is_read: bool = False
    action_taken: bool = False
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== GROUP/SPLIT PAYMENT MODELS ==============

class PaymentGroup(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    name: str
    description: Optional[str] = None
    group_type: str = "household"  # household, roommates, community, business
    created_by: str
    members: List[dict] = []  # [{user_id, name, phone, share_percentage, is_admin}]
    meters: List[dict] = []  # [{meter_number, provider_code, name}]
    split_method: str = "equal"  # equal, percentage, custom
    is_active: bool = True
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class GroupContribution(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    group_id: str
    meter_number: str
    provider_code: str
    total_amount: float
    contributions: List[dict] = []  # [{user_id, amount, status, paid_at}]
    status: str = "pending"  # pending, partial, completed
    due_date: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== TRUSTED BENEFICIARIES & FRAUD PROTECTION ==============

class TrustedBeneficiary(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    nickname: str
    customer_name: Optional[str] = None
    is_verified: bool = False
    transaction_count: int = 0
    last_used: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class FraudAlert(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    transaction_id: Optional[str] = None
    alert_type: str  # unusual_amount, unusual_time, new_beneficiary, rapid_transactions, location_mismatch
    risk_level: str = "medium"  # low, medium, high, critical
    description: str
    details: dict = {}
    is_resolved: bool = False
    resolved_by: Optional[str] = None
    resolved_at: Optional[str] = None
    action_taken: Optional[str] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class UserSecuritySettings(BaseModel):
    model_config = ConfigDict(extra="ignore")
    user_id: str
    require_confirmation_above: float = 50000  # Confirm transactions above this
    enable_location_check: bool = True
    enable_time_restrictions: bool = False
    allowed_hours_start: int = 6  # 6 AM
    allowed_hours_end: int = 22  # 10 PM
    max_daily_transactions: int = 10
    max_daily_amount: float = 500000
    notify_on_all_transactions: bool = True
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

# ============== COST SAVING TIPS ==============

class CostSavingTip(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    tip_type: str  # usage_reduction, time_of_use, appliance, seasonal
    title: str
    description: str
    potential_savings: Optional[float] = None
    is_personalized: bool = True
    is_dismissed: bool = False
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class RegisterOrganization(BaseModel):
    name: str
    registration_number: str
    tax_id: Optional[str] = None
    address: str
    city: str
    contact_person: str
    contact_phone: str
    contact_email: str
    bank_name: Optional[str] = None
    bank_account: Optional[str] = None

class AddOrganizationMeter(BaseModel):
    meter_number: str
    provider_code: str
    meter_type: str
    location_name: str
    address: Optional[str] = None

class CreateChequeRequest(BaseModel):
    meters: List[dict]  # [{meter_number, provider_code, amount}]
    cheque_number: Optional[str] = None
    cheque_date: Optional[str] = None
    bank_name: Optional[str] = None
    notes: Optional[str] = None

class ApproveChequeRequest(BaseModel):
    approved: bool
    rejection_reason: Optional[str] = None

# ============== HELPER FUNCTIONS ==============

def generate_otp() -> str:
    return ''.join(random.choices(string.digits, k=6))

def generate_token(token_length: int = 20) -> str:
    return ''.join(random.choices(string.digits, k=token_length))

def create_jwt_token(user_id: str, phone: str, is_admin: bool = False) -> str:
    expire = datetime.now(timezone.utc) + timedelta(hours=JWT_EXPIRATION_HOURS)
    payload = {
        "sub": user_id,
        "phone": phone,
        "is_admin": is_admin,
        "exp": expire
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)

# ============== EMAIL SERVICE ==============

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
        import re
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
                        <!-- Header -->
                        <tr>
                            <td style="padding: 40px 40px 20px 40px; text-align: center; background: linear-gradient(135deg, #10b981 0%, #059669 100%); border-radius: 12px 12px 0 0;">
                                <h1 style="margin: 0; color: #ffffff; font-size: 28px; font-weight: 700;">Utilities MW</h1>
                                <p style="margin: 10px 0 0 0; color: rgba(255,255,255,0.9); font-size: 14px;">Secure Payment Platform</p>
                            </td>
                        </tr>
                        
                        <!-- Content -->
                        <tr>
                            <td style="padding: 40px;">
                                <h2 style="margin: 0 0 20px 0; color: #1f2937; font-size: 22px; font-weight: 600;">Verification Code</h2>
                                <p style="margin: 0 0 30px 0; color: #6b7280; font-size: 16px; line-height: 1.6;">
                                    Use the following code to complete your {purpose.replace('_', ' ')}. This code will expire in <strong>2 minutes</strong>.
                                </p>
                                
                                <!-- OTP Code Box -->
                                <div style="background: linear-gradient(135deg, #f0fdf4 0%, #dcfce7 100%); border: 2px solid #10b981; border-radius: 12px; padding: 30px; text-align: center; margin: 0 0 30px 0;">
                                    <p style="margin: 0 0 10px 0; color: #6b7280; font-size: 14px; text-transform: uppercase; letter-spacing: 1px;">Your Code</p>
                                    <h1 style="margin: 0; color: #059669; font-size: 42px; font-weight: 700; letter-spacing: 8px; font-family: 'Courier New', monospace;">{otp_code}</h1>
                                </div>
                                
                                <p style="margin: 0 0 20px 0; color: #6b7280; font-size: 14px; line-height: 1.6;">
                                    If you didn't request this code, please ignore this email or contact support if you have concerns.
                                </p>
                                
                                <!-- Security Notice -->
                                <div style="background-color: #fef3c7; border-left: 4px solid #f59e0b; padding: 15px; border-radius: 0 8px 8px 0;">
                                    <p style="margin: 0; color: #92400e; font-size: 13px;">
                                        <strong>Security Tip:</strong> Never share this code with anyone. Utilities MW will never ask for your verification code.
                                    </p>
                                </div>
                            </td>
                        </tr>
                        
                        <!-- Footer -->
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
                        <!-- Header -->
                        <tr>
                            <td style="padding: 40px 40px 20px 40px; text-align: center; background: linear-gradient(135deg, #10b981 0%, #059669 100%); border-radius: 12px 12px 0 0;">
                                <div style="width: 60px; height: 60px; background-color: rgba(255,255,255,0.2); border-radius: 50%; margin: 0 auto 15px; display: flex; align-items: center; justify-content: center;">
                                    <span style="font-size: 30px;">✓</span>
                                </div>
                                <h1 style="margin: 0; color: #ffffff; font-size: 24px; font-weight: 700;">Payment Successful!</h1>
                            </td>
                        </tr>
                        
                        <!-- Content -->
                        <tr>
                            <td style="padding: 40px;">
                                <p style="margin: 0 0 25px 0; color: #6b7280; font-size: 16px; line-height: 1.6;">
                                    Your payment has been processed successfully. Here are the details:
                                </p>
                                
                                <!-- Payment Details -->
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
                        
                        <!-- Footer -->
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

async def save_meter_number(user_id: str, transaction: dict, provider: dict = None):
    """Auto-save meter number after successful payment if not already saved"""
    # Check if this meter is already saved
    existing = await db.saved_accounts.find_one({
        "user_id": user_id,
        "provider_code": transaction["provider_code"],
        "account_number": transaction["account_number"]
    })
    
    if existing:
        logger.info(f"Meter {transaction['account_number']} already saved for user {user_id}")
        return None
    
    # Auto-save the meter number
    saved_account = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "provider_code": transaction["provider_code"],
        "account_number": transaction["account_number"],
        "nickname": f"{transaction['provider_code']} - {transaction['account_number'][-4:]}",
        "location": transaction.get("location"),
        "created_at": datetime.now(timezone.utc).isoformat(),
        "auto_saved": True
    }
    await db.saved_accounts.insert_one(saved_account)
    logger.info(f"Meter {transaction['account_number']} auto-saved for user {user_id}")
    return saved_account

async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    if not credentials:
        raise HTTPException(status_code=401, detail="Not authenticated")
    try:
        payload = jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        user_id = payload.get("sub")
        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        user = await db.users.find_one({"id": user_id}, {"_id": 0})
        if not user:
            raise HTTPException(status_code=401, detail="User not found")
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

async def get_admin_user(current_user: dict = Depends(get_current_user)):
    if not current_user.get("is_admin"):
        raise HTTPException(status_code=403, detail="Admin access required")
    return current_user

async def award_transaction_rewards(user_id: str, amount: float, transaction_id: str, provider_code: str):
    """Award 2% reward points when a transaction completes"""
    try:
        # Calculate points (2% = 2 points per K1)
        points_earned = int(amount * (REWARDS_PERCENT / 100))
        
        if points_earned > 0:
            # Get or create wallet
            wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0})
            if not wallet:
                wallet = {
                    "id": str(uuid.uuid4()),
                    "user_id": user_id,
                    "balance": 0.0,
                    "currency": "MWK",
                    "points": 0,
                    "total_earned_points": 0,
                    "created_at": datetime.now(timezone.utc).isoformat()
                }
                await db.wallets.insert_one(wallet)
            
            # Update wallet points
            await db.wallets.update_one(
                {"user_id": user_id},
                {"$inc": {"points": points_earned, "total_earned_points": points_earned},
                 "$set": {"updated_at": datetime.now(timezone.utc).isoformat()}}
            )
            
            # Record points history
            await db.points_history.insert_one({
                "id": str(uuid.uuid4()),
                "user_id": user_id,
                "type": "earned",
                "points": points_earned,
                "description": f"Payment for {provider_code} - MWK {amount:,.0f}",
                "transaction_id": transaction_id,
                "created_at": datetime.now(timezone.utc).isoformat()
            })
            
            # Check referral completion (first payment awards referrer bonus)
            referral = await db.referrals.find_one({"referred_id": user_id, "completed": False})
            if referral:
                # Award referrer bonus
                await db.wallets.update_one(
                    {"user_id": referral["referrer_id"]},
                    {"$inc": {"points": 500, "total_earned_points": 500}}
                )
                await db.referrals.update_one(
                    {"id": referral["id"]},
                    {"$set": {"completed": True, "completed_at": datetime.now(timezone.utc).isoformat()}}
                )
                # Notify referrer
                await db.notifications.insert_one({
                    "id": str(uuid.uuid4()),
                    "user_id": referral["referrer_id"],
                    "title": "Referral Bonus!",
                    "message": f"Your friend made their first payment. You earned 500 bonus points!",
                    "type": "referral_bonus",
                    "data": {"points": 500},
                    "read": False,
                    "created_at": datetime.now(timezone.utc).isoformat()
                })
            
            logger.info(f"Awarded {points_earned} points to user {user_id} for transaction {transaction_id}")
            return points_earned
    except Exception as e:
        logger.error(f"Error awarding rewards: {e}")
    return 0


# ============== SEED DATA ==============

async def seed_providers():
    existing = await db.providers.count_documents({})
    if existing == 0:
        providers = [
            {
                "code": "ESCOM",
                "name": "ESCOM (Electricity Supply Corporation of Malawi)",
                "type": "electricity",
                "is_active": True,
                "locations": [
                    {"name": "Blantyre", "code": "BT", "latitude": -15.7861, "longitude": 35.0058},
                    {"name": "Lilongwe", "code": "LL", "latitude": -13.9626, "longitude": 33.7741},
                    {"name": "Mzuzu", "code": "MZ", "latitude": -11.4658, "longitude": 34.0207},
                    {"name": "Zomba", "code": "ZB", "latitude": -15.3833, "longitude": 35.3167},
                    {"name": "Mangochi", "code": "MG", "latitude": -14.4833, "longitude": 35.2500},
                ]
            },
            {
                "code": "LWB",
                "name": "Lilongwe Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Lilongwe City", "code": "LLC", "latitude": -13.9626, "longitude": 33.7741},
                    {"name": "Area 1-10", "code": "A1-10", "latitude": -13.9700, "longitude": 33.7800},
                    {"name": "Area 11-25", "code": "A11-25", "latitude": -13.9550, "longitude": 33.7650},
                    {"name": "Area 43-50", "code": "A43-50", "latitude": -13.9450, "longitude": 33.7550},
                ]
            },
            {
                "code": "BWB",
                "name": "Blantyre Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Blantyre City", "code": "BLC", "latitude": -15.7861, "longitude": 35.0058},
                    {"name": "Limbe", "code": "LMB", "latitude": -15.8167, "longitude": 35.0500},
                    {"name": "Ndirande", "code": "NDR", "latitude": -15.7700, "longitude": 35.0400},
                    {"name": "Chilomoni", "code": "CHI", "latitude": -15.8000, "longitude": 35.0300},
                ]
            },
            {
                "code": "NRWB",
                "name": "Northern Region Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Mzuzu City", "code": "MZC", "latitude": -11.4658, "longitude": 34.0207},
                    {"name": "Karonga", "code": "KRG", "latitude": -9.9333, "longitude": 33.9333},
                    {"name": "Chitipa", "code": "CTP", "latitude": -9.7000, "longitude": 33.2667},
                ]
            },
            {
                "code": "DSTV",
                "name": "DStv (MultiChoice Malawi)",
                "type": "tv",
                "is_active": True,
                "account_label": "Smart Card Number",
                "packages": [
                    {"name": "DStv Premium", "code": "PREMIUM", "price": 89000},
                    {"name": "DStv Compact Plus", "code": "COMPACT_PLUS", "price": 55000},
                    {"name": "DStv Compact", "code": "COMPACT", "price": 35000},
                    {"name": "DStv Family", "code": "FAMILY", "price": 19000},
                    {"name": "DStv Access", "code": "ACCESS", "price": 9500},
                    {"name": "DStv Lite", "code": "LITE", "price": 5500},
                ],
                "locations": []
            },
            {
                "code": "GOTV",
                "name": "GOtv (MultiChoice Malawi)",
                "type": "tv",
                "is_active": True,
                "account_label": "IUC Number",
                "packages": [
                    {"name": "GOtv Supa", "code": "SUPA", "price": 15000},
                    {"name": "GOtv Max", "code": "MAX", "price": 9500},
                    {"name": "GOtv Plus", "code": "PLUS", "price": 6500},
                    {"name": "GOtv Value", "code": "VALUE", "price": 4500},
                    {"name": "GOtv Lite", "code": "LITE", "price": 2500},
                ],
                "locations": []
            }
        ]
        await db.providers.insert_many(providers)
        logger.info("Seeded providers data")

async def seed_admin_user():
    """Seed the admin user - Bilal Luwemba"""
    admin_phone = "+265984664723"
    existing = await db.users.find_one({"phone": admin_phone})
    if not existing:
        admin_user = {
            "id": str(uuid.uuid4()),
            "phone": admin_phone,
            "full_name": "Bilal Luwemba",
            "email": "admin@myutilities.mw",
            "created_at": datetime.now(timezone.utc).isoformat(),
            "is_verified": True,
            "is_admin": True
        }
        await db.users.insert_one(admin_user)
        logger.info(f"Admin user created: Bilal Luwemba ({admin_phone})")
    else:
        # Ensure admin flag is set
        await db.users.update_one({"phone": admin_phone}, {"$set": {"is_admin": True, "full_name": "Bilal Luwemba"}})
        logger.info("Admin user already exists, updated admin flag")

# ============== AUTH ENDPOINTS ==============

def normalize_identifier(identifier: str) -> tuple:
    """Normalize email or phone and return (type, normalized_value)"""
    identifier = identifier.strip().lower()
    
    # Check if it's an email
    if "@" in identifier:
        return ("email", identifier)
    
    # It's a phone number
    phone = identifier.replace(" ", "").replace("-", "")
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    return ("phone", phone)

@api_router.post("/auth/login", response_model=TokenResponse)
async def login(request: LoginRequest):
    """Login with email/phone and PIN"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    # Find user by email or phone
    if id_type == "email":
        user = await db.users.find_one({"email": identifier}, {"_id": 0})
    else:
        user = await db.users.find_one({"phone": identifier}, {"_id": 0})
    
    if not user:
        raise HTTPException(status_code=404, detail="Account not found. Please create an account first.")
    
    if not user.get("pin_hash"):
        raise HTTPException(status_code=400, detail="PIN not set. Please reset your PIN.")
    
    # Verify PIN
    import hashlib
    pin_hash = hashlib.sha256(request.pin.encode()).hexdigest()
    
    if pin_hash != user.get("pin_hash"):
        raise HTTPException(status_code=401, detail="Invalid PIN. Please try again.")
    
    token = create_jwt_token(user["id"], user.get("phone") or user.get("email"), user.get("is_admin", False))
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user.items() if k != "pin_hash"})
    )

@api_router.post("/auth/register")
async def register(request: RegisterRequest):
    """Register a new user account"""
    if not request.email and not request.phone:
        raise HTTPException(status_code=400, detail="Email or phone number is required")
    
    if not request.full_name or len(request.full_name.strip()) < 2:
        raise HTTPException(status_code=400, detail="Full name is required")
    
    if not request.pin or len(request.pin) < 4 or len(request.pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    # Normalize identifiers
    email = request.email.strip().lower() if request.email else None
    phone = None
    if request.phone:
        _, phone = normalize_identifier(request.phone)
    
    # Check if user already exists
    if email:
        existing = await db.users.find_one({"email": email})
        if existing:
            raise HTTPException(status_code=400, detail="An account with this email already exists")
    
    if phone:
        existing = await db.users.find_one({"phone": phone})
        if existing:
            raise HTTPException(status_code=400, detail="An account with this phone number already exists")
    
    # Generate OTP for verification
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
    identifier = email or phone
    
    await db.otp_codes.update_one(
        {"identifier": identifier},
        {"$set": {
            "identifier": identifier,
            "code": otp_code,
            "purpose": "register",
            "expires_at": expires_at.isoformat(),
            "verified": False,
            "user_data": {
                "email": email,
                "phone": phone,
                "full_name": request.full_name.strip(),
                "pin": request.pin
            },
            "created_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    # Log OTP for demo/testing (in production, send via email/SMS)
    logger.info(f"Registration OTP for {identifier}: {otp_code}")
    
    # Send OTP via email if email is provided
    email_sent = False
    if email:
        email_sent = send_otp_email(email, otp_code, "registration")
        if email_sent:
            logger.info(f"OTP email sent successfully to {email}")
    
    response = {
        "success": True,
        "message": f"Verification code sent to {identifier}",
        "identifier": identifier,
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
        "email_sent": email_sent
    }
    
    # Only include dev_otp if email was not sent successfully
    if not email_sent:
        response["dev_otp"] = otp_code  # For testing when email is not configured
    
    return response

@api_router.get("/auth/otp-status/{identifier}")
async def get_otp_status(identifier: str):
    """Get OTP status and remaining time"""
    id_type, normalized = normalize_identifier(identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0})
    
    if not otp_record:
        return {"active": False, "message": "No OTP found"}
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    now = datetime.now(timezone.utc)
    
    if now > expires_at:
        return {"active": False, "expired": True, "message": "OTP expired"}
    
    remaining_seconds = int((expires_at - now).total_seconds())
    
    return {
        "active": True,
        "remaining_seconds": remaining_seconds,
        "expires_at": otp_record["expires_at"]
    }

@api_router.post("/auth/resend-otp")
async def resend_otp(identifier: str):
    """Resend OTP for registration or reset"""
    id_type, normalized = normalize_identifier(identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No pending verification found. Please start again.")
    
    # Generate new OTP
    new_otp = generate_otp()
    new_expires = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
    await db.otp_codes.update_one(
        {"identifier": normalized},
        {"$set": {
            "code": new_otp,
            "expires_at": new_expires.isoformat(),
            "created_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    logger.info(f"Resent OTP for {normalized}: {new_otp}")
    
    return {
        "success": True,
        "message": "New verification code sent",
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
        "dev_otp": new_otp  # Remove in production
    }

@api_router.post("/auth/verify-registration", response_model=TokenResponse)
async def verify_registration(request: OTPVerify):
    """Verify OTP and complete registration"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": identifier}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No verification code found. Please register again.")
    
    if otp_record.get("purpose") != "register":
        raise HTTPException(status_code=400, detail="Invalid verification code")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="Verification code expired. Please register again.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid verification code")
    
    user_data = otp_record.get("user_data", {})
    
    # Hash PIN
    import hashlib
    pin_hash = hashlib.sha256(user_data["pin"].encode()).hexdigest()
    
    # Create user
    user = {
        "id": str(uuid.uuid4()),
        "email": user_data.get("email"),
        "phone": user_data.get("phone"),
        "full_name": user_data.get("full_name", ""),
        "created_at": datetime.now(timezone.utc).isoformat(),
        "is_verified": True,
        "is_admin": False,
        "pin_hash": pin_hash
    }
    
    await db.users.insert_one(user)
    
    # Clean up OTP record
    await db.otp_codes.delete_one({"identifier": identifier})
    
    token = create_jwt_token(user["id"], user.get("phone") or user.get("email"), False)
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user.items() if k != "pin_hash"})
    )

@api_router.post("/auth/forgot-pin")
async def forgot_pin(request: ForgotPINRequest):
    """Send OTP to reset PIN"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    # Find user
    if id_type == "email":
        user = await db.users.find_one({"email": identifier}, {"_id": 0})
    else:
        user = await db.users.find_one({"phone": identifier}, {"_id": 0})
    
    if not user:
        raise HTTPException(status_code=404, detail="Account not found")
    
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
    await db.otp_codes.update_one(
        {"identifier": identifier},
        {"$set": {
            "identifier": identifier,
            "code": otp_code,
            "purpose": "reset_pin",
            "expires_at": expires_at.isoformat(),
            "verified": False,
            "user_id": user["id"],
            "created_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    logger.info(f"Reset PIN OTP for {identifier}: {otp_code}")
    
    # Send OTP via email if user has email
    email_sent = False
    if user.get("email"):
        email_sent = send_otp_email(user["email"], otp_code, "password_reset")
        if email_sent:
            logger.info(f"Reset PIN OTP email sent to {user['email']}")
    
    response = {
        "success": True,
        "message": f"Reset code sent to {identifier}",
        "identifier": identifier
    }
    
    if not email_sent:
        response["dev_otp"] = otp_code  # For testing when email is not configured
    
    return response

@api_router.post("/auth/reset-pin", response_model=TokenResponse)
async def reset_pin(request: ResetPINRequest):
    """Reset PIN with OTP verification"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    if not request.new_pin or len(request.new_pin) < 4 or len(request.new_pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.new_pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    otp_record = await db.otp_codes.find_one({"identifier": identifier}, {"_id": 0})
    
    if not otp_record or otp_record.get("purpose") != "reset_pin":
        raise HTTPException(status_code=400, detail="No reset code found. Please request a new one.")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="Reset code expired. Please request a new one.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid reset code")
    
    # Hash new PIN
    import hashlib
    pin_hash = hashlib.sha256(request.new_pin.encode()).hexdigest()
    
    # Update user PIN
    await db.users.update_one(
        {"id": otp_record["user_id"]},
        {"$set": {"pin_hash": pin_hash}}
    )
    
    # Clean up OTP
    await db.otp_codes.delete_one({"identifier": identifier})
    
    # Get updated user and login
    user = await db.users.find_one({"id": otp_record["user_id"]}, {"_id": 0})
    token = create_jwt_token(user["id"], user.get("phone") or user.get("email"), user.get("is_admin", False))
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user.items() if k != "pin_hash"})
    )

@api_router.post("/auth/set-pin")
async def set_pin(request: PINSetup, current_user: dict = Depends(get_current_user)):
    """Set or update PIN for logged in user"""
    if len(request.pin) < 4 or len(request.pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    import hashlib
    pin_hash = hashlib.sha256(request.pin.encode()).hexdigest()
    
    await db.users.update_one(
        {"id": current_user["id"]},
        {"$set": {"pin_hash": pin_hash}}
    )
    
    return {"success": True, "message": "PIN updated successfully"}

@api_router.get("/auth/me", response_model=UserResponse)
async def get_current_user_info(current_user: dict = Depends(get_current_user)):
    """Get current user info"""
    return UserResponse(**current_user)

@api_router.put("/auth/profile")
async def update_profile(
    full_name: str = None,
    email: str = None,
    current_user: dict = Depends(get_current_user)
):
    """Update user profile"""
    update_data = {}
    if full_name:
        update_data["full_name"] = full_name
    if email:
        update_data["email"] = email.strip().lower()
    
    if update_data:
        await db.users.update_one({"id": current_user["id"]}, {"$set": update_data})
    
    updated_user = await db.users.find_one({"id": current_user["id"]}, {"_id": 0})
    return UserResponse(**{k: v for k, v in updated_user.items() if k != "pin_hash"})

@api_router.get("/auth/me", response_model=UserResponse)
async def get_me(current_user: dict = Depends(get_current_user)):
    """Get current user"""
    return UserResponse(**current_user)

# ============== ADMIN ENDPOINTS ==============

@api_router.get("/admin/analytics")
async def get_admin_analytics(admin_user: dict = Depends(get_admin_user)):
    """Get admin analytics dashboard data"""
    
    # Total users
    total_users = await db.users.count_documents({})
    admin_users = await db.users.count_documents({"is_admin": True})
    
    # Users by date (last 30 days)
    thirty_days_ago = (datetime.now(timezone.utc) - timedelta(days=30)).isoformat()
    new_users_30d = await db.users.count_documents({"created_at": {"$gte": thirty_days_ago}})
    
    # Total transactions
    total_transactions = await db.transactions.count_documents({})
    successful_transactions = await db.transactions.count_documents({"status": "success"})
    pending_transactions = await db.transactions.count_documents({"status": "pending"})
    failed_transactions = await db.transactions.count_documents({"status": "failed"})
    
    # Revenue
    revenue_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    revenue_result = await db.transactions.aggregate(revenue_pipeline).to_list(1)
    total_revenue = revenue_result[0]["total"] if revenue_result else 0
    
    # Transactions by service type
    service_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {
            "_id": "$provider_code",
            "count": {"$sum": 1},
            "revenue": {"$sum": "$amount"}
        }},
        {"$sort": {"count": -1}}
    ]
    service_stats = await db.transactions.aggregate(service_pipeline).to_list(100)
    
    # Recent transactions
    recent_transactions = await db.transactions.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    # Recent users
    recent_users = await db.users.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    # Daily transaction stats (last 7 days)
    daily_stats = []
    for i in range(7):
        day_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        
        day_pipeline = [
            {"$match": {
                "created_at": {"$gte": day_start.isoformat(), "$lt": day_end.isoformat()},
                "status": "success"
            }},
            {"$group": {"_id": None, "count": {"$sum": 1}, "revenue": {"$sum": "$amount"}}}
        ]
        day_result = await db.transactions.aggregate(day_pipeline).to_list(1)
        
        daily_stats.append({
            "date": day_start.strftime("%Y-%m-%d"),
            "day": day_start.strftime("%a"),
            "transactions": day_result[0]["count"] if day_result else 0,
            "revenue": day_result[0]["revenue"] if day_result else 0
        })
    
    daily_stats.reverse()
    
    return {
        "users": {
            "total": total_users,
            "admins": admin_users,
            "new_last_30_days": new_users_30d
        },
        "transactions": {
            "total": total_transactions,
            "successful": successful_transactions,
            "pending": pending_transactions,
            "failed": failed_transactions
        },
        "revenue": {
            "total": total_revenue,
            "currency": "MWK"
        },
        "service_breakdown": service_stats,
        "daily_stats": daily_stats,
        "recent_transactions": recent_transactions,
        "recent_users": recent_users
    }

@api_router.get("/admin/users")
async def get_all_users(
    skip: int = 0,
    limit: int = 50,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all users (admin only)"""
    users = await db.users.find({}, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.users.count_documents({})
    return {"users": users, "total": total, "skip": skip, "limit": limit}

@api_router.get("/admin/transactions")
async def get_all_transactions(
    skip: int = 0,
    limit: int = 50,
    status: Optional[str] = None,
    provider: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all transactions (admin only)"""
    query = {}
    if status:
        query["status"] = status
    if provider:
        query["provider_code"] = provider
    
    transactions = await db.transactions.find(query, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.transactions.count_documents(query)
    return {"transactions": transactions, "total": total, "skip": skip, "limit": limit}

@api_router.put("/admin/users/{user_id}/toggle-admin")
async def toggle_user_admin(
    user_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Toggle admin status for a user"""
    user = await db.users.find_one({"id": user_id}, {"_id": 0})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    new_admin_status = not user.get("is_admin", False)
    await db.users.update_one({"id": user_id}, {"$set": {"is_admin": new_admin_status}})
    
    return {"success": True, "user_id": user_id, "is_admin": new_admin_status}

@api_router.post("/admin/transactions/{transaction_id}/complete")
async def admin_complete_transaction(
    transaction_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Manually complete a stuck/pending transaction (admin only)"""
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    if tx["status"] == "success":
        return {
            "success": True,
            "message": "Transaction already completed",
            "transaction_id": transaction_id,
            "token": tx.get("token"),
            "status": tx["status"]
        }
    
    # Generate token and mark as success
    token = generate_token()
    token_units = round(tx["amount"] / 50, 2)
    
    update_data = {
        "status": "success",
        "token": token,
        "token_units": token_units,
        "completed_at": datetime.now(timezone.utc).isoformat(),
        "manually_completed": True,
        "completed_by": admin_user["id"]
    }
    
    await db.transactions.update_one({"id": transaction_id}, {"$set": update_data})
    
    logger.info(f"Admin {admin_user['id']} manually completed transaction {transaction_id}")
    
    return {
        "success": True,
        "message": "Transaction completed successfully",
        "transaction_id": transaction_id,
        "token": token,
        "token_units": token_units,
        "status": "success"
    }

@api_router.post("/admin/transactions/complete-all-pending")
async def admin_complete_all_pending(
    admin_user: dict = Depends(get_admin_user)
):
    """Complete all pending transactions (admin only)"""
    pending_txs = await db.transactions.find({"status": "pending"}, {"_id": 0}).to_list(100)
    
    completed = []
    for tx in pending_txs:
        token = generate_token()
        token_units = round(tx["amount"] / 50, 2)
        
        update_data = {
            "status": "success",
            "token": token,
            "token_units": token_units,
            "completed_at": datetime.now(timezone.utc).isoformat(),
            "manually_completed": True,
            "completed_by": admin_user["id"]
        }
        
        await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
        completed.append({
            "transaction_id": tx["id"],
            "reference": tx.get("reference"),
            "token": token
        })
    
    logger.info(f"Admin {admin_user['id']} completed {len(completed)} pending transactions")
    
    return {
        "success": True,
        "message": f"Completed {len(completed)} pending transactions",
        "completed": completed
    }

# ============== PROVIDER ENDPOINTS ==============

@api_router.get("/providers", response_model=List[Provider])
async def get_providers():
    """Get all active utility providers"""
    providers = await db.providers.find({"is_active": True}, {"_id": 0}).to_list(100)
    return providers

@api_router.get("/providers/{code}", response_model=Provider)
async def get_provider(code: str):
    """Get provider by code"""
    provider = await db.providers.find_one({"code": code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=404, detail="Provider not found")
    return Provider(**provider)

# ============== SAVED ACCOUNTS ENDPOINTS ==============

@api_router.post("/accounts", response_model=SavedAccount)
async def create_saved_account(
    account: SavedAccountCreate,
    current_user: dict = Depends(get_current_user)
):
    """Save a meter/account number"""
    saved_account = SavedAccount(
        user_id=current_user["id"],
        **account.model_dump()
    )
    await db.saved_accounts.insert_one(saved_account.model_dump())
    return saved_account

@api_router.get("/accounts", response_model=List[SavedAccount])
async def get_saved_accounts(current_user: dict = Depends(get_current_user)):
    """Get all saved accounts for current user"""
    accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]}, 
        {"_id": 0}
    ).to_list(100)
    return accounts

@api_router.delete("/accounts/{account_id}")
async def delete_saved_account(
    account_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a saved account"""
    result = await db.saved_accounts.delete_one({
        "id": account_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Account not found")
    return {"success": True}

# ============== TRANSACTION ENDPOINTS ==============

@api_router.post("/transactions", response_model=Transaction)
async def create_transaction(
    tx: TransactionCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create a new transaction (buy tokens) with 4% platform fee"""
    provider = await db.providers.find_one({"code": tx.provider_code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=400, detail="Invalid provider")
    
    expires_at = None
    if provider.get("type") == "tv":
        expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
    
    # Payment session timeout (2 minutes)
    payment_expires_at = (datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)).isoformat()
    
    # Calculate 4% platform fee (deducted from payment)
    fee = round(tx.amount * (PLATFORM_FEE_PERCENT / 100), 2)
    total_amount = tx.amount + fee
    
    # Calculate 2% rewards points
    points_to_earn = int(tx.amount * (REWARDS_PERCENT / 100))
    
    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=tx.account_number,
        amount=tx.amount,
        package_name=tx.package_name,
        expires_at=expires_at
    )
    
    tx_dict = transaction.model_dump()
    tx_dict["payment_expires_at"] = payment_expires_at
    tx_dict["fee"] = fee
    tx_dict["fee_percent"] = PLATFORM_FEE_PERCENT
    tx_dict["total_amount"] = total_amount
    tx_dict["points_to_earn"] = points_to_earn
    
    await db.transactions.insert_one(tx_dict)
    
    # Return with payment expiry info and fee breakdown
    return {
        **tx_dict,
        "payment_timeout_seconds": PAYMENT_TIMEOUT_MINUTES * 60,
        "fee_breakdown": {
            "service_amount": tx.amount,
            "platform_fee": fee,
            "fee_percent": PLATFORM_FEE_PERCENT,
            "total_to_pay": total_amount,
            "points_to_earn": points_to_earn
        }
    }

@api_router.get("/transactions", response_model=List[Transaction])
async def get_transactions(
    limit: int = 50,
    current_user: dict = Depends(get_current_user)
):
    """Get transaction history"""
    transactions = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(limit)
    return transactions

@api_router.get("/transactions/{tx_id}", response_model=Transaction)
async def get_transaction(
    tx_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Get a specific transaction"""
    tx = await db.transactions.find_one(
        {"id": tx_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    return Transaction(**tx)

# Public endpoint for payment callback
@api_router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(tx_id: str):
    """Get transaction status (public - for payment callbacks)"""
    tx = await db.transactions.find_one({"id": tx_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    return {
        "id": tx["id"],
        "status": tx["status"],
        "token": tx.get("token"),
        "token_units": tx.get("token_units"),
        "provider_code": tx["provider_code"],
        "account_number": tx["account_number"],
        "amount": tx["amount"],
        "reference": tx["reference"],
        "completed_at": tx.get("completed_at")
    }

# ============== PAYMENT ENDPOINTS ==============

@api_router.get("/payments/status/{transaction_id}")
async def get_payment_status(
    transaction_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Get payment status and remaining time"""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    # Check if payment session has expired
    payment_expires_at = tx.get("payment_expires_at")
    remaining_seconds = 0
    is_expired = False
    
    if payment_expires_at and tx["status"] == "pending":
        expires = datetime.fromisoformat(payment_expires_at)
        now = datetime.now(timezone.utc)
        
        if now > expires:
            is_expired = True
            # Mark transaction as expired
            await db.transactions.update_one(
                {"id": transaction_id},
                {"$set": {"status": "expired"}}
            )
        else:
            remaining_seconds = int((expires - now).total_seconds())
    
    return {
        "transaction_id": transaction_id,
        "status": "expired" if is_expired else tx["status"],
        "remaining_seconds": remaining_seconds,
        "is_expired": is_expired,
        "payment_expires_at": payment_expires_at
    }

@api_router.post("/payments/retry/{transaction_id}")
async def retry_payment(
    transaction_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Retry/refresh a pending payment - generates token if payment was successful on PayChangu"""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    # If already successful, return the token
    if tx["status"] == "success":
        return {
            "success": True,
            "status": "success",
            "token": tx.get("token"),
            "token_units": tx.get("token_units"),
            "message": "Transaction already completed"
        }
    
    # If pending, check with PayChangu or generate token (for demo mode)
    if tx["status"] == "pending":
        if DEMO_MODE or not PAYCHANGU_SECRET_KEY:
            # Demo mode - auto-complete after retry
            token = generate_token()
            token_units = round(tx["amount"] / 50, 2)
            
            update_data = {
                "status": "success",
                "token": token,
                "token_units": token_units,
                "completed_at": datetime.now(timezone.utc).isoformat(),
                "demo_mode": True
            }
            
            await db.transactions.update_one({"id": transaction_id}, {"$set": update_data})
            
            return {
                "success": True,
                "status": "success",
                "token": token,
                "token_units": token_units,
                "message": "Payment completed (Demo Mode)"
            }
        else:
            # Try to verify with PayChangu
            try:
                async with httpx.AsyncClient() as http_client:
                    response = await http_client.get(
                        f"{PAYCHANGU_BASE_URL}/verify-payment/{tx.get('reference')}",
                        headers={"Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}"},
                        timeout=30.0
                    )
                    
                    if response.status_code == 200:
                        data = response.json()
                        status = data.get("data", {}).get("status", "").lower()
                        
                        if status in ["successful", "success", "completed"]:
                            token = generate_token()
                            token_units = round(tx["amount"] / 50, 2)
                            
                            update_data = {
                                "status": "success",
                                "token": token,
                                "token_units": token_units,
                                "completed_at": datetime.now(timezone.utc).isoformat()
                            }
                            
                            await db.transactions.update_one({"id": transaction_id}, {"$set": update_data})
                            
                            return {
                                "success": True,
                                "status": "success",
                                "token": token,
                                "token_units": token_units,
                                "message": "Payment verified and completed"
                            }
            except Exception as e:
                logger.error(f"Error verifying payment: {e}")
            
            return {
                "success": False,
                "status": "pending",
                "message": "Payment still pending. Please wait or contact support."
            }
    
    return {
        "success": False,
        "status": tx["status"],
        "message": f"Transaction is {tx['status']}"
    }

@api_router.get("/payments/initiate")
async def initiate_payment_get():
    """Handle GET requests to payment initiate - redirect or show error"""
    raise HTTPException(
        status_code=400, 
        detail="Payment initiation requires a POST request. Please use the app to initiate payments."
    )

@api_router.post("/payments/initiate")
async def initiate_payment(
    transaction_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Initiate payment via PayChangu"""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    if tx["status"] != "pending":
        raise HTTPException(status_code=400, detail="Transaction already processed")
    
    # Check if payment session has expired
    payment_expires_at = tx.get("payment_expires_at")
    if payment_expires_at:
        expires = datetime.fromisoformat(payment_expires_at)
        if datetime.now(timezone.utc) > expires:
            await db.transactions.update_one(
                {"id": transaction_id},
                {"$set": {"status": "expired"}}
            )
            raise HTTPException(status_code=400, detail="Payment session expired. Please create a new transaction.")
    
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    provider_name = provider["name"] if provider else tx["provider_code"]
    
    description = f"{provider_name} - {tx['account_number']}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {tx['account_number']}"
    
    # Check if Demo Mode is enabled OR PayChangu is not configured
    if DEMO_MODE or not PAYCHANGU_SECRET_KEY:
        # Demo mode - simulate successful payment
        logger.info(f"Using DEMO MODE for payment: {transaction_id}")
        token = generate_token()
        token_units = tx["amount"] / 50
        
        update_data = {
            "status": "success",
            "token": token,
            "token_units": round(token_units, 2),
            "completed_at": datetime.now(timezone.utc).isoformat(),
            "demo_mode": True
        }
        
        # Set expiry for TV subscriptions
        if provider and provider.get("type") == "tv":
            update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
        
        await db.transactions.update_one(
            {"id": transaction_id},
            {"$set": update_data}
        )
        
        # Auto-save meter number for quick reuse
        await save_meter_number(current_user["id"], tx, provider)
        
        updated_tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        return {
            "success": True,
            "message": "Payment processed (Demo Mode)",
            "transaction": Transaction(**updated_tx),
            "demo_mode": True
        }
    
    # Real PayChangu integration
    try:
        frontend_url = os.environ.get('FRONTEND_URL')
        backend_url = os.environ.get('BACKEND_URL') or frontend_url
        
        if not frontend_url:
            raise HTTPException(status_code=500, detail="FRONTEND_URL environment variable not configured")
        
        # Use total amount (including 4% platform fee)
        payment_amount = tx.get("total_amount", tx["amount"])
        
        payload = {
            "amount": str(int(payment_amount)),
            "currency": "MWK",
            "email": current_user.get("email") or f"{current_user['phone'].replace('+', '')}@myutilities.mw",
            "first_name": current_user.get("full_name", "Customer").split()[0] if current_user.get("full_name") else "Customer",
            "last_name": current_user.get("full_name", "User").split()[-1] if current_user.get("full_name") else "User",
            "callback_url": f"{backend_url}/api/webhook/paychangu",
            "return_url": f"{frontend_url}/payment/callback?tx={transaction_id}",
            "tx_ref": tx["reference"],
            "customization": {
                "title": "My Utilities",
                "description": description
            },
            "meta": {
                "transaction_id": transaction_id,
                "provider": tx["provider_code"],
                "account_number": tx["account_number"],
                "user_id": current_user["id"]
            }
        }
        
        logger.info(f"Initiating PayChangu payment: {tx['reference']}")
        
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{PAYCHANGU_BASE_URL}/payment",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            logger.info(f"PayChangu response: {response.status_code}")
            
            if response.status_code in [200, 201]:
                data = response.json()
                payment_url = data.get("data", {}).get("checkout_url") or data.get("data", {}).get("link") or data.get("link")
                
                if payment_url:
                    await db.transactions.update_one(
                        {"id": transaction_id},
                        {"$set": {"payment_url": payment_url}}
                    )
                    
                    return {
                        "success": True,
                        "payment_url": payment_url,
                        "reference": tx["reference"],
                        "message": "Redirecting to payment..."
                    }
                else:
                    raise HTTPException(status_code=500, detail="No payment URL received")
            else:
                logger.error(f"PayChangu error: {response.text}")
                raise HTTPException(status_code=response.status_code, detail="Payment initiation failed")
                
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Payment service timeout")
    except httpx.RequestError as e:
        logger.error(f"PayChangu request error: {e}")
        raise HTTPException(status_code=500, detail="Payment service unavailable")

@api_router.api_route("/webhook/paychangu", methods=["GET", "POST", "PUT", "PATCH"])
async def handle_paychangu_webhook(request: Request):
    """Handle PayChangu webhook - accepts GET, POST, PUT, PATCH"""
    # Try to get payload from different sources
    payload = {}
    
    try:
        if request.method == "GET":
            payload = dict(request.query_params)
        else:
            content_type = request.headers.get("content-type", "")
            if "application/json" in content_type:
                payload = await request.json()
            elif "application/x-www-form-urlencoded" in content_type:
                form_data = await request.form()
                payload = dict(form_data)
            else:
                # Try JSON first, then query params
                try:
                    payload = await request.json()
                except:
                    payload = dict(request.query_params)
    except Exception as e:
        logger.error(f"Error parsing webhook payload: {e}")
        payload = dict(request.query_params)
    
    logger.info(f"PayChangu webhook ({request.method}): {payload}")
    
    data = payload.get("data", payload)
    reference = data.get("tx_ref") or data.get("reference") or payload.get("tx_ref")
    status = (data.get("status") or payload.get("status", "")).lower()
    
    if not reference:
        return {"received": True}
    
    await db.webhook_logs.insert_one({
        "id": str(uuid.uuid4()),
        "reference": reference,
        "payload": payload,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    status_map = {
        "successful": "success",
        "success": "success",
        "completed": "success",
        "approved": "success",
        "failed": "failed",
        "declined": "failed",
        "cancelled": "failed",
        "pending": "pending"
    }
    
    new_status = status_map.get(status, "pending")
    
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if tx:
        update_data = {"status": new_status}
        
        if new_status == "success":
            token = generate_token()
            token_units = round(tx["amount"] / 50, 2)
            
            update_data["token"] = token
            update_data["token_units"] = token_units
            update_data["completed_at"] = datetime.now(timezone.utc).isoformat()
            
            provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
            if provider and provider.get("type") == "tv":
                update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
            
            # Auto-save meter number for quick reuse
            await save_meter_number(tx["user_id"], tx, provider)
            
            # Award 2% reward points
            points_earned = await award_transaction_rewards(
                tx["user_id"], 
                tx["amount"], 
                tx["id"], 
                tx["provider_code"]
            )
            update_data["points_earned"] = points_earned
            
            # Create payment success notification
            points_msg = f" You earned {points_earned} reward points!" if points_earned > 0 else ""
            await create_notification(
                user_id=tx["user_id"],
                title="Payment Successful",
                message=f"Your {tx['provider_code']} payment of MWK {tx['amount']:,.0f} was successful. Token: {token[:10]}...{points_msg}",
                notification_type="payment_success",
                data={
                    "transaction_id": tx["id"],
                    "provider_code": tx["provider_code"],
                    "amount": tx["amount"],
                    "token": token,
                    "points_earned": points_earned
                }
            )
        elif new_status == "failed":
            # Create payment failed notification
            await create_notification(
                user_id=tx["user_id"],
                title="Payment Failed",
                message=f"Your {tx['provider_code']} payment of MWK {tx['amount']:,.0f} failed. Please try again.",
                notification_type="payment_failed",
                data={
                    "transaction_id": tx["id"],
                    "provider_code": tx["provider_code"],
                    "amount": tx["amount"]
                }
            )
        
        await db.transactions.update_one({"reference": reference}, {"$set": update_data})
    
    return {"received": True, "status": new_status}

@api_router.get("/payment/return")
async def payment_return_get(
    request: Request,
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None
):
    """Handle GET redirect from PayChangu"""
    from fastapi.responses import RedirectResponse
    
    # Log incoming request for debugging
    logger.info(f"Payment return GET - tx_ref: {tx_ref}, status: {status}, transaction_id: {transaction_id}")
    logger.info(f"Query params: {dict(request.query_params)}")
    
    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    
    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed"]:
            if tx["status"] == "pending":
                token = generate_token()
                update_data = {
                    "status": "success",
                    "token": token,
                    "token_units": round(tx["amount"] / 50, 2),
                    "completed_at": datetime.now(timezone.utc).isoformat()
                }
                await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})
                
                # Create success notification with token
                provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
                provider_name = provider["name"] if provider else tx["provider_code"]
                await create_notification(
                    user_id=tx["user_id"],
                    title="Payment Successful!",
                    message=f"Your {provider_name} payment of MWK {tx['amount']:,.0f} was successful. Your token is ready!",
                    notification_type="payment_success",
                    data={
                        "transaction_id": tx["id"],
                        "reference": tx["reference"],
                        "provider_code": tx["provider_code"],
                        "provider_name": provider_name,
                        "amount": tx["amount"],
                        "token": token,
                        "token_units": update_data["token_units"],
                        "account_number": tx["account_number"]
                    }
                )
                
                # Auto-save meter number
                await save_meter_number(tx["user_id"], tx, provider)
    
    frontend_url = os.environ.get('FRONTEND_URL')
    if not frontend_url:
        frontend_url = "http://localhost:3000"  # Default for local dev
    tx_id = tx["id"] if tx else (transaction_id or "")
    tx_status = tx["status"] if tx else (status or 'unknown')
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={tx_status}"
    
    logger.info(f"Redirecting to: {redirect_url}")
    return RedirectResponse(url=redirect_url, status_code=302)

@api_router.api_route("/payment/return", methods=["POST", "PUT", "PATCH"])
async def payment_return_post(request: Request):
    """Handle POST/PUT/PATCH redirect from PayChangu"""
    from fastapi.responses import RedirectResponse
    
    # Try to get data from body or query params
    tx_ref = None
    status = None
    transaction_id = None
    
    try:
        payload = await request.json()
        logger.info(f"Payment return POST payload: {payload}")
        tx_ref = payload.get("tx_ref") or payload.get("data", {}).get("tx_ref")
        status = payload.get("status") or payload.get("data", {}).get("status")
        transaction_id = payload.get("transaction_id")
    except:
        # Maybe form data or query params
        form = await request.form() if request.headers.get("content-type", "").startswith("application/x-www-form-urlencoded") else {}
        logger.info(f"Payment return POST form: {dict(form)}")
        tx_ref = form.get("tx_ref") or request.query_params.get("tx_ref")
        status = form.get("status") or request.query_params.get("status")
        transaction_id = form.get("transaction_id") or request.query_params.get("transaction_id")
    
    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    
    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed"]:
            if tx["status"] == "pending":
                token = generate_token()
                update_data = {
                    "status": "success",
                    "token": token,
                    "token_units": round(tx["amount"] / 50, 2),
                    "completed_at": datetime.now(timezone.utc).isoformat()
                }
                await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})
                
                # Create success notification with token
                provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
                provider_name = provider["name"] if provider else tx["provider_code"]
                await create_notification(
                    user_id=tx["user_id"],
                    title="Payment Successful!",
                    message=f"Your {provider_name} payment of MWK {tx['amount']:,.0f} was successful. Your token is ready!",
                    notification_type="payment_success",
                    data={
                        "transaction_id": tx["id"],
                        "reference": tx["reference"],
                        "provider_code": tx["provider_code"],
                        "provider_name": provider_name,
                        "amount": tx["amount"],
                        "token": token,
                        "token_units": update_data["token_units"],
                        "account_number": tx["account_number"]
                    }
                )
                
                # Auto-save meter number
                await save_meter_number(tx["user_id"], tx, provider)
    
    frontend_url = os.environ.get('FRONTEND_URL')
    if not frontend_url:
        frontend_url = "http://localhost:3000"  # Default for local dev
    tx_id = tx["id"] if tx else (transaction_id or "")
    tx_status = tx["status"] if tx else (status or 'unknown')
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={tx_status}"
    
    logger.info(f"Redirecting to: {redirect_url}")
    return RedirectResponse(url=redirect_url, status_code=302)

# ============== PAYCHANGU BILL PAYMENTS ==============

@api_router.get("/paychangu/billers")
async def get_paychangu_billers():
    """Get all available billers from PayChangu"""
    try:
        async with httpx.AsyncClient() as http_client:
            response = await http_client.get(
                f"{PAYCHANGU_BASE_URL}/bills/getBillers",
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            if response.status_code == 200:
                data = response.json()
                billers = data.get("data", {}).get("billers", [])
                return {"success": True, "billers": billers, "count": len(billers)}
            else:
                logger.error(f"PayChangu billers error: {response.text}")
                raise HTTPException(status_code=response.status_code, detail="Failed to fetch billers")
                
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Service timeout")
    except Exception as e:
        logger.error(f"Billers error: {e}")
        raise HTTPException(status_code=500, detail=str(e))

class BillValidateRequest(BaseModel):
    biller_id: str
    account_number: str
    account_type: Optional[str] = None
    amount: Optional[float] = None  # Required for some billers like ESCOM

@api_router.post("/paychangu/validate")
async def validate_bill(
    request: BillValidateRequest,
    current_user: dict = Depends(get_current_user)
):
    """Validate a bill/account before payment"""
    try:
        payload = {
            "biller": request.biller_id,
            "account": request.account_number
        }
        if request.account_type:
            payload["account_type"] = request.account_type
        if request.amount:
            payload["amount"] = str(int(request.amount))
        
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{PAYCHANGU_BASE_URL}/bills/validate",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            if response.status_code == 200:
                data = response.json()
                return {
                    "success": True,
                    "valid": data.get("success", False),
                    "data": data.get("data", {}),
                    "message": data.get("message", "Validation complete")
                }
            else:
                error_data = response.json() if response.text else {}
                return {
                    "success": False,
                    "valid": False,
                    "message": error_data.get("message", "Validation failed"),
                    "data": error_data
                }
                
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Validation timeout")
    except Exception as e:
        logger.error(f"Validation error: {e}")
        raise HTTPException(status_code=500, detail=str(e))

class BillPayRequest(BaseModel):
    biller_id: str
    account_number: str
    amount: float
    customer_name: Optional[str] = None
    account_type: Optional[str] = None

@api_router.post("/paychangu/pay-bill")
async def pay_bill_directly(
    request: BillPayRequest,
    current_user: dict = Depends(get_current_user)
):
    """Pay a bill directly via PayChangu (requires funded PayChangu wallet)"""
    
    # Create transaction record first
    reference = f"MU{datetime.now().strftime('%Y%m%d%H%M%S')}{str(uuid.uuid4())[:8].upper()}"
    
    # Map biller_id to provider_code
    biller_mapping = {
        "escom": "ESCOM",
        "llwb": "LWB",
        "blwb": "BWB",
        "nrwb": "NRWB"
    }
    provider_code = biller_mapping.get(request.biller_id.lower(), request.biller_id.upper())
    
    transaction = {
        "id": str(uuid.uuid4()),
        "user_id": current_user["id"],
        "provider_code": provider_code,
        "account_number": request.account_number,
        "amount": request.amount,
        "status": "pending",
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "payment_method": "paychangu_direct"
    }
    
    await db.transactions.insert_one(transaction)
    
    try:
        name = request.customer_name or current_user.get("full_name", "Customer")
        
        payload = {
            "biller": request.biller_id,
            "account": request.account_number,
            "amount": str(int(request.amount)),
            "customer_name": name,
            "reference": reference
        }
        if request.account_type:
            payload["account_type"] = request.account_type
        
        logger.info(f"PayChangu bill payment: {payload}")
        
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{PAYCHANGU_BASE_URL}/bills/pay",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json"
                },
                timeout=60.0
            )
            
            logger.info(f"Bill payment response: {response.status_code} - {response.text[:500]}")
            
            if response.status_code == 200:
                data = response.json()
                payment_data = data.get("data", {})
                
                # Update transaction with success
                update_data = {
                    "status": "success",
                    "token": payment_data.get("token") or payment_data.get("receipt_number"),
                    "paychangu_reference": payment_data.get("reference"),
                    "completed_at": datetime.now(timezone.utc).isoformat()
                }
                
                # Calculate units for electricity
                if request.biller_id.lower() == "escom":
                    update_data["token_units"] = round(request.amount / 50, 2)  # Approximate kWh
                
                await db.transactions.update_one(
                    {"id": transaction["id"]},
                    {"$set": update_data}
                )
                
                # Create notification
                await create_notification(
                    user_id=current_user["id"],
                    title="Payment Successful",
                    message=f"Your {provider_code} payment of MWK {request.amount:,.0f} was successful.",
                    notification_type="payment_success",
                    data={"transaction_id": transaction["id"], "token": update_data.get("token")}
                )
                
                return {
                    "success": True,
                    "transaction_id": transaction["id"],
                    "reference": reference,
                    "token": update_data.get("token"),
                    "message": "Payment successful",
                    "data": payment_data
                }
            else:
                # Payment failed
                error_data = response.json() if response.text else {}
                await db.transactions.update_one(
                    {"id": transaction["id"]},
                    {"$set": {"status": "failed", "error": error_data.get("message", "Payment failed")}}
                )
                
                return {
                    "success": False,
                    "transaction_id": transaction["id"],
                    "message": error_data.get("message", "Payment failed"),
                    "data": error_data
                }
                
    except httpx.TimeoutException:
        await db.transactions.update_one(
            {"id": transaction["id"]},
            {"$set": {"status": "failed", "error": "Payment timeout"}}
        )
        raise HTTPException(status_code=504, detail="Payment timeout")
    except Exception as e:
        logger.error(f"Bill payment error: {e}")
        await db.transactions.update_one(
            {"id": transaction["id"]},
            {"$set": {"status": "failed", "error": str(e)}}
        )
        raise HTTPException(status_code=500, detail=str(e))

@api_router.get("/paychangu/bill-details/{biller_id}/{account_number}")
async def get_bill_details(
    biller_id: str,
    account_number: str,
    current_user: dict = Depends(get_current_user)
):
    """Get bill details for a specific account"""
    try:
        async with httpx.AsyncClient() as http_client:
            response = await http_client.get(
                f"{PAYCHANGU_BASE_URL}/bills/{biller_id}/{account_number}",
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            if response.status_code == 200:
                data = response.json()
                return {"success": True, "data": data.get("data", {})}
            else:
                return {"success": False, "message": "Could not fetch bill details"}
                
    except Exception as e:
        logger.error(f"Bill details error: {e}")
        return {"success": False, "message": str(e)}

@api_router.post("/paychangu/sync-billers")
async def sync_billers_to_providers(admin_user: dict = Depends(get_admin_user)):
    """Sync PayChangu billers to local providers (admin only)"""
    try:
        async with httpx.AsyncClient() as http_client:
            response = await http_client.get(
                f"{PAYCHANGU_BASE_URL}/bills/getBillers",
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            if response.status_code != 200:
                raise HTTPException(status_code=500, detail="Failed to fetch billers")
            
            data = response.json()
            billers = data.get("data", {}).get("billers", [])
            
            synced = []
            for biller in billers:
                biller_type = biller.get("type", "").lower()
                if biller_type in ["electricity", "water"]:
                    provider_code = biller.get("biller_id", "").upper()
                    if provider_code == "LLWB":
                        provider_code = "LWB"
                    
                    provider_data = {
                        "code": provider_code,
                        "name": biller.get("name"),
                        "type": "utility",
                        "paychangu_biller_id": biller.get("biller_id"),
                        "validation_required": biller.get("validation_required", False),
                        "is_active": True,
                        "account_label": biller.get("input", {}).get("label", "Account Number"),
                        "account_placeholder": biller.get("input", {}).get("placeholder", "Enter account number")
                    }
                    
                    await db.providers.update_one(
                        {"code": provider_code},
                        {"$set": provider_data},
                        upsert=True
                    )
                    synced.append(provider_code)
            
            return {"success": True, "synced": synced, "count": len(synced)}
            
    except Exception as e:
        logger.error(f"Sync error: {e}")
        raise HTTPException(status_code=500, detail=str(e))

# ============== DASHBOARD ENDPOINTS ==============

@api_router.get("/dashboard/stats")
async def get_dashboard_stats(current_user: dict = Depends(get_current_user)):
    """Get dashboard statistics"""
    pipeline = [
        {"$match": {"user_id": current_user["id"], "status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}, "count": {"$sum": 1}}}
    ]
    
    result = await db.transactions.aggregate(pipeline).to_list(1)
    total_spent = result[0]["total"] if result else 0
    total_tokens = result[0]["count"] if result else 0
    
    recent = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(5).to_list(5)
    
    accounts_count = await db.saved_accounts.count_documents({"user_id": current_user["id"]})
    
    # Expiring subscriptions
    now = datetime.now(timezone.utc)
    future_date = now + timedelta(days=7)
    
    expiring_txs = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "expires_at": {"$ne": None},
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).to_list(100)
    
    expiring_soon = []
    for tx in expiring_txs:
        if tx.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(tx["expires_at"].replace("Z", "+00:00"))
                if now <= expiry <= future_date:
                    days_left = (expiry - now).days
                    expiring_soon.append({
                        "id": tx["id"],
                        "provider_code": tx["provider_code"],
                        "account_number": tx["account_number"],
                        "package_name": tx.get("package_name"),
                        "expires_at": tx["expires_at"],
                        "days_left": days_left
                    })
            except Exception:
                pass
    
    return {
        "total_spent": total_spent,
        "total_tokens": total_tokens,
        "saved_accounts": accounts_count,
        "recent_transactions": recent,
        "expiring_subscriptions": expiring_soon
    }

# ============== METER MONITORING ENDPOINTS ==============

# Malawi utility rates (approximate - for demo purposes)
UTILITY_RATES = {
    "ESCOM": {
        "name": "ESCOM Electricity",
        "unit": "kWh",
        "rate_per_kwh": 50.0,  # MWK per kWh (approximate)
        "tiers": [
            {"limit": 100, "rate": 33.20, "label": "Lifeline (0-100 kWh)"},
            {"limit": 200, "rate": 71.59, "label": "Domestic (101-200 kWh)"},
            {"limit": 500, "rate": 117.72, "label": "Standard (201-500 kWh)"},
            {"limit": None, "rate": 147.72, "label": "High Usage (>500 kWh)"}
        ],
        "fixed_charge": 275.0,  # Monthly fixed charge
        "tips": [
            "Switch off appliances when not in use",
            "Use energy-efficient LED bulbs",
            "Unplug devices to avoid phantom loads",
            "Consider prepaid to avoid surprise bills"
        ]
    },
    "LWB": {
        "name": "Lilongwe Water Board",
        "unit": "m³",
        "rate_per_unit": 500.0,  # MWK per cubic meter
        "tiers": [
            {"limit": 10, "rate": 350.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 600.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 850.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1500.0,
        "tips": [
            "Fix leaking taps immediately",
            "Use water-efficient fixtures",
            "Collect rainwater for gardening",
            "Monitor consumption to catch leaks early"
        ]
    },
    "BWB": {
        "name": "Blantyre Water Board",
        "unit": "m³",
        "rate_per_unit": 520.0,
        "tiers": [
            {"limit": 10, "rate": 360.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 620.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 880.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1600.0,
        "tips": [
            "Install water-saving devices",
            "Check for underground leaks",
            "Water plants in early morning or evening",
            "Take shorter showers"
        ]
    },
    "NRWB": {
        "name": "Northern Region Water Board",
        "unit": "m³",
        "rate_per_unit": 480.0,
        "tiers": [
            {"limit": 10, "rate": 330.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 580.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 820.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1400.0,
        "tips": [
            "Monitor your meter regularly",
            "Report leaks to the water board",
            "Use a bucket instead of hose for washing",
            "Install a water tank for backup"
        ]
    }
}

@api_router.get("/meters/dashboard/{account_number}")
async def get_meter_dashboard(
    account_number: str,
    current_user: dict = Depends(get_current_user)
):
    """Get comprehensive meter monitoring dashboard data"""
    
    # Get all transactions for this meter
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": account_number,
        "status": "success",
        "provider_code": {"$in": ["ESCOM", "LWB", "BWB", "NRWB"]}
    }, {"_id": 0}).sort("created_at", -1).to_list(100)
    
    if not transactions:
        raise HTTPException(status_code=404, detail="No transactions found for this meter")
    
    provider_code = transactions[0]["provider_code"]
    rates_info = UTILITY_RATES.get(provider_code, {})
    
    # Calculate totals and averages
    total_spent = sum(tx["amount"] for tx in transactions)
    total_units = sum(tx.get("token_units", 0) for tx in transactions)
    avg_purchase = total_spent / len(transactions) if transactions else 0
    
    # Monthly breakdown (last 12 months)
    monthly_data = {}
    for tx in transactions:
        try:
            tx_date = datetime.fromisoformat(tx["created_at"].replace("Z", "+00:00"))
            month_key = tx_date.strftime("%Y-%m")
            if month_key not in monthly_data:
                monthly_data[month_key] = {"amount": 0, "units": 0, "count": 0}
            monthly_data[month_key]["amount"] += tx["amount"]
            monthly_data[month_key]["units"] += tx.get("token_units", 0)
            monthly_data[month_key]["count"] += 1
        except Exception:
            pass
    
    # Sort and limit to 12 months
    sorted_months = sorted(monthly_data.items(), reverse=True)[:12]
    monthly_history = [
        {
            "month": k,
            "amount": v["amount"],
            "units": v["units"],
            "purchases": v["count"]
        }
        for k, v in reversed(sorted_months)
    ]
    
    # Calculate consumption trends
    if len(monthly_history) >= 2:
        recent_avg = sum(m["amount"] for m in monthly_history[-3:]) / min(3, len(monthly_history))
        older_avg = sum(m["amount"] for m in monthly_history[:-3]) / max(1, len(monthly_history) - 3) if len(monthly_history) > 3 else recent_avg
        trend_percentage = ((recent_avg - older_avg) / older_avg * 100) if older_avg > 0 else 0
    else:
        trend_percentage = 0
    
    # Postpaid estimation (for users on prepaid wanting to know postpaid equivalent)
    monthly_avg_units = total_units / max(1, len(monthly_data))
    estimated_postpaid = 0
    if rates_info.get("tiers"):
        remaining_units = monthly_avg_units
        for tier in rates_info["tiers"]:
            if tier["limit"] is None:
                estimated_postpaid += remaining_units * tier["rate"]
                break
            elif remaining_units > tier["limit"]:
                estimated_postpaid += tier["limit"] * tier["rate"]
                remaining_units -= tier["limit"]
            else:
                estimated_postpaid += remaining_units * tier["rate"]
                break
        estimated_postpaid += rates_info.get("fixed_charge", 0)
    
    # Get saved account details
    saved_account = await db.saved_accounts.find_one({
        "user_id": current_user["id"],
        "account_number": account_number
    }, {"_id": 0})
    
    return {
        "meter": {
            "account_number": account_number,
            "provider_code": provider_code,
            "provider_name": rates_info.get("name", provider_code),
            "nickname": saved_account.get("nickname") if saved_account else None,
            "location": saved_account.get("location") if saved_account else None
        },
        "summary": {
            "total_spent": total_spent,
            "total_units": round(total_units, 2),
            "total_purchases": len(transactions),
            "average_purchase": round(avg_purchase, 2),
            "unit_label": rates_info.get("unit", "units")
        },
        "trend": {
            "percentage": round(trend_percentage, 1),
            "direction": "up" if trend_percentage > 0 else "down" if trend_percentage < 0 else "stable"
        },
        "monthly_history": monthly_history,
        "rates": {
            "tiers": rates_info.get("tiers", []),
            "fixed_charge": rates_info.get("fixed_charge", 0),
            "currency": "MWK"
        },
        "postpaid_comparison": {
            "estimated_monthly_bill": round(estimated_postpaid, 2),
            "prepaid_monthly_avg": round(total_spent / max(1, len(monthly_data)), 2),
            "savings_with_prepaid": round(estimated_postpaid - (total_spent / max(1, len(monthly_data))), 2) if estimated_postpaid > 0 else 0,
            "note": "Prepaid customers avoid fixed charges and pay actual usage rates"
        },
        "tips": rates_info.get("tips", []),
        "recent_transactions": transactions[:5]
    }

@api_router.get("/meters/list")
async def list_user_meters(current_user: dict = Depends(get_current_user)):
    """List all utility meters with usage summary for current user"""
    
    # Get all utility transactions grouped by account number
    pipeline = [
        {
            "$match": {
                "user_id": current_user["id"],
                "status": "success",
                "provider_code": {"$in": ["ESCOM", "LWB", "BWB", "NRWB"]}
            }
        },
        {
            "$group": {
                "_id": {
                    "account_number": "$account_number",
                    "provider_code": "$provider_code"
                },
                "total_spent": {"$sum": "$amount"},
                "total_units": {"$sum": "$token_units"},
                "transaction_count": {"$sum": 1},
                "last_purchase": {"$max": "$created_at"}
            }
        },
        {"$sort": {"last_purchase": -1}}
    ]
    
    meter_stats = await db.transactions.aggregate(pipeline).to_list(100)
    
    # Get saved accounts
    saved_accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    saved_map = {a["account_number"]: a for a in saved_accounts}
    
    meters = []
    for stat in meter_stats:
        account_number = stat["_id"]["account_number"]
        provider_code = stat["_id"]["provider_code"]
        saved = saved_map.get(account_number, {})
        rates_info = UTILITY_RATES.get(provider_code, {})
        
        meters.append({
            "account_number": account_number,
            "provider_code": provider_code,
            "provider_name": rates_info.get("name", provider_code),
            "nickname": saved.get("nickname"),
            "location": saved.get("location"),
            "total_spent": stat["total_spent"],
            "total_units": round(stat.get("total_units") or 0, 2),
            "unit_label": rates_info.get("unit", "units"),
            "transaction_count": stat["transaction_count"],
            "last_purchase": stat["last_purchase"]
        })
    
    return {"meters": meters, "total": len(meters)}

@api_router.get("/meters/rates/{provider_code}")
async def get_utility_rates(provider_code: str):
    """Get rate information for a utility provider"""
    rates = UTILITY_RATES.get(provider_code.upper())
    if not rates:
        raise HTTPException(status_code=404, detail="Provider not found")
    return rates

# ============== PDF RECEIPT GENERATION ==============

def generate_receipt_pdf(transaction: dict, provider: dict, user: dict) -> io.BytesIO:
    """Generate a PDF receipt for a transaction"""
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(buffer, pagesize=A4, rightMargin=30, leftMargin=30, topMargin=30, bottomMargin=30)
    styles = getSampleStyleSheet()
    
    # Custom styles
    title_style = ParagraphStyle('Title', parent=styles['Heading1'], fontSize=24, alignment=TA_CENTER, spaceAfter=20)
    subtitle_style = ParagraphStyle('Subtitle', parent=styles['Normal'], fontSize=12, alignment=TA_CENTER, textColor=colors.grey)
    header_style = ParagraphStyle('Header', parent=styles['Heading2'], fontSize=14, spaceAfter=10, spaceBefore=20)
    
    elements = []
    
    # Header
    elements.append(Paragraph("My Utilities", title_style))
    elements.append(Paragraph("Transaction Receipt", subtitle_style))
    elements.append(Spacer(1, 20))
    elements.append(HRFlowable(width="100%", thickness=2, color=colors.HexColor("#8B5CF6")))
    elements.append(Spacer(1, 20))
    
    # Transaction Info
    tx_date = datetime.fromisoformat(transaction["created_at"].replace("Z", "+00:00"))
    
    info_data = [
        ["Reference:", transaction.get("reference", "N/A")],
        ["Date:", tx_date.strftime("%B %d, %Y at %I:%M %p")],
        ["Status:", transaction.get("status", "").upper()],
    ]
    
    info_table = Table(info_data, colWidths=[120, 350])
    info_table.setStyle(TableStyle([
        ('FONTNAME', (0, 0), (0, -1), 'Helvetica-Bold'),
        ('FONTSIZE', (0, 0), (-1, -1), 11),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 8),
        ('TEXTCOLOR', (1, 2), (1, 2), colors.green if transaction.get("status") == "success" else colors.red),
    ]))
    elements.append(info_table)
    elements.append(Spacer(1, 20))
    
    # Service Details
    elements.append(Paragraph("Service Details", header_style))
    elements.append(HRFlowable(width="100%", thickness=1, color=colors.lightgrey))
    
    service_type = "TV Subscription" if provider.get("type") == "tv" else "Utility Token"
    account_label = provider.get("account_label", "Meter Number")
    
    service_data = [
        ["Provider:", provider.get("name", transaction.get("provider_code"))],
        ["Service Type:", service_type],
        [f"{account_label}:", transaction.get("account_number", "N/A")],
    ]
    
    if transaction.get("package_name"):
        service_data.append(["Package:", transaction.get("package_name")])
    
    service_table = Table(service_data, colWidths=[120, 350])
    service_table.setStyle(TableStyle([
        ('FONTNAME', (0, 0), (0, -1), 'Helvetica-Bold'),
        ('FONTSIZE', (0, 0), (-1, -1), 11),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 8),
    ]))
    elements.append(service_table)
    elements.append(Spacer(1, 20))
    
    # Payment Details
    elements.append(Paragraph("Payment Details", header_style))
    elements.append(HRFlowable(width="100%", thickness=1, color=colors.lightgrey))
    
    payment_data = [
        ["Amount Paid:", f"MWK {transaction.get('amount', 0):,.2f}"],
        ["Payment Method:", "PayChangu"],
    ]
    
    if transaction.get("token_units"):
        unit_label = "Days" if provider.get("type") == "tv" else "kWh"
        payment_data.append(["Units Received:", f"{transaction.get('token_units')} {unit_label}"])
    
    payment_table = Table(payment_data, colWidths=[120, 350])
    payment_table.setStyle(TableStyle([
        ('FONTNAME', (0, 0), (0, -1), 'Helvetica-Bold'),
        ('FONTSIZE', (0, 0), (-1, -1), 11),
        ('BOTTOMPADDING', (0, 0), (-1, -1), 8),
        ('FONTNAME', (1, 0), (1, 0), 'Helvetica-Bold'),
        ('FONTSIZE', (1, 0), (1, 0), 14),
        ('TEXTCOLOR', (1, 0), (1, 0), colors.HexColor("#8B5CF6")),
    ]))
    elements.append(payment_table)
    elements.append(Spacer(1, 30))
    
    # Token/Confirmation Code
    if transaction.get("token") and transaction.get("status") == "success":
        elements.append(Paragraph("Your Token / Confirmation Code", header_style))
        
        token_style = ParagraphStyle('Token', parent=styles['Normal'], fontSize=20, alignment=TA_CENTER, 
                                     fontName='Courier-Bold', backColor=colors.HexColor("#F3F4F6"),
                                     borderPadding=15, spaceBefore=10, spaceAfter=10)
        elements.append(Paragraph(transaction.get("token"), token_style))
        
        if transaction.get("expires_at"):
            expiry = datetime.fromisoformat(transaction["expires_at"].replace("Z", "+00:00"))
            expiry_style = ParagraphStyle('Expiry', parent=styles['Normal'], fontSize=10, alignment=TA_CENTER, textColor=colors.grey)
            elements.append(Paragraph(f"Valid until: {expiry.strftime('%B %d, %Y')}", expiry_style))
    
    elements.append(Spacer(1, 40))
    
    # Footer
    footer_style = ParagraphStyle('Footer', parent=styles['Normal'], fontSize=9, alignment=TA_CENTER, textColor=colors.grey)
    elements.append(HRFlowable(width="100%", thickness=1, color=colors.lightgrey))
    elements.append(Spacer(1, 10))
    elements.append(Paragraph("Thank you for using My Utilities!", footer_style))
    elements.append(Paragraph(f"Customer: {user.get('full_name', 'N/A')} | Phone: {user.get('phone', 'N/A')}", footer_style))
    elements.append(Paragraph("For support, contact support@myutilities.mw", footer_style))
    
    doc.build(elements)
    buffer.seek(0)
    return buffer

@api_router.get("/transactions/{tx_id}/receipt")
async def download_receipt(tx_id: str, current_user: dict = Depends(get_current_user)):
    """Download transaction receipt as PDF"""
    tx = await db.transactions.find_one(
        {"id": tx_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    if not provider:
        provider = {"name": tx["provider_code"], "type": "utility"}
    
    pdf_buffer = generate_receipt_pdf(tx, provider, current_user)
    
    filename = f"receipt_{tx['reference']}.pdf"
    
    return StreamingResponse(
        pdf_buffer,
        media_type="application/pdf",
        headers={"Content-Disposition": f"attachment; filename={filename}"}
    )

# ============== PUSH NOTIFICATIONS ==============

@api_router.post("/notifications/subscribe")
async def subscribe_push_notifications(
    subscription: PushSubscription,
    current_user: dict = Depends(get_current_user)
):
    """Subscribe to push notifications"""
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "user_id": current_user["id"],
            "push_subscription": subscription.model_dump(),
            "payment_notifications": True,
            "expiry_notifications": True,
            "expiry_days_before": 3,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    return {"success": True, "message": "Push notifications enabled"}

@api_router.delete("/notifications/unsubscribe")
async def unsubscribe_push_notifications(current_user: dict = Depends(get_current_user)):
    """Unsubscribe from push notifications"""
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {"push_subscription": None}}
    )
    return {"success": True, "message": "Push notifications disabled"}

@api_router.get("/notifications/settings")
async def get_notification_settings(current_user: dict = Depends(get_current_user)):
    """Get notification settings"""
    settings = await db.notification_settings.find_one(
        {"user_id": current_user["id"]},
        {"_id": 0}
    )
    return settings or {
        "user_id": current_user["id"],
        "push_subscription": None,
        "payment_notifications": True,
        "expiry_notifications": True,
        "expiry_days_before": 3
    }

@api_router.put("/notifications/settings")
async def update_notification_settings(
    payment_notifications: bool = True,
    expiry_notifications: bool = True,
    expiry_days_before: int = 3,
    current_user: dict = Depends(get_current_user)
):
    """Update notification preferences"""
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "payment_notifications": payment_notifications,
            "expiry_notifications": expiry_notifications,
            "expiry_days_before": expiry_days_before,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    return {"success": True}

# Store notifications for users (in-app notifications)
@api_router.get("/notifications")
async def get_notifications(
    limit: int = 20,
    current_user: dict = Depends(get_current_user)
):
    """Get user notifications"""
    notifications = await db.notifications.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    unread_count = await db.notifications.count_documents({
        "user_id": current_user["id"],
        "read": False
    })
    
    return {"notifications": notifications, "unread_count": unread_count}

@api_router.put("/notifications/{notification_id}/read")
async def mark_notification_read(
    notification_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Mark notification as read"""
    await db.notifications.update_one(
        {"id": notification_id, "user_id": current_user["id"]},
        {"$set": {"read": True}}
    )
    return {"success": True}

@api_router.put("/notifications/read-all")
async def mark_all_notifications_read(current_user: dict = Depends(get_current_user)):
    """Mark all notifications as read"""
    await db.notifications.update_many(
        {"user_id": current_user["id"]},
        {"$set": {"read": True}}
    )
    return {"success": True}

async def create_notification(user_id: str, title: str, message: str, notification_type: str, data: dict = None):
    """Create a notification for a user"""
    notification = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "title": title,
        "message": message,
        "type": notification_type,  # payment_success, payment_failed, subscription_expiring, subscription_expired
        "data": data or {},
        "read": False,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.notifications.insert_one(notification)
    return notification

# ============== TV SUBSCRIPTION MONITORING ==============

@api_router.get("/subscriptions/dashboard")
async def get_subscriptions_dashboard(current_user: dict = Depends(get_current_user)):
    """Get TV subscription monitoring dashboard"""
    
    # Get all TV transactions for this user
    tv_transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).sort("created_at", -1).to_list(500)
    
    if not tv_transactions:
        return {
            "subscriptions": [],
            "total_spent": 0,
            "active_count": 0,
            "expiring_soon": [],
            "expired": []
        }
    
    # Group by account number
    accounts = {}
    for tx in tv_transactions:
        acc_key = f"{tx['provider_code']}_{tx['account_number']}"
        if acc_key not in accounts:
            accounts[acc_key] = {
                "provider_code": tx["provider_code"],
                "account_number": tx["account_number"],
                "transactions": [],
                "total_spent": 0,
                "current_package": None,
                "expires_at": None,
                "status": "expired"
            }
        accounts[acc_key]["transactions"].append(tx)
        accounts[acc_key]["total_spent"] += tx["amount"]
    
    now = datetime.now(timezone.utc)
    subscriptions = []
    expiring_soon = []
    expired = []
    active_count = 0
    
    for acc_key, acc_data in accounts.items():
        # Find the most recent transaction with expiry
        latest_with_expiry = None
        for tx in acc_data["transactions"]:
            if tx.get("expires_at"):
                if not latest_with_expiry or tx["created_at"] > latest_with_expiry["created_at"]:
                    latest_with_expiry = tx
        
        if latest_with_expiry and latest_with_expiry.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(latest_with_expiry["expires_at"].replace("Z", "+00:00"))
                acc_data["expires_at"] = latest_with_expiry["expires_at"]
                acc_data["current_package"] = latest_with_expiry.get("package_name")
                
                days_left = (expiry - now).days
                
                if days_left < 0:
                    acc_data["status"] = "expired"
                    acc_data["days_left"] = 0
                    expired.append(acc_data)
                elif days_left <= 7:
                    acc_data["status"] = "expiring_soon"
                    acc_data["days_left"] = days_left
                    expiring_soon.append(acc_data)
                    active_count += 1
                else:
                    acc_data["status"] = "active"
                    acc_data["days_left"] = days_left
                    active_count += 1
            except Exception:
                acc_data["status"] = "unknown"
                acc_data["days_left"] = None
        
        # Get saved account nickname
        saved_account = await db.saved_accounts.find_one({
            "user_id": current_user["id"],
            "account_number": acc_data["account_number"]
        }, {"_id": 0})
        
        acc_data["nickname"] = saved_account.get("nickname") if saved_account else None
        acc_data["subscription_count"] = len(acc_data["transactions"])
        acc_data["recent_transactions"] = acc_data["transactions"][:5]
        del acc_data["transactions"]  # Don't return all transactions
        
        subscriptions.append(acc_data)
    
    # Sort by status (active first, then expiring, then expired)
    status_order = {"active": 0, "expiring_soon": 1, "expired": 2, "unknown": 3}
    subscriptions.sort(key=lambda x: (status_order.get(x["status"], 4), -(x.get("days_left") or 0)))
    
    total_spent = sum(s["total_spent"] for s in subscriptions)
    
    # Monthly breakdown
    monthly_data = {}
    for tx in tv_transactions:
        try:
            tx_date = datetime.fromisoformat(tx["created_at"].replace("Z", "+00:00"))
            month_key = tx_date.strftime("%Y-%m")
            if month_key not in monthly_data:
                monthly_data[month_key] = {"amount": 0, "count": 0}
            monthly_data[month_key]["amount"] += tx["amount"]
            monthly_data[month_key]["count"] += 1
        except Exception:
            pass
    
    sorted_months = sorted(monthly_data.items(), reverse=True)[:12]
    monthly_history = [
        {"month": k, "amount": v["amount"], "purchases": v["count"]}
        for k, v in reversed(sorted_months)
    ]
    
    return {
        "subscriptions": subscriptions,
        "total_spent": total_spent,
        "active_count": active_count,
        "expiring_soon": expiring_soon,
        "expired": expired,
        "monthly_history": monthly_history,
        "provider_breakdown": {
            "DSTV": sum(1 for s in subscriptions if s["provider_code"] == "DSTV"),
            "GOTV": sum(1 for s in subscriptions if s["provider_code"] == "GOTV")
        }
    }

@api_router.get("/subscriptions/{account_number}/history")
async def get_subscription_history(
    account_number: str,
    current_user: dict = Depends(get_current_user)
):
    """Get detailed history for a specific TV subscription"""
    
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": account_number,
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).sort("created_at", -1).to_list(100)
    
    if not transactions:
        raise HTTPException(status_code=404, detail="No subscription history found")
    
    provider_code = transactions[0]["provider_code"]
    provider = await db.providers.find_one({"code": provider_code}, {"_id": 0})
    
    # Calculate stats
    total_spent = sum(tx["amount"] for tx in transactions)
    successful = [tx for tx in transactions if tx["status"] == "success"]
    
    # Package distribution
    package_counts = {}
    for tx in successful:
        pkg = tx.get("package_name", "Unknown")
        package_counts[pkg] = package_counts.get(pkg, 0) + 1
    
    # Most used package
    most_used_package = max(package_counts.items(), key=lambda x: x[1])[0] if package_counts else None
    
    # Average subscription duration (days between renewals)
    renewal_gaps = []
    for i in range(len(successful) - 1):
        try:
            date1 = datetime.fromisoformat(successful[i]["created_at"].replace("Z", "+00:00"))
            date2 = datetime.fromisoformat(successful[i+1]["created_at"].replace("Z", "+00:00"))
            gap = (date1 - date2).days
            if 0 < gap < 90:  # Reasonable gap
                renewal_gaps.append(gap)
        except Exception:
            pass
    
    avg_renewal_days = sum(renewal_gaps) / len(renewal_gaps) if renewal_gaps else 30
    
    # Current status
    current_status = "expired"
    days_left = 0
    if successful and successful[0].get("expires_at"):
        try:
            expiry = datetime.fromisoformat(successful[0]["expires_at"].replace("Z", "+00:00"))
            now = datetime.now(timezone.utc)
            days_left = (expiry - now).days
            if days_left > 7:
                current_status = "active"
            elif days_left >= 0:
                current_status = "expiring_soon"
            else:
                current_status = "expired"
                days_left = 0
        except Exception:
            pass
    
    return {
        "account_number": account_number,
        "provider_code": provider_code,
        "provider_name": provider.get("name") if provider else provider_code,
        "packages_available": provider.get("packages", []) if provider else [],
        "stats": {
            "total_spent": total_spent,
            "total_renewals": len(successful),
            "most_used_package": most_used_package,
            "package_distribution": package_counts,
            "avg_renewal_days": round(avg_renewal_days),
            "current_status": current_status,
            "days_left": days_left,
            "current_package": successful[0].get("package_name") if successful else None,
            "expires_at": successful[0].get("expires_at") if successful else None
        },
        "transactions": transactions[:20],
        "renewal_recommendation": f"Based on your history, you typically renew every {round(avg_renewal_days)} days"
    }

# ============== SUBSCRIPTION EXPIRY CHECK (Background Task) ==============

async def check_expiring_subscriptions():
    """Check for expiring subscriptions and create notifications"""
    now = datetime.now(timezone.utc)
    
    # Get all notification settings
    settings_list = await db.notification_settings.find(
        {"expiry_notifications": True},
        {"_id": 0}
    ).to_list(1000)
    
    for settings in settings_list:
        user_id = settings["user_id"]
        days_before = settings.get("expiry_days_before", 3)
        
        # Find TV transactions that will expire within X days
        expiring = await db.transactions.find({
            "user_id": user_id,
            "status": "success",
            "provider_code": {"$in": ["DSTV", "GOTV"]},
            "expires_at": {"$ne": None}
        }, {"_id": 0}).sort("created_at", -1).to_list(100)
        
        # Get the latest transaction per account
        accounts_checked = set()
        for tx in expiring:
            acc_key = f"{tx['provider_code']}_{tx['account_number']}"
            if acc_key in accounts_checked:
                continue
            accounts_checked.add(acc_key)
            
            if not tx.get("expires_at"):
                continue
                
            try:
                expiry = datetime.fromisoformat(tx["expires_at"].replace("Z", "+00:00"))
                days_left = (expiry - now).days
                
                # Check if we should notify
                if 0 <= days_left <= days_before:
                    # Check if we already sent a notification recently
                    recent_notification = await db.notifications.find_one({
                        "user_id": user_id,
                        "type": "subscription_expiring",
                        "data.account_number": tx["account_number"],
                        "created_at": {"$gte": (now - timedelta(days=1)).isoformat()}
                    })
                    
                    if not recent_notification:
                        await create_notification(
                            user_id=user_id,
                            title=f"{tx['provider_code']} Subscription Expiring",
                            message=f"Your {tx.get('package_name', tx['provider_code'])} subscription for {tx['account_number']} expires in {days_left} day{'s' if days_left != 1 else ''}. Renew now to avoid interruption.",
                            notification_type="subscription_expiring",
                            data={
                                "provider_code": tx["provider_code"],
                                "account_number": tx["account_number"],
                                "package_name": tx.get("package_name"),
                                "expires_at": tx["expires_at"],
                                "days_left": days_left
                            }
                        )
                
                elif days_left < 0:
                    # Subscription expired
                    recent_notification = await db.notifications.find_one({
                        "user_id": user_id,
                        "type": "subscription_expired",
                        "data.account_number": tx["account_number"],
                        "created_at": {"$gte": (now - timedelta(days=7)).isoformat()}
                    })
                    
                    if not recent_notification:
                        await create_notification(
                            user_id=user_id,
                            title=f"{tx['provider_code']} Subscription Expired",
                            message=f"Your {tx.get('package_name', tx['provider_code'])} subscription for {tx['account_number']} has expired. Renew now to restore your service.",
                            notification_type="subscription_expired",
                            data={
                                "provider_code": tx["provider_code"],
                                "account_number": tx["account_number"],
                                "package_name": tx.get("package_name"),
                                "expires_at": tx["expires_at"]
                            }
                        )
            except Exception:
                pass

@api_router.post("/admin/check-expiring-subscriptions")
async def trigger_expiry_check(
    background_tasks: BackgroundTasks,
    admin_user: dict = Depends(get_admin_user)
):
    """Manually trigger subscription expiry check (admin only)"""
    background_tasks.add_task(check_expiring_subscriptions)
    return {"success": True, "message": "Expiry check triggered"}

# ============== REAL-TIME METER MONITORING ==============

@api_router.get("/monitoring/meters")
async def get_monitored_meters(current_user: dict = Depends(get_current_user)):
    """Get all meters being monitored by the user"""
    meters = await db.meter_readings.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("reading_date", -1).to_list(100)
    
    # Get unique meters with latest readings
    unique_meters = {}
    for meter in meters:
        key = f"{meter['meter_number']}_{meter['provider_code']}"
        if key not in unique_meters:
            unique_meters[key] = meter
    
    return list(unique_meters.values())

@api_router.post("/monitoring/meters/add")
async def add_meter_for_monitoring(
    meter_number: str,
    provider_code: str,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter for real-time monitoring"""
    # Check if already monitoring
    existing = await db.meter_readings.find_one({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "provider_code": provider_code
    })
    
    if existing:
        return {"success": True, "message": "Meter already being monitored"}
    
    # Create initial reading entry
    reading = MeterReading(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=0,
        balance_units=0,
        balance_amount=0
    )
    
    await db.meter_readings.insert_one(reading.model_dump())
    
    return {"success": True, "message": "Meter added for monitoring", "meter": reading.model_dump()}

@api_router.post("/monitoring/meters/{meter_number}/reading")
async def update_meter_reading(
    meter_number: str,
    provider_code: str,
    current_reading: float,
    balance_units: Optional[float] = None,
    balance_amount: Optional[float] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update meter reading manually or via API"""
    # Get previous reading
    previous = await db.meter_readings.find_one(
        {"user_id": current_user["id"], "meter_number": meter_number, "provider_code": provider_code},
        {"_id": 0},
        sort=[("reading_date", -1)]
    )
    
    previous_reading = previous["current_reading"] if previous else 0
    units_used = current_reading - previous_reading if previous_reading > 0 else 0
    
    # Calculate daily average from history
    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    history = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "reading_date": {"$gte": week_ago}
    }).to_list(100)
    
    daily_average = 0
    if len(history) > 1:
        total_units = sum(r.get("units_used", 0) for r in history if r.get("units_used"))
        days = max(1, len(history))
        daily_average = total_units / days
    
    # Estimate days remaining
    estimated_days = None
    if balance_units and daily_average > 0:
        estimated_days = int(balance_units / daily_average)
    
    reading = MeterReading(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=current_reading,
        previous_reading=previous_reading,
        units_used=units_used,
        balance_units=balance_units,
        balance_amount=balance_amount,
        daily_average=round(daily_average, 2),
        estimated_days_remaining=estimated_days
    )
    
    await db.meter_readings.insert_one(reading.model_dump())
    
    # Check alerts
    await check_meter_alerts(current_user["id"], meter_number, balance_units, daily_average)
    
    return {"success": True, "reading": reading.model_dump()}

@api_router.get("/monitoring/meters/{meter_number}/history")
async def get_meter_history(
    meter_number: str,
    provider_code: str,
    period: str = "week",  # week, month, year
    current_user: dict = Depends(get_current_user)
):
    """Get meter usage history"""
    if period == "week":
        start_date = datetime.now(timezone.utc) - timedelta(days=7)
    elif period == "month":
        start_date = datetime.now(timezone.utc) - timedelta(days=30)
    else:
        start_date = datetime.now(timezone.utc) - timedelta(days=365)
    
    readings = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "provider_code": provider_code,
        "reading_date": {"$gte": start_date.isoformat()}
    }, {"_id": 0}).sort("reading_date", 1).to_list(1000)
    
    # Calculate statistics
    total_units = sum(r.get("units_used", 0) for r in readings if r.get("units_used"))
    avg_daily = total_units / max(1, len(readings))
    
    # Find peak usage
    peak_usage = max(readings, key=lambda x: x.get("units_used", 0)) if readings else None
    
    return {
        "readings": readings,
        "statistics": {
            "total_units_consumed": round(total_units, 2),
            "average_daily_usage": round(avg_daily, 2),
            "peak_usage": peak_usage,
            "reading_count": len(readings)
        }
    }

@api_router.post("/monitoring/alerts")
async def create_meter_alert(
    meter_number: str,
    alert_type: str,  # low_balance, high_usage
    threshold: float,
    current_user: dict = Depends(get_current_user)
):
    """Create an alert for a meter"""
    alert = MeterAlert(
        user_id=current_user["id"],
        meter_number=meter_number,
        alert_type=alert_type,
        threshold=threshold
    )
    
    await db.meter_alerts.update_one(
        {"user_id": current_user["id"], "meter_number": meter_number, "alert_type": alert_type},
        {"$set": alert.model_dump()},
        upsert=True
    )
    
    return {"success": True, "alert": alert.model_dump()}

@api_router.get("/monitoring/alerts")
async def get_meter_alerts(current_user: dict = Depends(get_current_user)):
    """Get all meter alerts for user"""
    alerts = await db.meter_alerts.find(
        {"user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(100)
    return alerts

@api_router.get("/monitoring/dashboard")
async def get_monitoring_dashboard(current_user: dict = Depends(get_current_user)):
    """Get comprehensive meter monitoring dashboard"""
    # Get all monitored meters with latest readings
    pipeline = [
        {"$match": {"user_id": current_user["id"]}},
        {"$sort": {"reading_date": -1}},
        {"$group": {
            "_id": {"meter_number": "$meter_number", "provider_code": "$provider_code"},
            "latest": {"$first": "$$ROOT"}
        }}
    ]
    
    results = await db.meter_readings.aggregate(pipeline).to_list(100)
    meters = [r["latest"] for r in results]
    
    # Remove MongoDB _id
    for m in meters:
        m.pop("_id", None)
    
    # Get active alerts
    alerts = await db.meter_alerts.find(
        {"user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(100)
    
    # Get recent transactions for these meters
    meter_numbers = [m["meter_number"] for m in meters]
    recent_transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": {"$in": meter_numbers},
        "status": "completed"
    }, {"_id": 0}).sort("created_at", -1).limit(10).to_list(10)
    
    # Calculate totals
    total_balance = sum(m.get("balance_amount", 0) or 0 for m in meters)
    low_balance_meters = [m for m in meters if (m.get("balance_units", 0) or 0) < 50]
    
    return {
        "meters": meters,
        "alerts": alerts,
        "recent_transactions": recent_transactions,
        "summary": {
            "total_meters": len(meters),
            "total_balance": total_balance,
            "low_balance_count": len(low_balance_meters),
            "low_balance_meters": low_balance_meters
        }
    }

async def check_meter_alerts(user_id: str, meter_number: str, balance_units: float, daily_average: float):
    """Check and trigger meter alerts"""
    alerts = await db.meter_alerts.find({
        "user_id": user_id,
        "meter_number": meter_number,
        "is_active": True
    }).to_list(10)
    
    for alert in alerts:
        triggered = False
        message = ""
        
        if alert["alert_type"] == "low_balance" and balance_units and balance_units < alert["threshold"]:
            triggered = True
            message = f"Low balance alert: {balance_units} units remaining (threshold: {alert['threshold']})"
        elif alert["alert_type"] == "high_usage" and daily_average and daily_average > alert["threshold"]:
            triggered = True
            message = f"High usage alert: {daily_average} units/day (threshold: {alert['threshold']})"
        
        if triggered:
            # Create notification
            notification = {
                "id": str(uuid.uuid4()),
                "user_id": user_id,
                "type": "meter_alert",
                "title": f"Meter Alert: {meter_number}",
                "message": message,
                "data": {"meter_number": meter_number, "alert_type": alert["alert_type"]},
                "is_read": False,
                "created_at": datetime.now(timezone.utc).isoformat()
            }
            await db.notifications.insert_one(notification)
            
            # Update alert last triggered
            await db.meter_alerts.update_one(
                {"_id": alert["_id"]},
                {"$set": {"last_triggered": datetime.now(timezone.utc).isoformat()}}
            )

# ============== ORGANIZATION & CHEQUE PAYMENTS ==============

@api_router.post("/organizations/register")
async def register_organization(
    request: RegisterOrganization,
    current_user: dict = Depends(get_current_user)
):
    """Register a new organization for cheque payments"""
    # Check if organization already exists
    existing = await db.organizations.find_one({
        "$or": [
            {"registration_number": request.registration_number},
            {"contact_email": request.contact_email}
        ]
    })
    
    if existing:
        raise HTTPException(status_code=400, detail="Organization already registered")
    
    org = Organization(
        name=request.name,
        registration_number=request.registration_number,
        tax_id=request.tax_id,
        address=request.address,
        city=request.city,
        contact_person=request.contact_person,
        contact_phone=request.contact_phone,
        contact_email=request.contact_email,
        bank_name=request.bank_name,
        bank_account=request.bank_account
    )
    
    org_data = org.model_dump()
    org_data["created_by"] = current_user["id"]
    org_data["admin_users"] = [current_user["id"]]
    
    await db.organizations.insert_one(org_data)
    
    return {"success": True, "message": "Organization registered, pending approval", "organization": org_data}

@api_router.get("/organizations/my")
async def get_my_organizations(current_user: dict = Depends(get_current_user)):
    """Get organizations user belongs to"""
    orgs = await db.organizations.find(
        {"admin_users": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return orgs

@api_router.get("/organizations/{org_id}")
async def get_organization(org_id: str, current_user: dict = Depends(get_current_user)):
    """Get organization details"""
    org = await db.organizations.find_one({"id": org_id}, {"_id": 0})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    # Get meters
    meters = await db.organization_meters.find(
        {"organization_id": org_id, "is_active": True},
        {"_id": 0}
    ).to_list(1000)
    
    # Get pending cheque requests
    pending_requests = await db.cheque_requests.find(
        {"organization_id": org_id, "status": {"$in": ["pending", "approved", "processing"]}},
        {"_id": 0}
    ).to_list(100)
    
    # Get recent invoices
    invoices = await db.organization_invoices.find(
        {"organization_id": org_id},
        {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    return {
        "organization": org,
        "meters": meters,
        "pending_requests": pending_requests,
        "recent_invoices": invoices
    }

@api_router.post("/organizations/{org_id}/meters")
async def add_organization_meter(
    org_id: str,
    request: AddOrganizationMeter,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter to organization"""
    org = await db.organizations.find_one({"id": org_id, "admin_users": current_user["id"]})
    if not org:
        raise HTTPException(status_code=403, detail="Not authorized for this organization")
    
    # Check if meter already added
    existing = await db.organization_meters.find_one({
        "organization_id": org_id,
        "meter_number": request.meter_number
    })
    
    if existing:
        raise HTTPException(status_code=400, detail="Meter already added to organization")
    
    meter = OrganizationMeter(
        organization_id=org_id,
        meter_number=request.meter_number,
        provider_code=request.provider_code,
        meter_type=request.meter_type,
        location_name=request.location_name,
        address=request.address
    )
    
    await db.organization_meters.insert_one(meter.model_dump())
    
    return {"success": True, "meter": meter.model_dump()}

@api_router.post("/organizations/{org_id}/cheque-request")
async def create_cheque_payment_request(
    org_id: str,
    request: CreateChequeRequest,
    current_user: dict = Depends(get_current_user)
):
    """Create a cheque payment request for multiple meters"""
    org = await db.organizations.find_one({"id": org_id, "admin_users": current_user["id"]})
    if not org:
        raise HTTPException(status_code=403, detail="Not authorized for this organization")
    
    if org["status"] != "approved":
        raise HTTPException(status_code=400, detail="Organization not yet approved for cheque payments")
    
    # Calculate total
    total_amount = sum(m["amount"] for m in request.meters)
    
    # Check credit limit
    if org.get("credit_limit", 0) > 0 and (org.get("current_balance", 0) + total_amount) > org["credit_limit"]:
        raise HTTPException(status_code=400, detail="Exceeds organization credit limit")
    
    cheque_request = ChequePaymentRequest(
        organization_id=org_id,
        meters=request.meters,
        total_amount=total_amount,
        cheque_number=request.cheque_number,
        cheque_date=request.cheque_date,
        bank_name=request.bank_name,
        notes=request.notes,
        submitted_by=current_user["id"]
    )
    
    await db.cheque_requests.insert_one(cheque_request.model_dump())
    
    # Create notification for admins
    admin_users = await db.users.find({"is_admin": True}).to_list(100)
    for admin in admin_users:
        notification = {
            "id": str(uuid.uuid4()),
            "user_id": admin["id"],
            "type": "cheque_request",
            "title": "New Cheque Payment Request",
            "message": f"{org['name']} submitted a cheque payment request for MWK {total_amount:,.0f}",
            "data": {"request_id": cheque_request.id, "organization_id": org_id},
            "is_read": False,
            "created_at": datetime.now(timezone.utc).isoformat()
        }
        await db.notifications.insert_one(notification)
    
    return {"success": True, "request": cheque_request.model_dump()}

@api_router.get("/organizations/{org_id}/cheque-requests")
async def get_organization_cheque_requests(
    org_id: str,
    status: Optional[str] = None,
    current_user: dict = Depends(get_current_user)
):
    """Get cheque payment requests for organization"""
    query = {"organization_id": org_id}
    if status:
        query["status"] = status
    
    requests = await db.cheque_requests.find(query, {"_id": 0}).sort("created_at", -1).to_list(100)
    return requests

@api_router.put("/admin/cheque-requests/{request_id}/approve")
async def approve_cheque_request(
    request_id: str,
    request: ApproveChequeRequest,
    admin_user: dict = Depends(get_admin_user)
):
    """Approve or reject a cheque payment request (admin only)"""
    cheque_req = await db.cheque_requests.find_one({"id": request_id})
    if not cheque_req:
        raise HTTPException(status_code=404, detail="Request not found")
    
    if cheque_req["status"] != "pending":
        raise HTTPException(status_code=400, detail="Request already processed")
    
    if request.approved:
        await db.cheque_requests.update_one(
            {"id": request_id},
            {"$set": {
                "status": "approved",
                "approved_by": admin_user["id"],
                "approved_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        
        # Create invoice
        org = await db.organizations.find_one({"id": cheque_req["organization_id"]})
        due_date = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
        
        invoice = OrganizationInvoice(
            organization_id=cheque_req["organization_id"],
            cheque_request_id=request_id,
            meters=cheque_req["meters"],
            subtotal=cheque_req["total_amount"],
            total_amount=cheque_req["total_amount"],
            due_date=due_date
        )
        
        await db.organization_invoices.insert_one(invoice.model_dump())
        
        # Update organization balance
        await db.organizations.update_one(
            {"id": cheque_req["organization_id"]},
            {"$inc": {"current_balance": cheque_req["total_amount"]}}
        )
        
        return {"success": True, "message": "Request approved", "invoice": invoice.model_dump()}
    else:
        await db.cheque_requests.update_one(
            {"id": request_id},
            {"$set": {
                "status": "rejected",
                "rejection_reason": request.rejection_reason,
                "approved_by": admin_user["id"],
                "approved_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        
        return {"success": True, "message": "Request rejected"}

@api_router.put("/admin/cheque-requests/{request_id}/process")
async def process_cheque_request(
    request_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Process an approved cheque payment request - generate tokens (admin only)"""
    cheque_req = await db.cheque_requests.find_one({"id": request_id})
    if not cheque_req:
        raise HTTPException(status_code=404, detail="Request not found")
    
    if cheque_req["status"] != "approved":
        raise HTTPException(status_code=400, detail="Request not approved")
    
    # Process each meter payment
    tokens_generated = []
    for meter in cheque_req["meters"]:
        # Generate token (in production, this would call the actual utility API)
        token = generate_token()
        
        # Create transaction record
        tx = TransactionRecord(
            user_id=cheque_req["submitted_by"],
            provider_code=meter["provider_code"],
            account_number=meter["meter_number"],
            amount=meter["amount"],
            status="completed",
            token=token,
            reference=f"CHQ-{cheque_req['request_number']}"
        )
        tx_data = tx.model_dump()
        tx_data["organization_id"] = cheque_req["organization_id"]
        tx_data["cheque_request_id"] = request_id
        tx_data["completed_at"] = datetime.now(timezone.utc).isoformat()
        
        await db.transactions.insert_one(tx_data)
        
        tokens_generated.append({
            "meter_number": meter["meter_number"],
            "provider_code": meter["provider_code"],
            "amount": meter["amount"],
            "token": token
        })
    
    # Update request status
    await db.cheque_requests.update_one(
        {"id": request_id},
        {"$set": {
            "status": "completed",
            "processed_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    # Create notification for organization
    org = await db.organizations.find_one({"id": cheque_req["organization_id"]})
    org_admins = org.get("admin_users", [])
    for admin_id in org_admins:
        notification = {
            "id": str(uuid.uuid4()),
            "user_id": admin_id,
            "type": "cheque_processed",
            "title": "Cheque Payment Processed",
            "message": f"Your cheque payment request {cheque_req['request_number']} has been processed. {len(tokens_generated)} tokens generated.",
            "data": {"request_id": request_id, "tokens": tokens_generated},
            "is_read": False,
            "created_at": datetime.now(timezone.utc).isoformat()
        }
        await db.notifications.insert_one(notification)
    
    return {"success": True, "tokens": tokens_generated}

@api_router.get("/admin/cheque-requests")
async def get_all_cheque_requests(
    status: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all cheque payment requests (admin only)"""
    query = {}
    if status:
        query["status"] = status
    
    requests = await db.cheque_requests.find(query, {"_id": 0}).sort("created_at", -1).to_list(100)
    
    # Enrich with organization info
    for req in requests:
        org = await db.organizations.find_one({"id": req["organization_id"]}, {"_id": 0, "name": 1, "contact_person": 1})
        req["organization"] = org
    
    return requests

@api_router.get("/admin/organizations")
async def get_all_organizations(
    status: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all organizations (admin only)"""
    query = {}
    if status:
        query["status"] = status
    
    orgs = await db.organizations.find(query, {"_id": 0}).sort("created_at", -1).to_list(100)
    return orgs

@api_router.put("/admin/organizations/{org_id}/approve")
async def approve_organization(
    org_id: str,
    approved: bool,
    credit_limit: float = 0,
    admin_user: dict = Depends(get_admin_user)
):
    """Approve or reject organization registration (admin only)"""
    org = await db.organizations.find_one({"id": org_id})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    if approved:
        await db.organizations.update_one(
            {"id": org_id},
            {"$set": {
                "status": "approved",
                "credit_limit": credit_limit,
                "approved_by": admin_user["id"],
                "approved_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        message = "Organization approved"
    else:
        await db.organizations.update_one(
            {"id": org_id},
            {"$set": {
                "status": "rejected",
                "approved_by": admin_user["id"],
                "approved_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        message = "Organization rejected"
    
    return {"success": True, "message": message}

# ============== SMART AUTOMATION APIs ==============

@api_router.post("/automation/auto-pay-rules")
async def create_auto_pay_rule(
    meter_number: str,
    provider_code: str,
    rule_name: str,
    trigger_type: str,
    payment_amount: float,
    balance_threshold: Optional[float] = None,
    schedule_day: Optional[int] = None,
    max_monthly_spend: Optional[float] = None,
    current_user: dict = Depends(get_current_user)
):
    """Create an auto-pay rule for a meter"""
    rule = AutoPayRule(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        rule_name=rule_name,
        trigger_type=trigger_type,
        payment_amount=payment_amount,
        balance_threshold=balance_threshold,
        schedule_day=schedule_day,
        max_monthly_spend=max_monthly_spend
    )
    
    await db.auto_pay_rules.insert_one(rule.model_dump())
    
    return {"success": True, "rule": rule.model_dump()}

@api_router.get("/automation/auto-pay-rules")
async def get_auto_pay_rules(current_user: dict = Depends(get_current_user)):
    """Get all auto-pay rules for user"""
    rules = await db.auto_pay_rules.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return rules

@api_router.put("/automation/auto-pay-rules/{rule_id}/toggle")
async def toggle_auto_pay_rule(rule_id: str, current_user: dict = Depends(get_current_user)):
    """Enable/disable an auto-pay rule"""
    rule = await db.auto_pay_rules.find_one({"id": rule_id, "user_id": current_user["id"]})
    if not rule:
        raise HTTPException(status_code=404, detail="Rule not found")
    
    new_status = not rule.get("is_active", True)
    await db.auto_pay_rules.update_one(
        {"id": rule_id},
        {"$set": {"is_active": new_status}}
    )
    
    return {"success": True, "is_active": new_status}

@api_router.delete("/automation/auto-pay-rules/{rule_id}")
async def delete_auto_pay_rule(rule_id: str, current_user: dict = Depends(get_current_user)):
    """Delete an auto-pay rule"""
    result = await db.auto_pay_rules.delete_one({"id": rule_id, "user_id": current_user["id"]})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Rule not found")
    return {"success": True}

@api_router.get("/automation/predictions/{meter_number}")
async def get_bill_prediction(
    meter_number: str,
    provider_code: str,
    current_user: dict = Depends(get_current_user)
):
    """Get AI-powered bill prediction based on usage patterns"""
    # Get historical transactions
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": meter_number,
        "status": "completed"
    }).sort("created_at", -1).limit(12).to_list(12)
    
    # Get meter readings
    readings = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number
    }).sort("reading_date", -1).limit(30).to_list(30)
    
    if not transactions and not readings:
        return {
            "has_prediction": False,
            "message": "Not enough data for prediction. Make a few payments first."
        }
    
    # Calculate trends
    amounts = [t["amount"] for t in transactions if t.get("amount")]
    avg_amount = sum(amounts) / len(amounts) if amounts else 0
    
    # Simple trend analysis
    if len(amounts) >= 3:
        recent_avg = sum(amounts[:3]) / 3
        older_avg = sum(amounts[3:6]) / 3 if len(amounts) >= 6 else recent_avg
        trend = "increasing" if recent_avg > older_avg * 1.1 else "decreasing" if recent_avg < older_avg * 0.9 else "stable"
    else:
        trend = "stable"
    
    # Calculate prediction
    if trend == "increasing":
        predicted = avg_amount * 1.15
        factors = ["Usage trend is increasing", "Consider checking for energy leaks"]
    elif trend == "decreasing":
        predicted = avg_amount * 0.9
        factors = ["Great job! Your usage is decreasing", "Keep up the good habits"]
    else:
        predicted = avg_amount
        factors = ["Usage is stable", "No significant changes detected"]
    
    # Seasonal adjustment (rough estimate)
    month = datetime.now().month
    if month in [6, 7, 8]:  # Winter in Southern Hemisphere
        predicted *= 1.1
        factors.append("Seasonal increase expected (winter)")
    elif month in [11, 12, 1, 2]:  # Summer
        predicted *= 1.05
        factors.append("Slight increase expected (summer cooling)")
    
    confidence = min(0.95, 0.5 + (len(transactions) * 0.05))
    
    prediction = BillPrediction(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        prediction_date=(datetime.now(timezone.utc) + timedelta(days=30)).isoformat(),
        predicted_amount=round(predicted, 0),
        predicted_units=round(predicted / 150, 1),  # Rough estimate based on rates
        confidence_score=confidence,
        factors=factors
    )
    
    return {
        "has_prediction": True,
        "prediction": prediction.model_dump(),
        "historical_average": round(avg_amount, 0),
        "trend": trend,
        "tips": _get_saving_tips(trend, avg_amount)
    }

def _get_saving_tips(trend: str, avg_amount: float) -> List[dict]:
    """Generate personalized saving tips"""
    tips = []
    
    if trend == "increasing":
        tips.extend([
            {"title": "Check for Energy Vampires", "description": "Unplug devices not in use. Phone chargers, TVs on standby consume power.", "potential_savings": avg_amount * 0.05},
            {"title": "Switch to LED Bulbs", "description": "LED bulbs use 75% less energy than incandescent bulbs.", "potential_savings": avg_amount * 0.1},
            {"title": "Review Appliance Usage", "description": "Check if any appliance is running inefficiently or too frequently.", "potential_savings": avg_amount * 0.08}
        ])
    
    if avg_amount > 20000:
        tips.append({
            "title": "Consider Solar Backup", 
            "description": "With your usage level, a small solar system could significantly reduce bills.",
            "potential_savings": avg_amount * 0.3
        })
    
    tips.extend([
        {"title": "Off-Peak Usage", "description": "Use high-energy appliances during off-peak hours when possible.", "potential_savings": avg_amount * 0.03},
        {"title": "Regular Maintenance", "description": "Clean filters and maintain appliances for optimal efficiency.", "potential_savings": avg_amount * 0.05}
    ])
    
    return tips[:5]  # Return top 5 tips

@api_router.get("/automation/smart-reminders")
async def get_smart_reminders(current_user: dict = Depends(get_current_user)):
    """Get personalized smart reminders"""
    reminders = await db.smart_reminders.find(
        {"user_id": current_user["id"], "is_read": False},
        {"_id": 0}
    ).sort("created_at", -1).limit(20).to_list(20)
    return reminders

@api_router.put("/automation/smart-reminders/{reminder_id}/read")
async def mark_reminder_read(reminder_id: str, current_user: dict = Depends(get_current_user)):
    """Mark a reminder as read"""
    await db.smart_reminders.update_one(
        {"id": reminder_id, "user_id": current_user["id"]},
        {"$set": {"is_read": True}}
    )
    return {"success": True}

# ============== GROUP/SPLIT PAYMENTS ==============

@api_router.post("/groups")
async def create_payment_group(
    name: str,
    group_type: str,
    description: Optional[str] = None,
    split_method: str = "equal",
    current_user: dict = Depends(get_current_user)
):
    """Create a payment group for splitting bills"""
    group = PaymentGroup(
        name=name,
        description=description,
        group_type=group_type,
        created_by=current_user["id"],
        members=[{
            "user_id": current_user["id"],
            "name": current_user.get("full_name", ""),
            "phone": current_user.get("phone", ""),
            "share_percentage": 100,
            "is_admin": True
        }],
        split_method=split_method
    )
    
    await db.payment_groups.insert_one(group.model_dump())
    
    return {"success": True, "group": group.model_dump()}

@api_router.get("/groups")
async def get_my_groups(current_user: dict = Depends(get_current_user)):
    """Get all groups user is a member of"""
    groups = await db.payment_groups.find(
        {"members.user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(100)
    return groups

@api_router.post("/groups/{group_id}/members")
async def add_group_member(
    group_id: str,
    name: str,
    phone: str,
    share_percentage: float = 0,
    current_user: dict = Depends(get_current_user)
):
    """Add a member to the group"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    # Check if user is admin
    is_admin = any(m.get("user_id") == current_user["id"] and m.get("is_admin") for m in group.get("members", []))
    if not is_admin:
        raise HTTPException(status_code=403, detail="Only admins can add members")
    
    # Check if member already exists
    if any(m.get("phone") == phone for m in group.get("members", [])):
        raise HTTPException(status_code=400, detail="Member already in group")
    
    # Find user by phone if exists
    user = await db.users.find_one({"phone": phone})
    
    new_member = {
        "user_id": user["id"] if user else None,
        "name": name,
        "phone": phone,
        "share_percentage": share_percentage,
        "is_admin": False
    }
    
    await db.payment_groups.update_one(
        {"id": group_id},
        {"$push": {"members": new_member}}
    )
    
    return {"success": True, "member": new_member}

@api_router.post("/groups/{group_id}/meters")
async def add_group_meter(
    group_id: str,
    meter_number: str,
    provider_code: str,
    name: str,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter to the group for bill splitting"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    meter = {
        "meter_number": meter_number,
        "provider_code": provider_code,
        "name": name
    }
    
    await db.payment_groups.update_one(
        {"id": group_id},
        {"$push": {"meters": meter}}
    )
    
    return {"success": True, "meter": meter}

@api_router.post("/groups/{group_id}/contributions")
async def create_group_contribution(
    group_id: str,
    meter_number: str,
    provider_code: str,
    total_amount: float,
    due_date: Optional[str] = None,
    current_user: dict = Depends(get_current_user)
):
    """Create a contribution request for group members"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    # Calculate contributions based on split method
    members = group.get("members", [])
    contributions = []
    
    if group.get("split_method") == "equal":
        share_amount = total_amount / len(members)
        for member in members:
            contributions.append({
                "user_id": member.get("user_id"),
                "name": member.get("name"),
                "phone": member.get("phone"),
                "amount": round(share_amount, 0),
                "status": "pending",
                "paid_at": None
            })
    else:  # percentage
        for member in members:
            share = member.get("share_percentage", 0) / 100
            contributions.append({
                "user_id": member.get("user_id"),
                "name": member.get("name"),
                "phone": member.get("phone"),
                "amount": round(total_amount * share, 0),
                "status": "pending",
                "paid_at": None
            })
    
    contribution = GroupContribution(
        group_id=group_id,
        meter_number=meter_number,
        provider_code=provider_code,
        total_amount=total_amount,
        contributions=contributions,
        due_date=due_date or (datetime.now(timezone.utc) + timedelta(days=7)).isoformat()
    )
    
    await db.group_contributions.insert_one(contribution.model_dump())
    
    # Send notifications to members
    for member in members:
        if member.get("user_id"):
            notification = {
                "id": str(uuid.uuid4()),
                "user_id": member["user_id"],
                "type": "group_contribution",
                "title": f"Bill Split Request: {group['name']}",
                "message": f"You have been requested to contribute MWK {next((c['amount'] for c in contributions if c['user_id'] == member['user_id']), 0):,.0f}",
                "data": {"contribution_id": contribution.id, "group_id": group_id},
                "is_read": False,
                "created_at": datetime.now(timezone.utc).isoformat()
            }
            await db.notifications.insert_one(notification)
    
    return {"success": True, "contribution": contribution.model_dump()}

@api_router.get("/groups/{group_id}/contributions")
async def get_group_contributions(group_id: str, current_user: dict = Depends(get_current_user)):
    """Get all contributions for a group"""
    contributions = await db.group_contributions.find(
        {"group_id": group_id},
        {"_id": 0}
    ).sort("created_at", -1).to_list(100)
    return contributions

# ============== TRUSTED BENEFICIARIES ==============

@api_router.post("/beneficiaries")
async def add_trusted_beneficiary(
    meter_number: str,
    provider_code: str,
    nickname: str,
    customer_name: Optional[str] = None,
    current_user: dict = Depends(get_current_user)
):
    """Add a trusted beneficiary"""
    # Check if already exists
    existing = await db.trusted_beneficiaries.find_one({
        "user_id": current_user["id"],
        "meter_number": meter_number
    })
    
    if existing:
        raise HTTPException(status_code=400, detail="Beneficiary already exists")
    
    beneficiary = TrustedBeneficiary(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        nickname=nickname,
        customer_name=customer_name
    )
    
    await db.trusted_beneficiaries.insert_one(beneficiary.model_dump())
    
    return {"success": True, "beneficiary": beneficiary.model_dump()}

@api_router.get("/beneficiaries")
async def get_trusted_beneficiaries(current_user: dict = Depends(get_current_user)):
    """Get all trusted beneficiaries"""
    beneficiaries = await db.trusted_beneficiaries.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("last_used", -1).to_list(100)
    return beneficiaries

@api_router.delete("/beneficiaries/{beneficiary_id}")
async def remove_trusted_beneficiary(beneficiary_id: str, current_user: dict = Depends(get_current_user)):
    """Remove a trusted beneficiary"""
    result = await db.trusted_beneficiaries.delete_one({
        "id": beneficiary_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Beneficiary not found")
    return {"success": True}

# ============== FRAUD PROTECTION ==============

@api_router.get("/security/settings")
async def get_security_settings(current_user: dict = Depends(get_current_user)):
    """Get user's security settings"""
    settings = await db.security_settings.find_one(
        {"user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not settings:
        # Return defaults
        settings = UserSecuritySettings(user_id=current_user["id"]).model_dump()
    
    return settings

@api_router.put("/security/settings")
async def update_security_settings(
    require_confirmation_above: Optional[float] = None,
    enable_location_check: Optional[bool] = None,
    max_daily_transactions: Optional[int] = None,
    max_daily_amount: Optional[float] = None,
    notify_on_all_transactions: Optional[bool] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update security settings"""
    updates = {}
    if require_confirmation_above is not None:
        updates["require_confirmation_above"] = require_confirmation_above
    if enable_location_check is not None:
        updates["enable_location_check"] = enable_location_check
    if max_daily_transactions is not None:
        updates["max_daily_transactions"] = max_daily_transactions
    if max_daily_amount is not None:
        updates["max_daily_amount"] = max_daily_amount
    if notify_on_all_transactions is not None:
        updates["notify_on_all_transactions"] = notify_on_all_transactions
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": updates},
        upsert=True
    )
    
    return {"success": True, "message": "Settings updated"}

@api_router.get("/security/fraud-alerts")
async def get_fraud_alerts(current_user: dict = Depends(get_current_user)):
    """Get fraud alerts for user"""
    alerts = await db.fraud_alerts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(50).to_list(50)
    return alerts

@api_router.put("/security/fraud-alerts/{alert_id}/resolve")
async def resolve_fraud_alert(
    alert_id: str,
    action_taken: str,
    current_user: dict = Depends(get_current_user)
):
    """Resolve a fraud alert"""
    await db.fraud_alerts.update_one(
        {"id": alert_id, "user_id": current_user["id"]},
        {"$set": {
            "is_resolved": True,
            "resolved_by": current_user["id"],
            "resolved_at": datetime.now(timezone.utc).isoformat(),
            "action_taken": action_taken
        }}
    )
    return {"success": True}

async def check_fraud_indicators(user_id: str, transaction: dict) -> Optional[FraudAlert]:
    """Check for fraud indicators in a transaction"""
    alerts = []
    
    # Get user's security settings
    settings = await db.security_settings.find_one({"user_id": user_id})
    if not settings:
        settings = UserSecuritySettings(user_id=user_id).model_dump()
    
    # Get user's transaction history
    today = datetime.now(timezone.utc).date()
    today_start = datetime.combine(today, datetime.min.time()).isoformat()
    
    today_transactions = await db.transactions.find({
        "user_id": user_id,
        "created_at": {"$gte": today_start}
    }).to_list(100)
    
    today_total = sum(t.get("amount", 0) for t in today_transactions)
    today_count = len(today_transactions)
    
    # Check unusual amount
    user_transactions = await db.transactions.find({
        "user_id": user_id,
        "status": "completed"
    }).sort("created_at", -1).limit(20).to_list(20)
    
    if user_transactions:
        avg_amount = sum(t.get("amount", 0) for t in user_transactions) / len(user_transactions)
        if transaction.get("amount", 0) > avg_amount * 3:
            alert = FraudAlert(
                user_id=user_id,
                transaction_id=transaction.get("id"),
                alert_type="unusual_amount",
                risk_level="medium",
                description=f"Transaction amount MWK {transaction.get('amount'):,.0f} is significantly higher than your average of MWK {avg_amount:,.0f}",
                details={"amount": transaction.get("amount"), "average": avg_amount}
            )
            await db.fraud_alerts.insert_one(alert.model_dump())
            return alert
    
    # Check rapid transactions
    if today_count > settings.get("max_daily_transactions", 10):
        alert = FraudAlert(
            user_id=user_id,
            transaction_id=transaction.get("id"),
            alert_type="rapid_transactions",
            risk_level="high",
            description=f"You have made {today_count} transactions today, exceeding your daily limit of {settings.get('max_daily_transactions', 10)}",
            details={"count": today_count, "limit": settings.get("max_daily_transactions", 10)}
        )
        await db.fraud_alerts.insert_one(alert.model_dump())
        return alert
    
    # Check daily amount limit
    if today_total + transaction.get("amount", 0) > settings.get("max_daily_amount", 500000):
        alert = FraudAlert(
            user_id=user_id,
            transaction_id=transaction.get("id"),
            alert_type="unusual_amount",
            risk_level="high",
            description=f"This transaction would exceed your daily spending limit of MWK {settings.get('max_daily_amount', 500000):,.0f}",
            details={"today_total": today_total, "new_amount": transaction.get("amount"), "limit": settings.get("max_daily_amount", 500000)}
        )
        await db.fraud_alerts.insert_one(alert.model_dump())
        return alert
    
    # Check new beneficiary
    beneficiary = await db.trusted_beneficiaries.find_one({
        "user_id": user_id,
        "meter_number": transaction.get("account_number")
    })
    
    if not beneficiary and transaction.get("amount", 0) > 10000:
        alert = FraudAlert(
            user_id=user_id,
            transaction_id=transaction.get("id"),
            alert_type="new_beneficiary",
            risk_level="low",
            description=f"First payment to meter {transaction.get('account_number')}. Consider adding to trusted beneficiaries.",
            details={"meter_number": transaction.get("account_number")}
        )
        await db.fraud_alerts.insert_one(alert.model_dump())
    
    return None

# ============== INSIGHTS DASHBOARD ==============

@api_router.get("/insights/dashboard")
async def get_insights_dashboard(current_user: dict = Depends(get_current_user)):
    """Get comprehensive usage insights and recommendations"""
    # Get all user's meters
    meters = await db.meter_readings.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("reading_date", -1).to_list(100)
    
    # Get transactions
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "completed"
    }).sort("created_at", -1).limit(50).to_list(50)
    
    # Calculate insights
    total_spent = sum(t.get("amount", 0) for t in transactions)
    avg_transaction = total_spent / len(transactions) if transactions else 0
    
    # Group by provider
    by_provider = {}
    for t in transactions:
        provider = t.get("provider_code", "Unknown")
        if provider not in by_provider:
            by_provider[provider] = {"count": 0, "total": 0}
        by_provider[provider]["count"] += 1
        by_provider[provider]["total"] += t.get("amount", 0)
    
    # Calculate month-over-month change
    this_month = datetime.now(timezone.utc).replace(day=1)
    last_month = (this_month - timedelta(days=1)).replace(day=1)
    
    this_month_total = sum(t.get("amount", 0) for t in transactions 
                          if datetime.fromisoformat(t.get("created_at", "").replace("Z", "+00:00")) >= this_month)
    last_month_total = sum(t.get("amount", 0) for t in transactions 
                          if last_month <= datetime.fromisoformat(t.get("created_at", "").replace("Z", "+00:00")) < this_month)
    
    if last_month_total > 0:
        change_percentage = ((this_month_total - last_month_total) / last_month_total) * 100
    else:
        change_percentage = 0
    
    # Generate personalized tips
    tips = []
    if change_percentage > 20:
        tips.append({
            "type": "warning",
            "title": f"Spending Up {change_percentage:.0f}%",
            "description": "Your utility spending increased significantly this month. Review your usage patterns.",
            "icon": "trending_up"
        })
    elif change_percentage < -10:
        tips.append({
            "type": "success",
            "title": f"Spending Down {abs(change_percentage):.0f}%",
            "description": "Great job! Your spending decreased this month. Keep up the good habits!",
            "icon": "trending_down"
        })
    
    # Check for low balance meters
    low_balance_meters = [m for m in meters if (m.get("balance_units", 0) or 0) < 50]
    if low_balance_meters:
        tips.append({
            "type": "alert",
            "title": f"{len(low_balance_meters)} Meter(s) Low Balance",
            "description": "Some of your meters have low balance. Consider topping up soon.",
            "icon": "warning"
        })
    
    return {
        "summary": {
            "total_spent_all_time": total_spent,
            "average_transaction": round(avg_transaction, 0),
            "transaction_count": len(transactions),
            "this_month_total": this_month_total,
            "last_month_total": last_month_total,
            "change_percentage": round(change_percentage, 1)
        },
        "by_provider": by_provider,
        "tips": tips,
        "low_balance_meters": low_balance_meters
    }

# ============== HEALTH & INIT ==============

@api_router.get("/")
async def root():
    return {"message": "My Utilities API", "version": "1.0.0"}

@api_router.get("/health")
async def health_check():
    return {"status": "healthy", "timestamp": datetime.now(timezone.utc).isoformat()}

# Flutter source code endpoints
@api_router.get("/flutter/{file_path:path}")
async def get_flutter_file(file_path: str):
    """Serve Flutter source files for download"""
    from fastapi.responses import PlainTextResponse
    
    # Security: Only allow specific file extensions
    allowed_extensions = ['.dart', '.yaml', '.yml', '.ps1', '.md']
    if not any(file_path.endswith(ext) for ext in allowed_extensions):
        raise HTTPException(status_code=400, detail="Invalid file type")
    
    # Build the full path
    flutter_base = Path(__file__).parent.parent / "flutter"
    full_path = flutter_base / file_path
    
    # Security: Prevent directory traversal
    try:
        full_path = full_path.resolve()
        if not str(full_path).startswith(str(flutter_base.resolve())):
            raise HTTPException(status_code=403, detail="Access denied")
    except:
        raise HTTPException(status_code=404, detail="File not found")
    
    if full_path.exists() and full_path.is_file():
        return PlainTextResponse(
            content=full_path.read_text(encoding='utf-8'),
            media_type="text/plain",
            headers={"Content-Disposition": f"attachment; filename={full_path.name}"}
        )
    raise HTTPException(status_code=404, detail="File not found")

@api_router.get("/flutter-files")
async def list_flutter_files():
    """List all Flutter source files"""
    flutter_base = Path(__file__).parent.parent / "flutter"
    files = []
    
    for ext in ['*.dart', '*.yaml']:
        for f in flutter_base.rglob(ext):
            rel_path = f.relative_to(flutter_base)
            files.append(str(rel_path))
    
    return {"files": sorted(files)}

# Include the main router
app.include_router(api_router)

# Import and include new feature routers
from routes.wallet import router as wallet_router
from routes.rewards import router as rewards_router
from routes.scheduling import router as scheduling_router
from routes.qr_codes import router as qr_router
from routes.split_bills import router as split_bills_router
from routes.insights import router as insights_router
from routes.security import router as security_router

app.include_router(wallet_router, prefix="/api")
app.include_router(rewards_router, prefix="/api")
app.include_router(scheduling_router, prefix="/api")
app.include_router(qr_router, prefix="/api")
app.include_router(split_bills_router, prefix="/api")
app.include_router(insights_router, prefix="/api")
app.include_router(security_router, prefix="/api")

logger.info("All feature routes initialized: wallet, rewards, scheduling, qr_codes, split_bills, insights, security")

# CORS
app.add_middleware(
    CORSMiddleware,
    allow_credentials=True,
    allow_origins=os.environ.get('CORS_ORIGINS', '*').split(','),
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.on_event("startup")
async def startup_event():
    await seed_providers()
    await seed_admin_user()
    # Run initial expiry check
    await check_expiring_subscriptions()
    logger.info("Application started - Data seeded, expiry check complete")

@app.on_event("shutdown")
async def shutdown_db_client():
    client.close()
