"""Team & company config for pitch materials — edit here, then regenerate deck/PDF."""

COMPANY = "SmartPay Utilities Ltd."
WEBSITE = "utilities.mw"
SUPPORT_EMAIL = "support@smartpay.mw"
SUPPORT_PHONE = "0994123079"

# Funding (illustrative seed — customize before investor meetings)
FUNDING_ASK = "MK 50M Seed (~USD 30K)"
FUNDING_ASK_SHORT = "MK 50M / ~USD 30K"

FOUNDERS = [
    {
        "name": "Bilal Luwemba",
        "role": "Founder & CEO",
        "email": "bilal.luwemba@utilities.mw",
        "bio": (
            "Built SmartPay Utilities end-to-end — Flutter mobile app, FastAPI backend, "
            "live PayChangu integration, and production deployment at utilities.mw."
        ),
    },
]

ADVISORS = [
    {
        "name": "[Fintech Advisor]",
        "role": "Payments & Compliance",
        "bio": "Mobile money, PSP partnerships, Malawi regulatory landscape.",
    },
    {
        "name": "[Utilities Advisor]",
        "role": "ESCOM & Water Boards",
        "bio": "Utility provider relationships and bulk payment operations.",
    },
    {
        "name": "[Growth Advisor]",
        "role": "Go-to-Market",
        "bio": "Consumer fintech user acquisition across East/Southern Africa.",
    },
]

# Verifiable product traction (from codebase — update user/GMV when live)
TRACTION = {
    "stage": "Production-ready • Launch phase",
    "screens": "35",
    "tests": "155+",
    "api_modules": "28",
    "providers": "7",
    "product_pillars": "8",
    "users": "Pre-launch",
    "gmv_monthly": "Launching Q3 2026",
    "growth_target": "1,000 users in first 90 days",
}
