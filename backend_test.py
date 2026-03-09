#!/usr/bin/env python3

import requests
import sys
import json
from datetime import datetime
import time

class UtilitiesAPITester:
    def __init__(self, base_url="https://smartpay-utility.preview.emergentagent.com"):
        self.base_url = base_url.rstrip('/')
        self.api_url = f"{self.base_url}/api"
        self.token = None
        self.user_id = None
        self.phone = None
        self.tests_run = 0
        self.tests_passed = 0
        self.test_results = []
        print(f"🚀 Testing My Utilities API at: {self.api_url}")

    def log_result(self, test_name, success, message, response_data=None):
        """Log test result"""
        self.tests_run += 1
        if success:
            self.tests_passed += 1
            print(f"✅ {test_name}: {message}")
            status = "PASS"
        else:
            print(f"❌ {test_name}: {message}")
            status = "FAIL"
        
        self.test_results.append({
            "test": test_name,
            "status": status,
            "message": message,
            "response": response_data
        })
        return success

    def make_request(self, method, endpoint, data=None, expected_status=200):
        """Make HTTP request with proper headers"""
        url = f"{self.api_url}/{endpoint.lstrip('/')}"
        headers = {'Content-Type': 'application/json'}
        
        if self.token:
            headers['Authorization'] = f'Bearer {self.token}'
        
        try:
            if method == 'GET':
                response = requests.get(url, headers=headers, timeout=30)
            elif method == 'POST':
                response = requests.post(url, json=data, headers=headers, timeout=30)
            elif method == 'PUT':
                response = requests.put(url, json=data, headers=headers, timeout=30)
            elif method == 'DELETE':
                response = requests.delete(url, headers=headers, timeout=30)
            
            return response, response.status_code == expected_status
        except Exception as e:
            print(f"Request failed: {str(e)}")
            return None, False

    def test_health_check(self):
        """Test basic API health"""
        print("\n🔍 Testing API Health...")
        
        # Test root endpoint
        response, success = self.make_request('GET', '/')
        if success:
            data = response.json()
            return self.log_result("API Root", True, f"API accessible - {data.get('message', 'OK')}", data)
        else:
            return self.log_result("API Root", False, f"API not accessible - Status: {response.status_code if response else 'No Response'}")

    def test_health_endpoint(self):
        """Test health endpoint"""
        response, success = self.make_request('GET', '/health')
        if success:
            data = response.json()
            return self.log_result("Health Check", True, f"Status: {data.get('status', 'unknown')}", data)
        else:
            return self.log_result("Health Check", False, f"Health endpoint failed - Status: {response.status_code if response else 'No Response'}")

    def test_providers_endpoint(self):
        """Test providers listing"""
        print("\n🏢 Testing Providers...")
        
        response, success = self.make_request('GET', '/providers')
        if success:
            providers = response.json()
            expected_providers = ['ESCOM', 'LWB', 'BWB', 'NRWB']
            
            if isinstance(providers, list) and len(providers) >= 4:
                provider_codes = [p.get('code') for p in providers]
                missing = [code for code in expected_providers if code not in provider_codes]
                
                if not missing:
                    return self.log_result("Providers List", True, f"Found all {len(providers)} providers: {', '.join(provider_codes)}", providers)
                else:
                    return self.log_result("Providers List", False, f"Missing providers: {missing}")
            else:
                return self.log_result("Providers List", False, f"Expected list of providers, got: {type(providers)}")
        else:
            return self.log_result("Providers List", False, f"Failed to fetch providers - Status: {response.status_code if response else 'No Response'}")

    def test_individual_provider(self):
        """Test individual provider endpoint"""
        response, success = self.make_request('GET', '/providers/ESCOM')
        if success:
            provider = response.json()
            if provider.get('code') == 'ESCOM' and provider.get('type') == 'electricity':
                return self.log_result("Individual Provider", True, f"ESCOM provider details retrieved", provider)
            else:
                return self.log_result("Individual Provider", False, f"Invalid provider data")
        else:
            return self.log_result("Individual Provider", False, f"Failed to fetch ESCOM provider - Status: {response.status_code if response else 'No Response'}")

    def test_otp_flow(self):
        """Test OTP authentication flow"""
        print("\n📱 Testing OTP Authentication...")
        
        # Generate unique phone number for testing
        timestamp = str(int(time.time()))[-6:]  # Last 6 digits of timestamp
        self.phone = f"099{timestamp}"
        
        # Step 1: Send OTP
        otp_data = {"phone": self.phone}
        response, success = self.make_request('POST', '/auth/send-otp', otp_data)
        
        if not success:
            return self.log_result("Send OTP", False, f"Failed to send OTP - Status: {response.status_code if response else 'No Response'}")
        
        otp_response = response.json()
        dev_otp = otp_response.get('dev_otp')
        
        if not dev_otp:
            return self.log_result("Send OTP", False, "No dev_otp in response (demo mode should provide OTP)")
        
        self.log_result("Send OTP", True, f"OTP sent successfully, dev_otp: {dev_otp}")
        
        # Step 2: Verify OTP
        verify_data = {"phone": self.phone, "code": dev_otp}
        response, success = self.make_request('POST', '/auth/verify-otp', verify_data)
        
        if success:
            auth_response = response.json()
            self.token = auth_response.get('access_token')
            user_data = auth_response.get('user', {})
            self.user_id = user_data.get('id')
            
            if self.token and self.user_id:
                return self.log_result("Verify OTP", True, f"Authentication successful, user_id: {self.user_id}", auth_response)
            else:
                return self.log_result("Verify OTP", False, "Missing token or user_id in response")
        else:
            return self.log_result("Verify OTP", False, f"OTP verification failed - Status: {response.status_code if response else 'No Response'}")

    def test_auth_me_endpoint(self):
        """Test authenticated user endpoint"""
        if not self.token:
            return self.log_result("Auth Me", False, "No authentication token available")
        
        response, success = self.make_request('GET', '/auth/me')
        if success:
            user_data = response.json()
            if user_data.get('phone') == self.phone:
                return self.log_result("Auth Me", True, f"User data retrieved successfully", user_data)
            else:
                return self.log_result("Auth Me", False, "User data mismatch")
        else:
            return self.log_result("Auth Me", False, f"Failed to get user data - Status: {response.status_code if response else 'No Response'}")

    def test_profile_update(self):
        """Test profile update functionality"""
        if not self.token:
            return self.log_result("Profile Update", False, "No authentication token available")
        
        # Update profile with query parameters
        full_name = "Test User"
        email = "test@example.com"
        
        response, success = self.make_request('PUT', f'/auth/profile?full_name={full_name}&email={email}')
        if success:
            updated_user = response.json()
            if updated_user.get('full_name') == full_name and updated_user.get('email') == email:
                return self.log_result("Profile Update", True, f"Profile updated successfully", updated_user)
            else:
                return self.log_result("Profile Update", False, "Profile update data mismatch")
        else:
            return self.log_result("Profile Update", False, f"Failed to update profile - Status: {response.status_code if response else 'No Response'}")

    def test_dashboard_stats(self):
        """Test dashboard statistics"""
        print("\n📊 Testing Dashboard...")
        
        if not self.token:
            return self.log_result("Dashboard Stats", False, "No authentication token available")
        
        response, success = self.make_request('GET', '/dashboard/stats')
        if success:
            stats = response.json()
            required_fields = ['total_spent', 'total_tokens', 'saved_accounts', 'recent_transactions']
            
            if all(field in stats for field in required_fields):
                return self.log_result("Dashboard Stats", True, f"Dashboard stats retrieved", stats)
            else:
                missing = [field for field in required_fields if field not in stats]
                return self.log_result("Dashboard Stats", False, f"Missing fields in stats: {missing}")
        else:
            return self.log_result("Dashboard Stats", False, f"Failed to get dashboard stats - Status: {response.status_code if response else 'No Response'}")

    def test_saved_accounts_flow(self):
        """Test saved accounts CRUD operations"""
        print("\n💾 Testing Saved Accounts...")
        
        if not self.token:
            return self.log_result("Saved Accounts", False, "No authentication token available")
        
        # Create saved account
        account_data = {
            "provider_code": "ESCOM",
            "account_number": "12345678",
            "nickname": "Test Home",
            "location": {"name": "Blantyre", "code": "BT"}
        }
        
        response, success = self.make_request('POST', '/accounts', account_data, 200)
        if not success:
            return self.log_result("Create Account", False, f"Failed to create account - Status: {response.status_code if response else 'No Response'}")
        
        created_account = response.json()
        account_id = created_account.get('id')
        self.log_result("Create Account", True, f"Account created with ID: {account_id}")
        
        # Get saved accounts
        response, success = self.make_request('GET', '/accounts')
        if success:
            accounts = response.json()
            if isinstance(accounts, list) and len(accounts) > 0:
                self.log_result("List Accounts", True, f"Retrieved {len(accounts)} saved accounts")
            else:
                self.log_result("List Accounts", False, "No accounts found after creation")
        else:
            self.log_result("List Accounts", False, f"Failed to list accounts - Status: {response.status_code if response else 'No Response'}")
        
        # Delete saved account
        if account_id:
            response, success = self.make_request('DELETE', f'/accounts/{account_id}')
            if success:
                return self.log_result("Delete Account", True, f"Account deleted successfully")
            else:
                return self.log_result("Delete Account", False, f"Failed to delete account - Status: {response.status_code if response else 'No Response'}")

    def test_transaction_flow(self):
        """Test complete transaction flow"""
        print("\n💳 Testing Transaction Flow...")
        
        if not self.token:
            return self.log_result("Transaction Flow", False, "No authentication token available")
        
        # Create transaction
        tx_data = {
            "provider_code": "ESCOM",
            "account_number": "12345678",
            "amount": 1000.0,
            "location": {"name": "Blantyre", "code": "BT"}
        }
        
        response, success = self.make_request('POST', '/transactions', tx_data)
        if not success:
            return self.log_result("Create Transaction", False, f"Failed to create transaction - Status: {response.status_code if response else 'No Response'}")
        
        transaction = response.json()
        tx_id = transaction.get('id')
        self.log_result("Create Transaction", True, f"Transaction created with ID: {tx_id}")
        
        # Initiate payment (demo mode)
        response, success = self.make_request('POST', f'/payments/initiate?transaction_id={tx_id}')
        if success:
            payment_response = response.json()
            if payment_response.get('success') and payment_response.get('demo_mode'):
                updated_tx = payment_response.get('transaction', {})
                token = updated_tx.get('token')
                if token:
                    self.log_result("Payment Processing", True, f"Demo payment successful, token: {token}")
                    
                    # Test share token via SMS
                    share_data = {
                        "transaction_id": tx_id,
                        "method": "sms",
                        "recipient": "0991234567"
                    }
                    
                    response, success = self.make_request('POST', '/share-token', share_data)
                    if success:
                        share_response = response.json()
                        if share_response.get('demo_mode'):
                            self.log_result("Share Token SMS", True, "Token sharing via SMS (demo mode)")
                        else:
                            self.log_result("Share Token SMS", True, "Token shared via SMS")
                    else:
                        self.log_result("Share Token SMS", False, f"Failed to share token - Status: {response.status_code if response else 'No Response'}")
                    
                    # Test share token via Email
                    share_data["method"] = "email"
                    share_data["recipient"] = "test@example.com"
                    
                    response, success = self.make_request('POST', '/share-token', share_data)
                    if success:
                        share_response = response.json()
                        if share_response.get('demo_mode'):
                            self.log_result("Share Token Email", True, "Token sharing via Email (demo mode)")
                        else:
                            self.log_result("Share Token Email", True, "Token shared via Email")
                    else:
                        self.log_result("Share Token Email", False, f"Failed to share token via email - Status: {response.status_code if response else 'No Response'}")
                    
                    return True
                else:
                    return self.log_result("Payment Processing", False, "No token generated after payment")
            else:
                return self.log_result("Payment Processing", False, "Payment processing failed")
        else:
            return self.log_result("Payment Processing", False, f"Failed to initiate payment - Status: {response.status_code if response else 'No Response'}")

    def test_transaction_history(self):
        """Test transaction history listing"""
        if not self.token:
            return self.log_result("Transaction History", False, "No authentication token available")
        
        response, success = self.make_request('GET', '/transactions')
        if success:
            transactions = response.json()
            if isinstance(transactions, list):
                return self.log_result("Transaction History", True, f"Retrieved {len(transactions)} transactions")
            else:
                return self.log_result("Transaction History", False, "Invalid transaction history format")
        else:
            return self.log_result("Transaction History", False, f"Failed to get transaction history - Status: {response.status_code if response else 'No Response'}")

    def run_all_tests(self):
        """Run all API tests in sequence"""
        print("=" * 60)
        print("🧪 STARTING MY UTILITIES API COMPREHENSIVE TESTING")
        print("=" * 60)
        
        # Basic health checks
        if not self.test_health_check():
            print("❌ API not accessible, stopping tests")
            return False
        
        self.test_health_endpoint()
        
        # Test providers (no auth needed)
        if not self.test_providers_endpoint():
            print("⚠️  Provider endpoints failing")
        
        self.test_individual_provider()
        
        # Test authentication flow
        if not self.test_otp_flow():
            print("❌ Authentication failed, stopping authenticated tests")
            return False
        
        # Test authenticated endpoints
        self.test_auth_me_endpoint()
        self.test_profile_update()
        self.test_dashboard_stats()
        self.test_saved_accounts_flow()
        
        # Test transaction flow (includes payment and sharing)
        self.test_transaction_flow()
        self.test_transaction_history()
        
        # Print summary
        print("\n" + "=" * 60)
        print(f"📊 TEST SUMMARY")
        print("=" * 60)
        print(f"Tests Run: {self.tests_run}")
        print(f"Tests Passed: {self.tests_passed}")
        print(f"Tests Failed: {self.tests_run - self.tests_passed}")
        print(f"Success Rate: {(self.tests_passed/self.tests_run*100):.1f}%" if self.tests_run > 0 else "No tests run")
        
        # Print failed tests
        failed_tests = [result for result in self.test_results if result["status"] == "FAIL"]
        if failed_tests:
            print(f"\n❌ FAILED TESTS:")
            for test in failed_tests:
                print(f"  • {test['test']}: {test['message']}")
        else:
            print(f"\n✅ ALL TESTS PASSED!")
        
        return self.tests_passed == self.tests_run

def main():
    tester = UtilitiesAPITester()
    success = tester.run_all_tests()
    return 0 if success else 1

if __name__ == "__main__":
    sys.exit(main())