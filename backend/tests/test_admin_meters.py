"""
Backend API Tests for Admin Dashboard and Meter Monitoring Features
Tests: Admin analytics, Admin users/transactions, Meter monitoring endpoints
"""
import pytest
import requests
import os

BASE_URL = os.environ.get('REACT_APP_BACKEND_URL', '').rstrip('/')

# Test credentials
ADMIN_PHONE = "0984664723"  # Bilal Luwemba - Admin
TEST_USER_PHONE = "0991234567"  # John Doe - Regular user


class TestHealthAndBasics:
    """Basic health check tests"""
    
    def test_health_endpoint(self):
        """Test API health endpoint"""
        response = requests.get(f"{BASE_URL}/api/health")
        assert response.status_code == 200
        data = response.json()
        assert data["status"] == "healthy"
        print("✓ Health endpoint working")
    
    def test_root_endpoint(self):
        """Test API root endpoint"""
        response = requests.get(f"{BASE_URL}/api/")
        assert response.status_code == 200
        data = response.json()
        assert "My Utilities API" in data["message"]
        print("✓ Root endpoint working")


class TestAuthentication:
    """Authentication flow tests"""
    
    def test_send_otp_admin(self):
        """Test sending OTP to admin phone"""
        response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": ADMIN_PHONE})
        assert response.status_code == 200
        data = response.json()
        assert data["success"] == True
        assert "dev_otp" in data  # OTP returned for testing
        print(f"✓ Admin OTP sent: {data['dev_otp']}")
        return data["dev_otp"]
    
    def test_send_otp_regular_user(self):
        """Test sending OTP to regular user phone"""
        response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": TEST_USER_PHONE})
        assert response.status_code == 200
        data = response.json()
        assert data["success"] == True
        assert "dev_otp" in data
        print(f"✓ User OTP sent: {data['dev_otp']}")
        return data["dev_otp"]
    
    def test_verify_otp_admin(self):
        """Test verifying OTP and getting admin token"""
        # First send OTP
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": ADMIN_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        
        # Verify OTP
        response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": ADMIN_PHONE,
            "code": otp_code
        })
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert "user" in data
        assert data["user"]["is_admin"] == True
        print(f"✓ Admin login successful - is_admin: {data['user']['is_admin']}")
        return data["access_token"]
    
    def test_verify_otp_regular_user(self):
        """Test verifying OTP for regular user"""
        # First send OTP
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": TEST_USER_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        
        # Verify OTP
        response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": TEST_USER_PHONE,
            "code": otp_code
        })
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert data["user"]["is_admin"] == False
        print(f"✓ Regular user login successful - is_admin: {data['user']['is_admin']}")
        return data["access_token"]


class TestAdminDashboard:
    """Admin Dashboard endpoint tests"""
    
    @pytest.fixture
    def admin_token(self):
        """Get admin authentication token"""
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": ADMIN_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        verify_response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": ADMIN_PHONE,
            "code": otp_code
        })
        return verify_response.json()["access_token"]
    
    @pytest.fixture
    def user_token(self):
        """Get regular user authentication token"""
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": TEST_USER_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        verify_response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": TEST_USER_PHONE,
            "code": otp_code
        })
        return verify_response.json()["access_token"]
    
    def test_admin_analytics_endpoint(self, admin_token):
        """Test /api/admin/analytics endpoint with admin token"""
        headers = {"Authorization": f"Bearer {admin_token}"}
        response = requests.get(f"{BASE_URL}/api/admin/analytics", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify response structure
        assert "users" in data
        assert "transactions" in data
        assert "revenue" in data
        assert "service_breakdown" in data
        assert "daily_stats" in data
        assert "recent_transactions" in data
        assert "recent_users" in data
        
        # Verify users structure
        assert "total" in data["users"]
        assert "admins" in data["users"]
        assert "new_last_30_days" in data["users"]
        
        # Verify transactions structure
        assert "total" in data["transactions"]
        assert "successful" in data["transactions"]
        assert "pending" in data["transactions"]
        assert "failed" in data["transactions"]
        
        # Verify revenue structure
        assert "total" in data["revenue"]
        assert "currency" in data["revenue"]
        assert data["revenue"]["currency"] == "MWK"
        
        print(f"✓ Admin analytics endpoint working")
        print(f"  - Total users: {data['users']['total']}")
        print(f"  - Total transactions: {data['transactions']['total']}")
        print(f"  - Total revenue: MWK {data['revenue']['total']}")
    
    def test_admin_analytics_requires_admin(self, user_token):
        """Test that regular users cannot access admin analytics"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/admin/analytics", headers=headers)
        assert response.status_code == 403
        print("✓ Admin analytics correctly rejects non-admin users")
    
    def test_admin_analytics_requires_auth(self):
        """Test that unauthenticated requests are rejected"""
        response = requests.get(f"{BASE_URL}/api/admin/analytics")
        assert response.status_code == 401
        print("✓ Admin analytics correctly requires authentication")
    
    def test_admin_users_endpoint(self, admin_token):
        """Test /api/admin/users endpoint"""
        headers = {"Authorization": f"Bearer {admin_token}"}
        response = requests.get(f"{BASE_URL}/api/admin/users", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "users" in data
        assert "total" in data
        assert isinstance(data["users"], list)
        
        # Check user structure if users exist
        if len(data["users"]) > 0:
            user = data["users"][0]
            assert "phone" in user
            assert "created_at" in user
        
        print(f"✓ Admin users endpoint working - {data['total']} users found")
    
    def test_admin_transactions_endpoint(self, admin_token):
        """Test /api/admin/transactions endpoint"""
        headers = {"Authorization": f"Bearer {admin_token}"}
        response = requests.get(f"{BASE_URL}/api/admin/transactions", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "transactions" in data
        assert "total" in data
        assert isinstance(data["transactions"], list)
        
        print(f"✓ Admin transactions endpoint working - {data['total']} transactions found")
    
    def test_admin_transactions_with_filters(self, admin_token):
        """Test /api/admin/transactions with status filter"""
        headers = {"Authorization": f"Bearer {admin_token}"}
        response = requests.get(f"{BASE_URL}/api/admin/transactions?status=success", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        # All returned transactions should have success status
        for tx in data["transactions"]:
            assert tx["status"] == "success"
        
        print(f"✓ Admin transactions filter working - {len(data['transactions'])} successful transactions")


class TestMeterMonitoring:
    """Meter Monitoring endpoint tests"""
    
    @pytest.fixture
    def user_token(self):
        """Get user authentication token"""
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": TEST_USER_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        verify_response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": TEST_USER_PHONE,
            "code": otp_code
        })
        return verify_response.json()["access_token"]
    
    def test_meters_list_endpoint(self, user_token):
        """Test /api/meters/list endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/meters/list", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "meters" in data
        assert "total" in data
        assert isinstance(data["meters"], list)
        
        # Check meter structure if meters exist
        if len(data["meters"]) > 0:
            meter = data["meters"][0]
            assert "account_number" in meter
            assert "provider_code" in meter
            assert "provider_name" in meter
            assert "total_spent" in meter
            assert "total_units" in meter
            assert "unit_label" in meter
            assert "transaction_count" in meter
            assert "last_purchase" in meter
        
        print(f"✓ Meters list endpoint working - {data['total']} meters found")
        return data["meters"]
    
    def test_meters_list_requires_auth(self):
        """Test that meters list requires authentication"""
        response = requests.get(f"{BASE_URL}/api/meters/list")
        assert response.status_code == 401
        print("✓ Meters list correctly requires authentication")
    
    def test_meter_dashboard_endpoint(self, user_token):
        """Test /api/meters/dashboard/{account_number} endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        
        # First get list of meters
        list_response = requests.get(f"{BASE_URL}/api/meters/list", headers=headers)
        meters = list_response.json().get("meters", [])
        
        if len(meters) == 0:
            pytest.skip("No meters available for testing")
        
        account_number = meters[0]["account_number"]
        response = requests.get(f"{BASE_URL}/api/meters/dashboard/{account_number}", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify response structure
        assert "meter" in data
        assert "summary" in data
        assert "trend" in data
        assert "monthly_history" in data
        assert "rates" in data
        assert "postpaid_comparison" in data
        assert "tips" in data
        assert "recent_transactions" in data
        
        # Verify meter info
        assert data["meter"]["account_number"] == account_number
        assert "provider_code" in data["meter"]
        assert "provider_name" in data["meter"]
        
        # Verify summary structure
        assert "total_spent" in data["summary"]
        assert "total_units" in data["summary"]
        assert "total_purchases" in data["summary"]
        assert "average_purchase" in data["summary"]
        assert "unit_label" in data["summary"]
        
        # Verify trend structure
        assert "percentage" in data["trend"]
        assert "direction" in data["trend"]
        assert data["trend"]["direction"] in ["up", "down", "stable"]
        
        # Verify rates structure
        assert "tiers" in data["rates"]
        assert "fixed_charge" in data["rates"]
        assert "currency" in data["rates"]
        
        # Verify postpaid comparison
        assert "estimated_monthly_bill" in data["postpaid_comparison"]
        assert "prepaid_monthly_avg" in data["postpaid_comparison"]
        assert "savings_with_prepaid" in data["postpaid_comparison"]
        
        print(f"✓ Meter dashboard endpoint working for {account_number}")
        print(f"  - Total spent: MWK {data['summary']['total_spent']}")
        print(f"  - Total units: {data['summary']['total_units']} {data['summary']['unit_label']}")
        print(f"  - Trend: {data['trend']['direction']} ({data['trend']['percentage']}%)")
    
    def test_meter_dashboard_not_found(self, user_token):
        """Test meter dashboard with non-existent account"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/meters/dashboard/NONEXISTENT123", headers=headers)
        assert response.status_code == 404
        print("✓ Meter dashboard correctly returns 404 for non-existent meter")
    
    def test_utility_rates_endpoint(self):
        """Test /api/meters/rates/{provider_code} endpoint"""
        # Test ESCOM rates
        response = requests.get(f"{BASE_URL}/api/meters/rates/ESCOM")
        assert response.status_code == 200
        data = response.json()
        
        assert "name" in data
        assert "unit" in data
        assert "tiers" in data
        assert "fixed_charge" in data
        assert "tips" in data
        
        assert data["name"] == "ESCOM Electricity"
        assert data["unit"] == "kWh"
        assert len(data["tiers"]) > 0
        
        # Verify tier structure
        tier = data["tiers"][0]
        assert "limit" in tier or tier.get("limit") is None
        assert "rate" in tier
        assert "label" in tier
        
        print(f"✓ ESCOM rates endpoint working")
        print(f"  - Unit: {data['unit']}")
        print(f"  - Fixed charge: MWK {data['fixed_charge']}")
        print(f"  - Tiers: {len(data['tiers'])}")
    
    def test_utility_rates_water_boards(self):
        """Test rates for water boards"""
        for provider in ["LWB", "BWB", "NRWB"]:
            response = requests.get(f"{BASE_URL}/api/meters/rates/{provider}")
            assert response.status_code == 200
            data = response.json()
            assert data["unit"] == "m³"
            print(f"✓ {provider} rates endpoint working")
    
    def test_utility_rates_not_found(self):
        """Test rates endpoint with invalid provider"""
        response = requests.get(f"{BASE_URL}/api/meters/rates/INVALID")
        assert response.status_code == 404
        print("✓ Rates endpoint correctly returns 404 for invalid provider")


class TestProviders:
    """Provider endpoint tests"""
    
    def test_get_providers(self):
        """Test /api/providers endpoint"""
        response = requests.get(f"{BASE_URL}/api/providers")
        assert response.status_code == 200
        data = response.json()
        
        assert isinstance(data, list)
        assert len(data) > 0
        
        # Check for expected providers
        provider_codes = [p["code"] for p in data]
        assert "ESCOM" in provider_codes
        assert "DSTV" in provider_codes
        assert "GOTV" in provider_codes
        
        # Check provider structure
        for provider in data:
            assert "code" in provider
            assert "name" in provider
            assert "type" in provider
            assert "is_active" in provider
        
        print(f"✓ Providers endpoint working - {len(data)} providers found")
        print(f"  - Providers: {', '.join(provider_codes)}")


class TestDashboardStats:
    """User dashboard stats tests"""
    
    @pytest.fixture
    def user_token(self):
        """Get user authentication token"""
        otp_response = requests.post(f"{BASE_URL}/api/auth/send-otp", json={"phone": TEST_USER_PHONE})
        otp_code = otp_response.json()["dev_otp"]
        verify_response = requests.post(f"{BASE_URL}/api/auth/verify-otp", json={
            "phone": TEST_USER_PHONE,
            "code": otp_code
        })
        return verify_response.json()["access_token"]
    
    def test_dashboard_stats(self, user_token):
        """Test /api/dashboard/stats endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/dashboard/stats", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "total_spent" in data
        assert "total_tokens" in data
        assert "saved_accounts" in data
        assert "recent_transactions" in data
        assert "expiring_subscriptions" in data
        
        print(f"✓ Dashboard stats endpoint working")
        print(f"  - Total spent: MWK {data['total_spent']}")
        print(f"  - Total tokens: {data['total_tokens']}")


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
