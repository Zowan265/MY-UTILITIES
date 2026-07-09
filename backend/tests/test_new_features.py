"""
Test suite for SmartPay Utility new features:
- Real-time Meter Monitoring
- Organization Cheque Payments
- Smart Automation (auto-pay rules)
- Community/Group Payments
- Utility Usage Insights
- Fraud Protection dashboards
"""
import pytest
import requests
import os

BASE_URL = os.environ.get('REACT_APP_BACKEND_URL', 'http://localhost:8001').rstrip('/')

# Test credentials come from environment — never hardcode real PINs
ADMIN_PHONE = os.environ.get("TEST_ADMIN_PHONE", "")
ADMIN_PIN = os.environ.get("TEST_ADMIN_PIN", "")


@pytest.fixture(scope="module")
def auth_token():
    """Get authentication token for admin user"""
    response = requests.post(f"{BASE_URL}/api/auth/login", json={
        "identifier": ADMIN_PHONE,
        "pin": ADMIN_PIN
    })
    assert response.status_code == 200, f"Login failed: {response.text}"
    data = response.json()
    assert "access_token" in data
    return data["access_token"]


@pytest.fixture(scope="module")
def auth_headers(auth_token):
    """Get authorization headers"""
    return {"Authorization": f"Bearer {auth_token}"}


class TestHealthAndProviders:
    """Basic health and provider tests"""
    
    def test_health_endpoint(self):
        """Test health endpoint returns healthy status"""
        response = requests.get(f"{BASE_URL}/api/health")
        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "healthy"
    
    def test_providers_endpoint(self):
        """Test providers endpoint returns utility providers"""
        response = requests.get(f"{BASE_URL}/api/providers")
        assert response.status_code == 200
        providers = response.json()
        assert isinstance(providers, list)
        assert len(providers) >= 4  # ESCOM, LWB, BWB, DSTV, GOTV, etc.
        
        # Check ESCOM exists
        escom = next((p for p in providers if p["code"] == "ESCOM"), None)
        assert escom is not None
        assert escom["type"] == "electricity"
        
        # Check DStv exists
        dstv = next((p for p in providers if p["code"] == "DSTV"), None)
        assert dstv is not None
        assert dstv["type"] == "tv"


class TestAuthentication:
    """Authentication flow tests"""
    
    def test_login_with_valid_credentials(self):
        """Test login with valid admin credentials"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert data["user"]["is_admin"] == True
        assert data["user"]["full_name"] == "Bilal Luwemba"
    
    def test_login_with_invalid_pin(self):
        """Test login with invalid PIN returns 401"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": "0000"
        })
        assert response.status_code == 401
    
    def test_login_with_nonexistent_user(self):
        """Test login with non-existent user returns 404"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": "0999999999",
            "pin": "1234"
        })
        assert response.status_code == 404


class TestMonitoringDashboard:
    """Real-time Meter Monitoring tests"""
    
    def test_monitoring_meters_endpoint(self, auth_headers):
        """Test /api/monitoring/meters returns list"""
        response = requests.get(f"{BASE_URL}/api/monitoring/meters", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_monitoring_dashboard_endpoint(self, auth_headers):
        """Test /api/monitoring/dashboard returns dashboard data"""
        response = requests.get(f"{BASE_URL}/api/monitoring/dashboard", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify dashboard structure
        assert "meters" in data
        assert "alerts" in data
        assert "recent_transactions" in data
        assert "summary" in data
        
        # Verify summary structure
        summary = data["summary"]
        assert "total_meters" in summary
        assert "total_balance" in summary
        assert "low_balance_count" in summary
    
    def test_monitoring_alerts_endpoint(self, auth_headers):
        """Test /api/monitoring/alerts returns alerts list"""
        response = requests.get(f"{BASE_URL}/api/monitoring/alerts", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_monitoring_requires_auth(self):
        """Test monitoring endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/monitoring/meters")
        assert response.status_code == 401


class TestOrganizationPayments:
    """Organization Cheque Payments tests"""
    
    def test_organizations_my_endpoint(self, auth_headers):
        """Test /api/organizations/my returns user's organizations"""
        response = requests.get(f"{BASE_URL}/api/organizations/my", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_organizations_requires_auth(self):
        """Test organizations endpoint requires authentication"""
        response = requests.get(f"{BASE_URL}/api/organizations/my")
        assert response.status_code == 401


class TestSmartAutomation:
    """Smart Automation (auto-pay rules) tests"""
    
    def test_auto_pay_rules_endpoint(self, auth_headers):
        """Test /api/automation/auto-pay-rules returns rules list"""
        response = requests.get(f"{BASE_URL}/api/automation/auto-pay-rules", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_smart_reminders_endpoint(self, auth_headers):
        """Test /api/automation/smart-reminders returns reminders"""
        response = requests.get(f"{BASE_URL}/api/automation/smart-reminders", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_automation_requires_auth(self):
        """Test automation endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/automation/auto-pay-rules")
        assert response.status_code == 401


class TestCommunityPayments:
    """Community/Group Payments tests"""
    
    def test_groups_endpoint(self, auth_headers):
        """Test /api/groups returns groups list"""
        response = requests.get(f"{BASE_URL}/api/groups", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_groups_requires_auth(self):
        """Test groups endpoint requires authentication"""
        response = requests.get(f"{BASE_URL}/api/groups")
        assert response.status_code == 401


class TestUtilityInsights:
    """Utility Usage Insights tests"""
    
    def test_insights_dashboard_endpoint(self, auth_headers):
        """Test /api/insights/dashboard returns insights data"""
        response = requests.get(f"{BASE_URL}/api/insights/dashboard", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify insights structure
        assert "summary" in data
        assert "by_provider" in data
        assert "tips" in data
        
        # Verify summary structure
        summary = data["summary"]
        assert "total_spent_all_time" in summary
        assert "average_transaction" in summary
        assert "transaction_count" in summary
    
    def test_insights_requires_auth(self):
        """Test insights endpoint requires authentication"""
        response = requests.get(f"{BASE_URL}/api/insights/dashboard")
        assert response.status_code == 401


class TestFraudProtection:
    """Fraud Protection dashboard tests"""
    
    def test_fraud_alerts_endpoint(self, auth_headers):
        """Test /api/security/fraud-alerts returns alerts"""
        response = requests.get(f"{BASE_URL}/api/security/fraud-alerts", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_security_settings_endpoint(self, auth_headers):
        """Test /api/security/settings returns user security settings"""
        response = requests.get(f"{BASE_URL}/api/security/settings", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify security settings structure
        assert "require_confirmation_above" in data
        assert "max_daily_transactions" in data
        assert "max_daily_amount" in data
    
    def test_beneficiaries_endpoint(self, auth_headers):
        """Test /api/beneficiaries returns trusted beneficiaries"""
        response = requests.get(f"{BASE_URL}/api/beneficiaries", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_security_requires_auth(self):
        """Test security endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/security/fraud-alerts")
        assert response.status_code == 401


class TestFlutterFileServing:
    """Flutter file serving endpoint tests"""
    
    def test_flutter_main_dart(self):
        """Test /api/flutter/lib/main.dart returns Flutter code"""
        response = requests.get(f"{BASE_URL}/api/flutter/lib/main.dart")
        assert response.status_code == 200
        content = response.text
        assert "import 'package:flutter/material.dart'" in content
    
    def test_flutter_files_list(self):
        """Test /api/flutter-files returns list of available files"""
        response = requests.get(f"{BASE_URL}/api/flutter-files")
        assert response.status_code == 200
        data = response.json()
        assert "files" in data
        assert len(data["files"]) > 0


class TestDashboardStats:
    """Dashboard statistics tests"""
    
    def test_dashboard_stats_endpoint(self, auth_headers):
        """Test /api/dashboard/stats returns user statistics"""
        response = requests.get(f"{BASE_URL}/api/dashboard/stats", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify dashboard stats structure
        assert "total_spent" in data
        assert "total_tokens" in data
        assert "saved_accounts" in data
        assert "recent_transactions" in data
    
    def test_dashboard_requires_auth(self):
        """Test dashboard endpoint requires authentication"""
        response = requests.get(f"{BASE_URL}/api/dashboard/stats")
        assert response.status_code == 401


class TestSubscriptionsDashboard:
    """Subscriptions dashboard tests"""
    
    def test_subscriptions_dashboard_endpoint(self, auth_headers):
        """Test /api/subscriptions/dashboard returns subscription data"""
        response = requests.get(f"{BASE_URL}/api/subscriptions/dashboard", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify subscriptions structure
        assert "subscriptions" in data or "active_subscriptions" in data
        assert "expiring_soon" in data
        assert "total_monthly_cost" in data


class TestTransactions:
    """Transaction history tests"""
    
    def test_transactions_endpoint(self, auth_headers):
        """Test /api/transactions returns transaction history"""
        response = requests.get(f"{BASE_URL}/api/transactions", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_transactions_requires_auth(self):
        """Test transactions endpoint requires authentication"""
        response = requests.get(f"{BASE_URL}/api/transactions")
        assert response.status_code == 401


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
