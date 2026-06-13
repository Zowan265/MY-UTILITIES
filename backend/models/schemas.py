"""
Pydantic models for SmartPay Utility API
"""
from pydantic import BaseModel, Field, ConfigDict, field_validator
from typing import List, Optional
from datetime import datetime, timezone
import uuid
import random
import string

from utils.sanitize import (
    sanitize_email,
    sanitize_identifier,
    sanitize_name,
    sanitize_otp,
    sanitize_phone,
    sanitize_pin,
    sanitize_text,
)


# ============== AUTH MODELS ==============

class OTPRequest(BaseModel):
    identifier: str  # Email or phone
    purpose: str = "register"  # register, recovery, verify_email

class OTPVerify(BaseModel):
    identifier: str
    code: str

    @field_validator("identifier")
    @classmethod
    def validate_identifier(cls, value: str) -> str:
        return sanitize_identifier(value)

    @field_validator("code")
    @classmethod
    def validate_code(cls, value: str) -> str:
        return sanitize_otp(value)

class LoginRequest(BaseModel):
    identifier: str
    pin: str

    @field_validator("identifier")
    @classmethod
    def validate_identifier(cls, value: str) -> str:
        return sanitize_identifier(value)

    @field_validator("pin")
    @classmethod
    def validate_pin(cls, value: str) -> str:
        return sanitize_pin(value)

class RegisterRequest(BaseModel):
    email: Optional[str] = None
    phone: Optional[str] = None
    full_name: str
    pin: str

    @field_validator("email")
    @classmethod
    def validate_email(cls, value: Optional[str]) -> Optional[str]:
        return sanitize_email(value) if value else None

    @field_validator("phone")
    @classmethod
    def validate_phone(cls, value: Optional[str]) -> Optional[str]:
        return sanitize_phone(value) if value else None

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, value: str) -> str:
        return sanitize_name(value)

    @field_validator("pin")
    @classmethod
    def validate_pin(cls, value: str) -> str:
        return sanitize_pin(value)

class PINSetup(BaseModel):
    pin: str

    @field_validator("pin")
    @classmethod
    def validate_pin(cls, value: str) -> str:
        return sanitize_pin(value)

class ForgotPINRequest(BaseModel):
    identifier: str

    @field_validator("identifier")
    @classmethod
    def validate_identifier(cls, value: str) -> str:
        return sanitize_identifier(value)

class ResetPINRequest(BaseModel):
    identifier: str
    code: str
    new_pin: str

    @field_validator("identifier")
    @classmethod
    def validate_identifier(cls, value: str) -> str:
        return sanitize_identifier(value)

    @field_validator("code")
    @classmethod
    def validate_code(cls, value: str) -> str:
        return sanitize_otp(value)

    @field_validator("new_pin")
    @classmethod
    def validate_new_pin(cls, value: str) -> str:
        return sanitize_pin(value)


# ============== USER MODELS ==============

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


# ============== PROVIDER MODELS ==============

class Provider(BaseModel):
    model_config = ConfigDict(extra="ignore")
    code: str
    name: str
    type: str  # electricity, water, tv
    is_active: bool = True
    locations: List[dict] = []
    packages: Optional[List[dict]] = None
    account_label: Optional[str] = None


# ============== SAVED ACCOUNT MODELS ==============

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


# ============== TRANSACTION MODELS ==============

class Transaction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    amount: float
    fee: Optional[float] = None
    total: Optional[float] = None
    currency: str = "MWK"
    status: str = "pending"  # pending, processing, success, failed, fulfillment_failed
    settlement_status: str = "not_settled"  # not_settled | settled | settlement_failed (bank T+1/T+2)
    token: Optional[str] = None
    token_units: Optional[float] = None
    reference: str = Field(default_factory=lambda: ''.join(random.choices(string.ascii_uppercase + string.digits, k=12)))
    customer_name: Optional[str] = None  # From PayChangu bill validation (account holder)
    payment_url: Optional[str] = None
    package_name: Optional[str] = None
    expires_at: Optional[str] = None
    reminder_sent: bool = False
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    completed_at: Optional[str] = None

class TransactionCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    location: Optional[dict] = None
    package_name: Optional[str] = None
    customer_name: Optional[str] = None  # PayChangu-validated account holder name

class LocationData(BaseModel):
    name: str
    code: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None


# ============== NOTIFICATION MODELS ==============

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
    expiry_days_before: int = 3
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
    reading_source: Optional[str] = None  # paychangu_live, purchase, manual
    live_sync_at: Optional[str] = None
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
    current_balance: float = 0
    status: str = "pending"  # pending, approved, suspended
    approved_by: Optional[str] = None
    approved_at: Optional[str] = None
    created_by: Optional[str] = None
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
    meters: List[dict]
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

class CreateOrganizationPayment(BaseModel):
    """Pay for multiple organization meters via cheque, PayChangu, or wallet."""
    meters: List[dict]  # [{meter_number, provider_code, amount}]
    payment_method: str = "paychangu"  # paychangu, wallet, cheque
    cheque_number: Optional[str] = None
    cheque_date: Optional[str] = None
    bank_name: Optional[str] = None
    notes: Optional[str] = None

class ApproveChequeRequest(BaseModel):
    approved: bool
    rejection_reason: Optional[str] = None


# ============== SMART AUTOMATION MODELS ==============

class AutoPayRule(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    meter_number: str
    provider_code: str
    rule_name: str
    is_active: bool = True
    trigger_type: str = "low_balance"  # low_balance, scheduled, usage_threshold
    balance_threshold: Optional[float] = None
    schedule_day: Optional[int] = None
    usage_threshold: Optional[float] = None
    payment_amount: float
    max_monthly_spend: Optional[float] = None
    only_if_wallet_above: Optional[float] = None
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
    confidence_score: float
    factors: List[str]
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
    require_confirmation_above: float = 50000
    enable_location_check: bool = True
    enable_time_restrictions: bool = False
    allowed_hours_start: int = 6
    allowed_hours_end: int = 22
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


# ============== REQUEST MODELS FOR AUTO-PAY ==============

class CreateAutoPayRule(BaseModel):
    meter_number: str
    provider_code: str
    rule_name: str
    trigger_type: str = "low_balance"
    balance_threshold: Optional[float] = None
    schedule_day: Optional[int] = None
    usage_threshold: Optional[float] = None
    payment_amount: float
    max_monthly_spend: Optional[float] = None

class CreatePaymentGroup(BaseModel):
    name: str
    description: Optional[str] = None
    group_type: str = "household"
    split_method: str = "equal"

class AddGroupMember(BaseModel):
    name: str
    phone: str
    share_percentage: Optional[float] = None

class AddGroupMeter(BaseModel):
    meter_number: str
    provider_code: str
    name: str

class CreateGroupContribution(BaseModel):
    meter_number: str
    provider_code: str
    total_amount: float
    due_date: Optional[str] = None

class AddTrustedBeneficiary(BaseModel):
    meter_number: str
    provider_code: str
    nickname: str
    customer_name: Optional[str] = None

class UpdateSecuritySettings(BaseModel):
    require_confirmation_above: Optional[float] = None
    enable_location_check: Optional[bool] = None
    enable_time_restrictions: Optional[bool] = None
    allowed_hours_start: Optional[int] = None
    allowed_hours_end: Optional[int] = None
    max_daily_transactions: Optional[int] = None
    max_daily_amount: Optional[float] = None
    notify_on_all_transactions: Optional[bool] = None

class AddMeterForMonitoring(BaseModel):
    meter_number: str
    provider_code: str
    reading_type: str = "electricity"
    current_reading: float = 0
    balance_units: Optional[float] = None
    daily_average: Optional[float] = None

class UpdateMeterReading(BaseModel):
    current_reading: float
    balance_units: Optional[float] = None
    balance_amount: Optional[float] = None
    daily_average: Optional[float] = None

class CreateMeterAlert(BaseModel):
    meter_number: str
    alert_type: str
    threshold: float


# ============== EMERGENCY CREDIT ==============

class EmergencyCreditRequest(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    reason: Optional[str] = None

class EmergencyCreditRepay(BaseModel):
    credit_id: str
    amount: float


# ============== COMMUNITY REPORTING ==============

class CommunityReportCreate(BaseModel):
    report_type: str  # outage, leak, meter_fault, billing_issue, other
    provider_code: str
    title: str
    description: str
    area: str
    district: Optional[str] = None
    location_notes: Optional[str] = None

class CommunityReportUpdate(BaseModel):
    status: Optional[str] = None  # acknowledged, in_progress, resolved


# ============== LANDLORD & TENANT ==============

class LandlordPropertyCreate(BaseModel):
    name: str
    address: str
    district: Optional[str] = None
    description: Optional[str] = None

class LandlordUnitCreate(BaseModel):
    unit_name: str
    meter_number: Optional[str] = None
    provider_code: str = "ESCOM"
    monthly_rent: Optional[float] = None

class TenantInviteCreate(BaseModel):
    tenant_name: str
    tenant_phone: str
    unit_id: str

class TenantBillCreate(BaseModel):
    unit_id: str
    amount: float
    bill_type: str = "utilities"  # utilities, rent, combined
    due_date: Optional[str] = None
    description: Optional[str] = None

class LandlordMeterPaymentItem(BaseModel):
    unit_id: str
    amount: float

class CreateLandlordPayment(BaseModel):
    """Pay for multiple rental units in one checkout (PayChangu or wallet)."""
    meters: List[LandlordMeterPaymentItem]
    payment_method: str = "paychangu"  # paychangu, wallet


# ============== FAMILY UTILITY MANAGEMENT ==============

class FamilyCreate(BaseModel):
    name: str
    description: Optional[str] = None

class FamilyMemberAdd(BaseModel):
    name: str
    phone: str
    role: str = "member"  # admin, member, child

class FamilyMeterAdd(BaseModel):
    meter_number: str
    provider_code: str
    nickname: str
    monthly_budget: Optional[float] = None
