"""
Backend API Tests for New Features:
- PDF Receipt Download
- Notifications API
- TV Subscriptions Dashboard
"""
import pytest
import requests
import os

BASE_URL = os.environ.get('REACT_APP_BACKEND_URL', '').rstrip('/')

# Test credentials
TEST_USER_PHONE = "0991234567"  # John Doe - Regular user with transactions


class TestPDFReceipts:
    """PDF Receipt Download Tests"""
    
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
    
    def test_download_receipt_for_successful_transaction(self, user_token):
        """Test downloading PDF receipt for a successful transaction"""
        headers = {"Authorization": f"Bearer {user_token}"}
        
        # Get transactions to find a successful one
        tx_response = requests.get(f"{BASE_URL}/api/transactions", headers=headers)
        assert tx_response.status_code == 200
        transactions = tx_response.json()
        
        # Find a successful transaction
        successful_tx = next((tx for tx in transactions if tx["status"] == "success"), None)
        if not successful_tx:
            pytest.skip("No successful transactions available for testing")
        
        tx_id = successful_tx["id"]
        
        # Download receipt
        receipt_response = requests.get(f"{BASE_URL}/api/transactions/{tx_id}/receipt", headers=headers)
        assert receipt_response.status_code == 200
        assert receipt_response.headers.get("content-type") == "application/pdf"
        assert "attachment" in receipt_response.headers.get("content-disposition", "")
        assert len(receipt_response.content) > 0  # PDF has content
        
        print(f"✓ PDF receipt downloaded successfully for transaction {tx_id[:8]}...")
        print(f"  - Content-Type: {receipt_response.headers.get('content-type')}")
        print(f"  - Size: {len(receipt_response.content)} bytes")
    
    def test_receipt_not_found_for_invalid_transaction(self, user_token):
        """Test that receipt returns 404 for non-existent transaction"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/transactions/invalid-tx-id/receipt", headers=headers)
        assert response.status_code == 404
        print("✓ Receipt endpoint correctly returns 404 for invalid transaction")
    
    def test_receipt_requires_authentication(self):
        """Test that receipt download requires authentication"""
        response = requests.get(f"{BASE_URL}/api/transactions/some-tx-id/receipt")
        assert response.status_code == 401
        print("✓ Receipt endpoint correctly requires authentication")


class TestNotificationsAPI:
    """Notifications API Tests"""
    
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
    
    def test_get_notifications(self, user_token):
        """Test /api/notifications endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/notifications", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "notifications" in data
        assert "unread_count" in data
        assert isinstance(data["notifications"], list)
        assert isinstance(data["unread_count"], int)
        
        print(f"✓ Notifications endpoint working")
        print(f"  - Notifications count: {len(data['notifications'])}")
        print(f"  - Unread count: {data['unread_count']}")
    
    def test_notifications_requires_auth(self):
        """Test that notifications require authentication"""
        response = requests.get(f"{BASE_URL}/api/notifications")
        assert response.status_code == 401
        print("✓ Notifications endpoint correctly requires authentication")
    
    def test_get_notification_settings(self, user_token):
        """Test /api/notifications/settings GET endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/notifications/settings", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "user_id" in data
        assert "payment_notifications" in data
        assert "expiry_notifications" in data
        assert "expiry_days_before" in data
        
        # Verify default values
        assert isinstance(data["payment_notifications"], bool)
        assert isinstance(data["expiry_notifications"], bool)
        assert isinstance(data["expiry_days_before"], int)
        
        print(f"✓ Notification settings GET endpoint working")
        print(f"  - Payment notifications: {data['payment_notifications']}")
        print(f"  - Expiry notifications: {data['expiry_notifications']}")
        print(f"  - Expiry days before: {data['expiry_days_before']}")
    
    def test_update_notification_settings(self, user_token):
        """Test /api/notifications/settings PUT endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        
        # Update settings
        response = requests.put(
            f"{BASE_URL}/api/notifications/settings?payment_notifications=false&expiry_notifications=true&expiry_days_before=7",
            headers=headers
        )
        assert response.status_code == 200
        data = response.json()
        assert data["success"] == True
        
        # Verify settings were updated
        get_response = requests.get(f"{BASE_URL}/api/notifications/settings", headers=headers)
        settings = get_response.json()
        assert settings["payment_notifications"] == False
        assert settings["expiry_notifications"] == True
        assert settings["expiry_days_before"] == 7
        
        # Reset to defaults
        requests.put(
            f"{BASE_URL}/api/notifications/settings?payment_notifications=true&expiry_notifications=true&expiry_days_before=3",
            headers=headers
        )
        
        print("✓ Notification settings PUT endpoint working")
    
    def test_notification_settings_requires_auth(self):
        """Test that notification settings require authentication"""
        response = requests.get(f"{BASE_URL}/api/notifications/settings")
        assert response.status_code == 401
        print("✓ Notification settings correctly requires authentication")


class TestTVSubscriptionsDashboard:
    """TV Subscriptions Dashboard Tests"""
    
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
    
    def test_subscriptions_dashboard(self, user_token):
        """Test /api/subscriptions/dashboard endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/subscriptions/dashboard", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify response structure
        assert "subscriptions" in data
        assert "total_spent" in data
        assert "active_count" in data
        assert "expiring_soon" in data
        assert "expired" in data
        assert "monthly_history" in data
        assert "provider_breakdown" in data
        
        assert isinstance(data["subscriptions"], list)
        assert isinstance(data["total_spent"], (int, float))
        assert isinstance(data["active_count"], int)
        
        # Verify provider breakdown
        assert "DSTV" in data["provider_breakdown"]
        assert "GOTV" in data["provider_breakdown"]
        
        print(f"✓ Subscriptions dashboard endpoint working")
        print(f"  - Total subscriptions: {len(data['subscriptions'])}")
        print(f"  - Total spent: MWK {data['total_spent']}")
        print(f"  - Active count: {data['active_count']}")
        print(f"  - Expiring soon: {len(data['expiring_soon'])}")
        print(f"  - Expired: {len(data['expired'])}")
        
        # Verify subscription structure if any exist
        if data["subscriptions"]:
            sub = data["subscriptions"][0]
            assert "provider_code" in sub
            assert "account_number" in sub
            assert "total_spent" in sub
            assert "status" in sub
            assert sub["status"] in ["active", "expiring_soon", "expired", "unknown"]
            assert "subscription_count" in sub
            assert "recent_transactions" in sub
            print(f"  - First subscription: {sub['provider_code']} - {sub['account_number']} ({sub['status']})")
    
    def test_subscriptions_dashboard_requires_auth(self):
        """Test that subscriptions dashboard requires authentication"""
        response = requests.get(f"{BASE_URL}/api/subscriptions/dashboard")
        assert response.status_code == 401
        print("✓ Subscriptions dashboard correctly requires authentication")
    
    def test_subscription_history(self, user_token):
        """Test /api/subscriptions/{account_number}/history endpoint"""
        headers = {"Authorization": f"Bearer {user_token}"}
        
        # First get subscriptions to find an account
        dashboard_response = requests.get(f"{BASE_URL}/api/subscriptions/dashboard", headers=headers)
        subscriptions = dashboard_response.json().get("subscriptions", [])
        
        if not subscriptions:
            pytest.skip("No subscriptions available for testing")
        
        account_number = subscriptions[0]["account_number"]
        
        # Get history
        response = requests.get(f"{BASE_URL}/api/subscriptions/{account_number}/history", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        # Verify response structure
        assert "account_number" in data
        assert "provider_code" in data
        assert "provider_name" in data
        assert "packages_available" in data
        assert "stats" in data
        assert "transactions" in data
        assert "renewal_recommendation" in data
        
        # Verify stats structure
        assert "total_spent" in data["stats"]
        assert "total_renewals" in data["stats"]
        assert "most_used_package" in data["stats"]
        
        # Verify packages available
        assert isinstance(data["packages_available"], list)
        if data["packages_available"]:
            pkg = data["packages_available"][0]
            assert "name" in pkg
            assert "code" in pkg
            assert "price" in pkg
        
        print(f"✓ Subscription history endpoint working for {account_number}")
        print(f"  - Provider: {data['provider_name']}")
        print(f"  - Total spent: MWK {data['stats']['total_spent']}")
        print(f"  - Total renewals: {data['stats']['total_renewals']}")
        print(f"  - Most used package: {data['stats']['most_used_package']}")
        print(f"  - Packages available: {len(data['packages_available'])}")
    
    def test_subscription_history_not_found(self, user_token):
        """Test subscription history returns 404 for non-existent account"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/subscriptions/NONEXISTENT123/history", headers=headers)
        assert response.status_code == 404
        print("✓ Subscription history correctly returns 404 for non-existent account")
    
    def test_subscription_history_requires_auth(self):
        """Test that subscription history requires authentication"""
        response = requests.get(f"{BASE_URL}/api/subscriptions/1234567890/history")
        assert response.status_code == 401
        print("✓ Subscription history correctly requires authentication")


class TestDashboardExpiringSubscriptions:
    """Test expiring subscriptions in dashboard stats"""
    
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
    
    def test_dashboard_stats_includes_expiring_subscriptions(self, user_token):
        """Test that dashboard stats includes expiring_subscriptions field"""
        headers = {"Authorization": f"Bearer {user_token}"}
        response = requests.get(f"{BASE_URL}/api/dashboard/stats", headers=headers)
        assert response.status_code == 200
        data = response.json()
        
        assert "expiring_subscriptions" in data
        assert isinstance(data["expiring_subscriptions"], list)
        
        # If there are expiring subscriptions, verify structure
        if data["expiring_subscriptions"]:
            sub = data["expiring_subscriptions"][0]
            assert "id" in sub
            assert "provider_code" in sub
            assert "account_number" in sub
            assert "expires_at" in sub
            assert "days_left" in sub
        
        print(f"✓ Dashboard stats includes expiring_subscriptions")
        print(f"  - Expiring subscriptions count: {len(data['expiring_subscriptions'])}")


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
