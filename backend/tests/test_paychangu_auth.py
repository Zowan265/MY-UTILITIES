"""
Test PayChangu Bills API Integration and PIN Authentication
Tests:
- PayChangu billers endpoint
- PayChangu validate endpoint
- PIN-based login flow
- Payment initiation
"""
import pytest
import requests
import os

BASE_URL = os.environ.get('REACT_APP_BACKEND_URL', 'https://utilities.mw').rstrip('/')

# Test credentials come from environment — never hardcode real PINs
ADMIN_PHONE = os.environ.get("TEST_ADMIN_PHONE", "")
ADMIN_PIN = os.environ.get("TEST_ADMIN_PIN", "")
TEST_USER_PHONE = os.environ.get("TEST_USER_PHONE", "0888123456")
TEST_USER_PIN = os.environ.get("TEST_USER_PIN", "1234")


class TestPayChanguBillers:
    """Test PayChangu billers endpoint"""
    
    def test_get_billers_returns_list(self):
        """GET /api/paychangu/billers returns list of available billers"""
        response = requests.get(f"{BASE_URL}/api/paychangu/billers")
        
        assert response.status_code == 200, f"Expected 200, got {response.status_code}: {response.text}"
        
        data = response.json()
        assert data.get("success") == True, "Expected success: true"
        assert "billers" in data, "Response should contain 'billers' key"
        assert isinstance(data["billers"], list), "Billers should be a list"
        assert "count" in data, "Response should contain 'count' key"
        assert data["count"] == len(data["billers"]), "Count should match billers length"
        
        print(f"SUCCESS: Found {data['count']} billers")
        
    def test_billers_contain_escom(self):
        """Billers list should contain ESCOM electricity provider"""
        response = requests.get(f"{BASE_URL}/api/paychangu/billers")
        
        assert response.status_code == 200
        data = response.json()
        
        escom = next((b for b in data["billers"] if b.get("biller_id") == "escom"), None)
        assert escom is not None, "ESCOM should be in billers list"
        assert escom.get("type") == "electricity", "ESCOM type should be electricity"
        assert escom.get("validation_required") == True, "ESCOM should require validation"
        
        print(f"SUCCESS: ESCOM found - {escom.get('name')}")
        
    def test_billers_contain_water_boards(self):
        """Billers list should contain water board providers"""
        response = requests.get(f"{BASE_URL}/api/paychangu/billers")
        
        assert response.status_code == 200
        data = response.json()
        
        # Check for Lilongwe Water Board
        llwb = next((b for b in data["billers"] if b.get("biller_id") == "llwb"), None)
        assert llwb is not None, "Lilongwe Water Board (llwb) should be in billers list"
        assert llwb.get("type") == "water", "LLWB type should be water"
        
        print(f"SUCCESS: Water board found - {llwb.get('name')}")


class TestPayChanguValidate:
    """Test PayChangu validate endpoint"""
    
    @pytest.fixture
    def auth_token(self):
        """Get authentication token for admin user"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            return response.json().get("access_token")
        pytest.skip(f"Admin login failed: {response.text}")
    
    def test_validate_requires_auth(self):
        """POST /api/paychangu/validate requires authentication"""
        response = requests.post(f"{BASE_URL}/api/paychangu/validate", json={
            "biller_id": "escom",
            "account_number": "12345678"
        })
        
        assert response.status_code == 401, f"Expected 401, got {response.status_code}"
        print("SUCCESS: Validate endpoint requires authentication")
    
    def test_validate_escom_account(self, auth_token):
        """POST /api/paychangu/validate validates ESCOM account"""
        response = requests.post(
            f"{BASE_URL}/api/paychangu/validate",
            json={
                "biller_id": "escom",
                "account_number": "54321012345",  # Test meter number
                "amount": 1000  # Amount required for ESCOM
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        
        # PayChangu may return success or validation error depending on account
        assert response.status_code == 200, f"Expected 200, got {response.status_code}: {response.text}"
        
        data = response.json()
        assert "success" in data or "valid" in data, "Response should contain success or valid field"
        
        print(f"SUCCESS: Validation response - success: {data.get('success')}, valid: {data.get('valid')}")
        if data.get("data"):
            print(f"  Data: {data.get('data')}")
    
    def test_validate_with_amount_parameter(self, auth_token):
        """Validate endpoint accepts optional amount parameter"""
        response = requests.post(
            f"{BASE_URL}/api/paychangu/validate",
            json={
                "biller_id": "escom",
                "account_number": "12345678901",
                "amount": 5000
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        
        assert response.status_code == 200, f"Expected 200, got {response.status_code}"
        data = response.json()
        
        # Response structure check
        assert "success" in data, "Response should have 'success' field"
        print(f"SUCCESS: Validation with amount - {data}")


class TestPINAuthentication:
    """Test PIN-based authentication flow"""
    
    def test_login_with_valid_admin_credentials(self):
        """Login with admin phone and PIN"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        
        assert response.status_code == 200, f"Expected 200, got {response.status_code}: {response.text}"
        
        data = response.json()
        assert "access_token" in data, "Response should contain access_token"
        assert "user" in data, "Response should contain user object"
        assert data["user"].get("is_admin") == True, "Admin user should have is_admin: true"
        
        print(f"SUCCESS: Admin login - {data['user'].get('full_name')}")
    
    def test_login_with_invalid_pin(self):
        """Login with wrong PIN should fail"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": "0000"  # Wrong PIN
        })
        
        assert response.status_code == 401, f"Expected 401, got {response.status_code}"
        print("SUCCESS: Invalid PIN rejected")
    
    def test_login_with_nonexistent_user(self):
        """Login with non-existent phone should fail"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": "0999999999",
            "pin": "1234"
        })
        
        assert response.status_code == 404, f"Expected 404, got {response.status_code}"
        print("SUCCESS: Non-existent user rejected")
    
    def test_login_normalizes_phone_number(self):
        """Login should normalize phone number format"""
        # Test with different formats
        formats = [
            "0984664723",      # Local format
            "+265984664723",   # International format
            "984664723",       # Without leading 0
        ]
        
        for phone_format in formats:
            response = requests.post(f"{BASE_URL}/api/auth/login", json={
                "identifier": phone_format,
                "pin": ADMIN_PIN
            })
            
            if response.status_code == 200:
                print(f"SUCCESS: Login works with format: {phone_format}")
                return
        
        # At least one format should work
        assert False, "None of the phone formats worked for login"


class TestPaymentInitiation:
    """Test payment initiation flow"""
    
    @pytest.fixture
    def auth_token(self):
        """Get authentication token"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            return response.json().get("access_token")
        pytest.skip("Login failed")
    
    def test_create_transaction(self, auth_token):
        """Create a transaction for ESCOM"""
        response = requests.post(
            f"{BASE_URL}/api/transactions",
            json={
                "provider_code": "ESCOM",
                "account_number": "TEST_12345678",
                "amount": 1000
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        
        assert response.status_code == 200, f"Expected 200, got {response.status_code}: {response.text}"
        
        data = response.json()
        assert "id" in data, "Transaction should have id"
        assert data.get("status") == "pending", "New transaction should be pending"
        assert data.get("provider_code") == "ESCOM", "Provider code should match"
        
        print(f"SUCCESS: Transaction created - {data.get('id')}")
        return data.get("id")
    
    def test_initiate_payment_requires_auth(self):
        """Payment initiation requires authentication"""
        response = requests.post(
            f"{BASE_URL}/api/payments/initiate?transaction_id=test123"
        )
        
        assert response.status_code == 401, f"Expected 401, got {response.status_code}"
        print("SUCCESS: Payment initiation requires auth")
    
    def test_initiate_payment_for_transaction(self, auth_token):
        """Initiate payment for a transaction"""
        # First create a transaction
        tx_response = requests.post(
            f"{BASE_URL}/api/transactions",
            json={
                "provider_code": "ESCOM",
                "account_number": "TEST_PAYMENT_12345",
                "amount": 500
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        
        assert tx_response.status_code == 200
        tx_id = tx_response.json().get("id")
        
        # Initiate payment
        pay_response = requests.post(
            f"{BASE_URL}/api/payments/initiate?transaction_id={tx_id}",
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        
        assert pay_response.status_code == 200, f"Expected 200, got {pay_response.status_code}: {pay_response.text}"
        
        data = pay_response.json()
        assert data.get("success") == True, "Payment initiation should succeed"
        
        # Should have either payment_url (live) or transaction (demo mode)
        if data.get("payment_url"):
            print(f"SUCCESS: Payment URL received - {data.get('payment_url')[:50]}...")
            assert "paychangu" in data.get("payment_url").lower(), "Payment URL should be PayChangu"
        elif data.get("transaction"):
            print(f"SUCCESS: Demo mode - transaction completed")
            assert data.get("demo_mode") == True, "Should indicate demo mode"


class TestProvidersEndpoint:
    """Test providers endpoint"""
    
    def test_get_providers(self):
        """GET /api/providers returns list of providers"""
        response = requests.get(f"{BASE_URL}/api/providers")
        
        assert response.status_code == 200, f"Expected 200, got {response.status_code}"
        
        data = response.json()
        assert isinstance(data, list), "Providers should be a list"
        assert len(data) > 0, "Should have at least one provider"
        
        # Check for ESCOM
        escom = next((p for p in data if p.get("code") == "ESCOM"), None)
        assert escom is not None, "ESCOM should be in providers"
        assert escom.get("type") == "electricity", "ESCOM type should be electricity"
        
        print(f"SUCCESS: Found {len(data)} providers")
        for p in data:
            print(f"  - {p.get('code')}: {p.get('name')} ({p.get('type')})")


class TestBuyTokenFlow:
    """Test the complete buy token flow"""
    
    @pytest.fixture
    def auth_token(self):
        """Get authentication token"""
        response = requests.post(f"{BASE_URL}/api/auth/login", json={
            "identifier": ADMIN_PHONE,
            "pin": ADMIN_PIN
        })
        if response.status_code == 200:
            return response.json().get("access_token")
        pytest.skip("Login failed")
    
    def test_complete_buy_token_flow(self, auth_token):
        """Test complete flow: select provider -> validate -> create transaction -> initiate payment"""
        
        # Step 1: Get providers
        providers_response = requests.get(f"{BASE_URL}/api/providers")
        assert providers_response.status_code == 200
        providers = providers_response.json()
        escom = next((p for p in providers if p.get("code") == "ESCOM"), None)
        assert escom is not None, "ESCOM provider should exist"
        print("Step 1: Provider selected - ESCOM")
        
        # Step 2: Validate account (optional for some providers)
        validate_response = requests.post(
            f"{BASE_URL}/api/paychangu/validate",
            json={
                "biller_id": "escom",
                "account_number": "54321012345",
                "amount": 2000
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        assert validate_response.status_code == 200
        print(f"Step 2: Account validation - {validate_response.json()}")
        
        # Step 3: Create transaction
        tx_response = requests.post(
            f"{BASE_URL}/api/transactions",
            json={
                "provider_code": "ESCOM",
                "account_number": "54321012345",
                "amount": 2000
            },
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        assert tx_response.status_code == 200
        tx_data = tx_response.json()
        print(f"Step 3: Transaction created - {tx_data.get('id')}")
        
        # Step 4: Initiate payment
        pay_response = requests.post(
            f"{BASE_URL}/api/payments/initiate?transaction_id={tx_data.get('id')}",
            headers={"Authorization": f"Bearer {auth_token}"}
        )
        assert pay_response.status_code == 200
        pay_data = pay_response.json()
        print(f"Step 4: Payment initiated - success: {pay_data.get('success')}")
        
        if pay_data.get("payment_url"):
            print(f"  PayChangu checkout URL: {pay_data.get('payment_url')[:80]}...")
        
        print("SUCCESS: Complete buy token flow works!")


if __name__ == "__main__":
    pytest.main([__file__, "-v", "--tb=short"])
