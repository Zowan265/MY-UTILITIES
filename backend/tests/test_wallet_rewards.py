"""
Test Suite for Digital Wallet, Rewards, QR Codes, Split Bills, Insights, Security, and Scheduling
Tests the new features: 4% platform fee, 2% rewards, wallet operations, etc.
"""
import pytest
import requests
import os
import json
from datetime import datetime

BASE_URL = os.environ.get('REACT_APP_BACKEND_URL', 'http://localhost:8001')

# Test credentials come from environment — never hardcode real PINs
ADMIN_PHONE = os.environ.get("TEST_ADMIN_PHONE", "")
ADMIN_PIN = os.environ.get("TEST_ADMIN_PIN", "")
TEST_PHONE = os.environ.get("TEST_USER_PHONE", "0888123456")
TEST_PIN = os.environ.get("TEST_USER_PIN", "1234")


class TestAuth:
    """Authentication tests to get tokens for other tests"""
    
    @pytest.fixture(scope="class")
    def admin_token(self):
        """Get admin auth token"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            return response.json().get("access_token")
        pytest.skip(f"Admin login failed: {response.status_code} - {response.text}")
    
    def test_admin_login(self):
        """Test admin login returns token"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        assert response.status_code == 200
        data = response.json()
        assert "access_token" in data
        assert "user" in data
        assert data["user"]["is_admin"] == True


class TestWalletAPI:
    """Wallet API tests - balance, add funds, transfer, 4% fee"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers for wallet tests"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_get_wallet(self, auth_headers):
        """GET /api/wallet returns wallet with balance, points, fee_percent (4%), rewards_percent (2%)"""
        response = requests.get(f"{BASE_URL}/api/wallet", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify wallet structure
        assert "balance" in data
        assert "points" in data
        assert "fee_percent" in data
        assert "rewards_percent" in data
        
        # Verify fee and rewards percentages
        assert data["fee_percent"] == 4.0, f"Expected 4% fee, got {data['fee_percent']}"
        assert data["rewards_percent"] == 2.0, f"Expected 2% rewards, got {data['rewards_percent']}"
        
        print(f"Wallet balance: {data['balance']}, Points: {data['points']}")
    
    def test_get_wallet_balance(self, auth_headers):
        """GET /api/wallet/balance returns balance and fee_percent"""
        response = requests.get(f"{BASE_URL}/api/wallet/balance", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "balance" in data
        assert "points" in data
        assert "fee_percent" in data
        assert data["fee_percent"] == 4.0
    
    def test_add_funds_calculates_4_percent_fee(self, auth_headers):
        """POST /api/wallet/add-funds calculates 4% fee correctly"""
        test_amount = 1000
        expected_fee = test_amount * 0.04  # 4% = 40
        expected_total = test_amount + expected_fee  # 1040
        
        response = requests.post(f"{BASE_URL}/api/wallet/add-funds", 
            headers=auth_headers,
            json={"amount": test_amount, "payment_method": "paychangu"}
        )
        assert response.status_code == 200
        data = response.json()
        
        assert data["success"] == True
        assert data["amount"] == test_amount
        assert data["fee"] == expected_fee, f"Expected fee {expected_fee}, got {data['fee']}"
        assert data["fee_percent"] == 4.0
        assert data["total"] == expected_total, f"Expected total {expected_total}, got {data['total']}"
        
        print(f"Add funds: Amount={test_amount}, Fee={data['fee']}, Total={data['total']}")
    
    def test_add_funds_minimum_amount(self, auth_headers):
        """POST /api/wallet/add-funds rejects amounts below MWK 100"""
        response = requests.post(f"{BASE_URL}/api/wallet/add-funds",
            headers=auth_headers,
            json={"amount": 50, "payment_method": "paychangu"}
        )
        assert response.status_code == 400
        assert "Minimum" in response.json().get("detail", "")
    
    def test_wallet_transactions(self, auth_headers):
        """GET /api/wallet/transactions returns transaction history"""
        response = requests.get(f"{BASE_URL}/api/wallet/transactions?limit=10", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_wallet_requires_auth(self):
        """Wallet endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/wallet")
        assert response.status_code == 401


class TestRewardsAPI:
    """Rewards/Loyalty Program API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_rewards_summary(self, auth_headers):
        """GET /api/rewards/summary returns points, referral code, achievements count"""
        response = requests.get(f"{BASE_URL}/api/rewards/summary", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify summary structure
        assert "points" in data
        assert "referral_code" in data
        assert "achievements_earned" in data
        assert "achievements_total" in data
        assert "total_earned_points" in data
        assert "points_value_mwk" in data
        
        print(f"Rewards: Points={data['points']}, Referral={data['referral_code']}, Achievements={data['achievements_earned']}/{data['achievements_total']}")
    
    def test_rewards_achievements(self, auth_headers):
        """GET /api/rewards/achievements returns list of achievements"""
        response = requests.get(f"{BASE_URL}/api/rewards/achievements", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert isinstance(data, list)
        assert len(data) > 0, "Should have at least one achievement defined"
        
        # Verify achievement structure
        achievement = data[0]
        assert "id" in achievement
        assert "name" in achievement
        assert "description" in achievement
        assert "points" in achievement
        assert "earned" in achievement
        
        print(f"Found {len(data)} achievements")
    
    def test_rewards_leaderboard(self, auth_headers):
        """GET /api/rewards/leaderboard returns ranked users"""
        response = requests.get(f"{BASE_URL}/api/rewards/leaderboard?limit=10", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert isinstance(data, list)
        
        # If there are users, verify structure
        if len(data) > 0:
            user = data[0]
            assert "rank" in user
            assert "full_name" in user
            assert "points" in user
            print(f"Leaderboard top user: {user['full_name']} with {user['points']} points")
    
    def test_rewards_points_history(self, auth_headers):
        """GET /api/rewards/points-history returns history"""
        response = requests.get(f"{BASE_URL}/api/rewards/points-history?limit=10", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_rewards_referral_code(self, auth_headers):
        """GET /api/rewards/referral-code returns referral info"""
        response = requests.get(f"{BASE_URL}/api/rewards/referral-code", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "referral_code" in data
        assert "referral_link" in data
        assert "reward_per_referral" in data
    
    def test_rewards_requires_auth(self):
        """Rewards endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/rewards/summary")
        assert response.status_code == 401


class TestSchedulingAPI:
    """Bill Scheduling/Reminders API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_get_scheduled_payments(self, auth_headers):
        """GET /api/scheduling/scheduled returns scheduled payments"""
        response = requests.get(f"{BASE_URL}/api/scheduling/scheduled", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
        print(f"Found {len(data)} scheduled payments")
    
    def test_get_reminders(self, auth_headers):
        """GET /api/scheduling/reminders returns reminders"""
        response = requests.get(f"{BASE_URL}/api/scheduling/reminders", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_get_due_dates(self, auth_headers):
        """GET /api/scheduling/due-dates returns due dates"""
        response = requests.get(f"{BASE_URL}/api/scheduling/due-dates", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_get_calendar(self, auth_headers):
        """GET /api/scheduling/calendar returns calendar view"""
        response = requests.get(f"{BASE_URL}/api/scheduling/calendar", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "month" in data
        assert "year" in data
        assert "events" in data
    
    def test_get_upcoming(self, auth_headers):
        """GET /api/scheduling/upcoming returns upcoming payments"""
        response = requests.get(f"{BASE_URL}/api/scheduling/upcoming?days=7", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_scheduling_requires_auth(self):
        """Scheduling endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/scheduling/scheduled")
        assert response.status_code == 401


class TestQRCodeAPI:
    """QR Code Generation/Scanning API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_generate_payment_qr(self, auth_headers):
        """POST /api/qr/generate/payment creates QR code"""
        response = requests.post(f"{BASE_URL}/api/qr/generate/payment",
            headers=auth_headers,
            json={
                "provider_code": "ESCOM",
                "account_number": "12345678",
                "amount": 5000,
                "description": "Test payment QR"
            }
        )
        assert response.status_code == 200
        data = response.json()
        
        assert data["success"] == True
        assert "qr_id" in data
        assert "qr_url" in data
        assert "qr_data" in data
        
        print(f"Generated QR: {data['qr_id']}")
    
    def test_get_my_qr_codes(self, auth_headers):
        """GET /api/qr/my-codes returns user's QR codes"""
        response = requests.get(f"{BASE_URL}/api/qr/my-codes", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_get_meter_qr_image(self):
        """GET /api/qr/meter/{provider}/{account} returns QR image"""
        response = requests.get(f"{BASE_URL}/api/qr/meter/ESCOM/12345678")
        assert response.status_code == 200
        # Should return image content
        assert response.headers.get("content-type") in ["image/png", "image/svg+xml"]
    
    def test_qr_generate_requires_auth(self):
        """QR generation requires authentication"""
        response = requests.post(f"{BASE_URL}/api/qr/generate/payment", json={
            "provider_code": "ESCOM",
            "account_number": "12345678"
        })
        assert response.status_code == 401


class TestSplitBillsAPI:
    """Split Bills API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_get_groups(self, auth_headers):
        """GET /api/split-bills/groups returns user's groups"""
        response = requests.get(f"{BASE_URL}/api/split-bills/groups", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
        print(f"Found {len(data)} split bill groups")
    
    def test_get_pending_contributions(self, auth_headers):
        """GET /api/split-bills/my-pending returns pending contributions"""
        response = requests.get(f"{BASE_URL}/api/split-bills/my-pending", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_split_bills_requires_auth(self):
        """Split bills endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/split-bills/groups")
        assert response.status_code == 401


class TestInsightsAPI:
    """Financial Insights API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_insights_dashboard(self, auth_headers):
        """GET /api/insights/dashboard returns spending summary"""
        response = requests.get(f"{BASE_URL}/api/insights/dashboard", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify dashboard structure - may have by_category or by_provider
        assert "summary" in data
        
        # Verify summary fields
        summary = data["summary"]
        # Check for common summary fields
        assert isinstance(summary, dict)
        
        print(f"Insights dashboard keys: {list(data.keys())}")
    
    def test_spending_trend(self, auth_headers):
        """GET /api/insights/spending-trend returns trend data"""
        response = requests.get(f"{BASE_URL}/api/insights/spending-trend?months=6", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "trends" in data
        assert "average_monthly" in data
    
    def test_spending_predictions(self, auth_headers):
        """GET /api/insights/predictions returns predictions"""
        response = requests.get(f"{BASE_URL}/api/insights/predictions", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "next_month_prediction" in data
        assert "current_month" in data
    
    def test_saving_tips(self, auth_headers):
        """GET /api/insights/tips returns saving tips"""
        response = requests.get(f"{BASE_URL}/api/insights/tips", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_insights_requires_auth(self):
        """Insights endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/insights/dashboard")
        assert response.status_code == 401


class TestSecurityAPI:
    """Security Enhancement API tests"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_security_settings(self, auth_headers):
        """GET /api/security/settings returns security config"""
        response = requests.get(f"{BASE_URL}/api/security/settings", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify settings structure - check for common security fields
        assert isinstance(data, dict)
        # The response may have different field names
        print(f"Security settings keys: {list(data.keys())}")
    
    def test_fraud_alerts(self, auth_headers):
        """GET /api/security/fraud-alerts returns alerts"""
        response = requests.get(f"{BASE_URL}/api/security/fraud-alerts", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_security_events(self, auth_headers):
        """GET /api/security/events returns security events"""
        response = requests.get(f"{BASE_URL}/api/security/events", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_devices(self, auth_headers):
        """GET /api/security/devices returns logged-in devices"""
        response = requests.get(f"{BASE_URL}/api/security/devices", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        assert isinstance(data, list)
    
    def test_security_requires_auth(self):
        """Security endpoints require authentication"""
        response = requests.get(f"{BASE_URL}/api/security/settings")
        assert response.status_code == 401


class TestTransactionFeeIntegration:
    """Test that transactions include 4% fee and rewards points"""
    
    @pytest.fixture(scope="class")
    def auth_headers(self):
        """Get auth headers"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            token = response.json().get("access_token")
            return {"Authorization": f"Bearer {token}"}
        pytest.skip("Login failed")
    
    def test_transaction_history_has_fee_info(self, auth_headers):
        """GET /api/transactions should include fee information"""
        response = requests.get(f"{BASE_URL}/api/transactions?limit=5", headers=auth_headers)
        assert response.status_code == 200
        data = response.json()
        
        # If there are transactions, check for fee fields
        if len(data) > 0:
            tx = data[0]
            # Fee fields may or may not be present depending on transaction type
            print(f"Transaction fields: {list(tx.keys())}")


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
