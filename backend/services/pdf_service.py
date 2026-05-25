"""
PDF Receipt Generation Service
"""
import io
from datetime import datetime
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, HRFlowable
from reportlab.lib.enums import TA_CENTER

from utils.config import SITE_DISPLAY_NAME, BUSINESS_EMAIL, DEFAULT_SITE_URL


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
    elements.append(Paragraph(SITE_DISPLAY_NAME, title_style))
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
    if transaction.get("customer_name"):
        service_data.append(["Account Holder:", transaction.get("customer_name")])
    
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
    elements.append(Paragraph(f"Thank you for using {SITE_DISPLAY_NAME}!", footer_style))
    elements.append(Paragraph(f"Customer: {user.get('full_name', 'N/A')} | Phone: {user.get('phone', 'N/A')}", footer_style))
    elements.append(Paragraph(f"{DEFAULT_SITE_URL} · {BUSINESS_EMAIL}", footer_style))
    
    doc.build(elements)
    buffer.seek(0)
    return buffer
