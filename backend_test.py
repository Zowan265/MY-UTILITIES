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
        """Test providers listing including TV providers"""
        print("\n🏢 Testing Providers...")
        
        response, success = self.make_request('GET', '/providers')
        if success:
            providers = response.json()
            expected_providers = ['ESCOM', 'LWB', 'BWB', 'NRWB', 'DSTV', 'GOTV']
            
            if isinstance(providers, list) and len(providers) >= 6:
                provider_codes = [p.get('code') for p in providers]
                missing = [code for code in expected_providers if code not in provider_codes]
                
                # Check TV providers specifically
                tv_providers = [p for p in providers if p.get('type') == 'tv']
                dstv_provider = next((p for p in providers if p.get('code') == 'DSTV'), None)
                gotv_provider = next((p for p in providers if p.get('code') == 'GOTV'), None)
                
                if not missing:
                    success_msg = f"Found all {len(providers)} providers: {', '.join(provider_codes)}"
                    if tv_providers:
                        success_msg += f" (including {len(tv_providers)} TV providers)"
                    return self.log_result("Providers List", True, success_msg, providers)
                else:
                    return self.log_result("Providers List", False, f"Missing providers: {missing}")
            else:
                return self.log_result("Providers List", False, f"Expected at least 6 providers, got {len(providers) if isinstance(providers, list) else 0}")
        else:
            return self.log_result("Providers List", False, f"Failed to fetch providers - Status: {response.status_code if response else 'No Response'}")

    def test_individual_provider(self):
        """Test individual provider endpoint"""
        response, success = self.make_request('GET', '/providers/ESCOM')
        if success:
            provider = response.json()
            if provider.get('code') == 'ESCOM' and provider.get('type') == 'electricity':
                self.log_result("Individual Provider (ESCOM)", True, f"ESCOM provider details retrieved", provider)
            else:
                self.log_result("Individual Provider (ESCOM)", False, f"Invalid ESCOM provider data")
        else:
            self.log_result("Individual Provider (ESCOM)", False, f"Failed to fetch ESCOM provider - Status: {response.status_code if response else 'No Response'}")

    def test_tv_providers(self):
        """Test TV providers specifically"""
        print("\n📺 Testing TV Providers...")
        
        # Test DStv provider
        response, success = self.make_request('GET', '/providers/DSTV')
        if success:
            dstv = response.json()
            if (dstv.get('code') == 'DSTV' and 
                dstv.get('type') == 'tv' and 
                dstv.get('account_label') == 'Smart Card Number' and
                isinstance(dstv.get('packages'), list) and
                len(dstv.get('packages')) == 6):
                
                packages = [pkg.get('name') for pkg in dstv.get('packages')]
                expected_dstv_packages = ['DStv Premium', 'DStv Compact Plus', 'DStv Compact', 'DStv Family', 'DStv Access', 'DStv Lite']
                if all(pkg in packages for pkg in expected_dstv_packages):
                    self.log_result("DStv Provider", True, f"DStv provider with 6 packages: {', '.join(packages)}", dstv)
                else:
                    self.log_result("DStv Provider", False, f"Missing DStv packages. Found: {packages}")
            else:
                self.log_result("DStv Provider", False, f"Invalid DStv provider structure")
        else:
            self.log_result("DStv Provider", False, f"Failed to fetch DStv provider - Status: {response.status_code if response else 'No Response'}")
        
        # Test GOtv provider
        response, success = self.make_request('GET', '/providers/GOTV')
        if success:
            gotv = response.json()
            if (gotv.get('code') == 'GOTV' and 
                gotv.get('type') == 'tv' and 
                gotv.get('account_label') == 'IUC Number' and
                isinstance(gotv.get('packages'), list) and
                len(gotv.get('packages')) == 5):
                
                packages = [pkg.get('name') for pkg in gotv.get('packages')]
                expected_gotv_packages = ['GOtv Supa', 'GOtv Max', 'GOtv Plus', 'GOtv Value', 'GOtv Lite']
                if all(pkg in packages for pkg in expected_gotv_packages):
                    self.log_result("GOtv Provider", True, f"GOtv provider with 5 packages: {', '.join(packages)}", gotv)
                else:
                    self.log_result("GOtv Provider", False, f"Missing GOtv packages. Found: {packages}")
            else:
                self.log_result("GOtv Provider", False, f"Invalid GOtv provider structure")
        else:
            self.log_result("GOtv Provider", False, f"Failed to fetch GOtv provider - Status: {response.status_code if response else 'No Response'}")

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

    def test_paychangu_integration(self):
        """Test PayChangu payment integration"""
        print("\n💳 Testing PayChangu Payment Integration...")
        
        if not self.token:
            return self.log_result("PayChangu Integration", False, "No authentication token available")
        
        # Create TV transaction for PayChangu payment
        tx_data = {
            "provider_code": "DSTV",
            "account_number": "9876543210",
            "amount": 35000.0,
            "package_name": "DStv Compact"
        }
        
        response, success = self.make_request('POST', '/transactions', tx_data)
        if not success:
            return self.log_result("PayChangu Transaction", False, f"Failed to create transaction - Status: {response.status_code if response else 'No Response'}")
        
        transaction = response.json()
        tx_id = transaction.get('id')
        
        # Check if expires_at is set for TV subscription
        expires_at = transaction.get('expires_at')
        if expires_at:
            self.log_result("TV Expires At Field", True, f"TV subscription expires_at set: {expires_at}")
        else:
            self.log_result("TV Expires At Field", False, "No expires_at field for TV subscription")
        
        # Test PayChangu payment initiation
        response, success = self.make_request('POST', f'/payments/initiate?transaction_id={tx_id}')
        if success:
            payment_response = response.json()
            
            # Check if we get PayChangu URL (when real keys are configured)
            if payment_response.get('payment_url') and 'paychangu' in payment_response.get('payment_url', '').lower():
                self.log_result("PayChangu Redirect", True, f"PayChangu checkout URL generated: {payment_response.get('payment_url')}")
            elif payment_response.get('demo_mode'):
                self.log_result("PayChangu Demo Mode", True, "PayChangu in demo mode - payment processed instantly")
            else:
                self.log_result("PayChangu Integration", False, "No PayChangu URL or demo mode response")
        else:
            self.log_result("PayChangu Integration", False, f"Failed PayChangu payment - Status: {response.status_code if response else 'No Response'}")
        
        return True

    def test_webhook_endpoint(self):
        """Test PayChangu webhook handling"""
        print("\n🔗 Testing PayChangu Webhook...")
        
        # Simulate PayChangu webhook payload
        webhook_payload = {
            "status": "successful",
            "tx_ref": "TEST_REF_123",
            "data": {
                "status": "successful",
                "tx_ref": "TEST_REF_123"
            }
        }
        
        response, success = self.make_request('POST', '/webhook/paychangu', webhook_payload)
        if success:
            webhook_response = response.json()
            if webhook_response.get('received'):
                return self.log_result("PayChangu Webhook", True, f"Webhook processed successfully")
            else:
                return self.log_result("PayChangu Webhook", False, "Webhook not processed correctly")
        else:
            return self.log_result("PayChangu Webhook", False, f"Webhook failed - Status: {response.status_code if response else 'No Response'}")

    def test_reminder_settings(self):
        """Test subscription reminder settings CRUD"""
        print("\n🔔 Testing Subscription Reminder Settings...")
        
        if not self.token:
            return self.log_result("Reminder Settings", False, "No authentication token available")
        
        # Create reminder setting
        reminder_data = {
            "provider_code": "DSTV",
            "account_number": "1234567890",
            "reminder_days": 3,
            "reminder_enabled": True
        }
        
        response, success = self.make_request('POST', '/reminders', reminder_data)
        if not success:
            return self.log_result("Create Reminder", False, f"Failed to create reminder - Status: {response.status_code if response else 'No Response'}")
        
        reminder = response.json()
        reminder_id = reminder.get('id')
        self.log_result("Create Reminder", True, f"Reminder created with ID: {reminder_id}")
        
        # Get all reminders
        response, success = self.make_request('GET', '/reminders')
        if success:
            reminders = response.json()
            if isinstance(reminders, list) and len(reminders) > 0:
                self.log_result("List Reminders", True, f"Retrieved {len(reminders)} reminders")
            else:
                self.log_result("List Reminders", False, "No reminders found after creation")
        else:
            self.log_result("List Reminders", False, f"Failed to list reminders - Status: {response.status_code if response else 'No Response'}")
        
        # Delete reminder
        if reminder_id:
            response, success = self.make_request('DELETE', f'/reminders/{reminder_id}')
            if success:
                return self.log_result("Delete Reminder", True, "Reminder deleted successfully")
            else:
                return self.log_result("Delete Reminder", False, f"Failed to delete reminder - Status: {response.status_code if response else 'No Response'}")

    def test_expiring_subscriptions(self):
        """Test expiring subscriptions endpoint"""
        print("\n⏰ Testing Expiring Subscriptions...")
        
        if not self.token:
            return self.log_result("Expiring Subscriptions", False, "No authentication token available")
        
        # Test default expiring subscriptions (7 days)
        response, success = self.make_request('GET', '/subscriptions/expiring')
        if success:
            expiring_data = response.json()
            if 'expiring_subscriptions' in expiring_data and 'total' in expiring_data:
                total = expiring_data.get('total', 0)
                self.log_result("Expiring Subscriptions Default", True, f"Found {total} expiring subscriptions")
            else:
                self.log_result("Expiring Subscriptions Default", False, "Invalid expiring subscriptions response format")
        else:
            self.log_result("Expiring Subscriptions Default", False, f"Failed to get expiring subscriptions - Status: {response.status_code if response else 'No Response'}")
        
        # Test with custom days parameter
        response, success = self.make_request('GET', '/subscriptions/expiring?days=30')
        if success:
            expiring_data = response.json()
            if 'expiring_subscriptions' in expiring_data:
                return self.log_result("Expiring Subscriptions Custom", True, f"Custom days parameter works")
            else:
                return self.log_result("Expiring Subscriptions Custom", False, "Custom days parameter failed")
        else:
            return self.log_result("Expiring Subscriptions Custom", False, f"Failed expiring subscriptions custom - Status: {response.status_code if response else 'No Response'}")

    def test_reminder_check_endpoint(self):
        """Test reminder check/send endpoint"""
        response, success = self.make_request('POST', '/reminders/check')
        if success:
            check_data = response.json()
            if 'checked' in check_data and 'reminders_sent' in check_data:
                checked = check_data.get('checked', 0)
                sent = check_data.get('reminders_sent', 0)
                return self.log_result("Reminder Check", True, f"Checked {checked} reminders, sent {sent}")
            else:
                return self.log_result("Reminder Check", False, "Invalid reminder check response format")
        else:
            return self.log_result("Reminder Check", False, f"Failed reminder check - Status: {response.status_code if response else 'No Response'}")

    def test_dashboard_expiring_stats(self):
        """Test dashboard stats including expiring subscriptions"""
        print("\n📊 Testing Dashboard Expiring Stats...")
        
        if not self.token:
            return self.log_result("Dashboard Expiring Stats", False, "No authentication token available")
        
        response, success = self.make_request('GET', '/dashboard/stats')
        if success:
            stats = response.json()
            required_fields = ['total_spent', 'total_tokens', 'saved_accounts', 'recent_transactions', 'expiring_subscriptions']
            
            if all(field in stats for field in required_fields):
                expiring_subs = stats.get('expiring_subscriptions', [])
                return self.log_result("Dashboard Expiring Stats", True, f"Dashboard includes {len(expiring_subs)} expiring subscriptions")
            else:
                missing = [field for field in required_fields if field not in stats]
                return self.log_result("Dashboard Expiring Stats", False, f"Missing fields in stats: {missing}")
        else:
            return self.log_result("Dashboard Expiring Stats", False, f"Failed to get dashboard stats - Status: {response.status_code if response else 'No Response'}")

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
        
        # Test TV providers specifically
        self.test_tv_providers()
        
        # Test authentication flow
        if not self.test_otp_flow():
            print("❌ Authentication failed, stopping authenticated tests")
            return False
        
        # Test authenticated endpoints
        self.test_auth_me_endpoint()
        self.test_profile_update()
        self.test_dashboard_stats()
        self.test_dashboard_expiring_stats()
        self.test_saved_accounts_flow()
        
        # Test transaction flow (includes payment and sharing)
        self.test_transaction_flow()
        self.test_tv_subscription_flow()
        self.test_transaction_history()
        
        # Test NEW PayChangu & Reminder Features
        self.test_paychangu_integration()
        self.test_webhook_endpoint()
        self.test_reminder_settings()
        self.test_expiring_subscriptions()
        self.test_reminder_check_endpoint()
        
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
    def test_tv_subscription_flow(self):
        """Test TV subscription transaction flow"""
        print("\n📺 Testing TV Subscription Flow...")
        
        if not self.token:
            return self.log_result("TV Subscription Flow", False, "No authentication token available")
        
        # Test DStv subscription
        tx_data = {
            "provider_code": "DSTV",
            "account_number": "9876543210",  # Smart card number
            "amount": 35000.0,  # DStv Compact price
        }
        
        response, success = self.make_request('POST', '/transactions', tx_data)
        if not success:
            return self.log_result("Create DStv Transaction", False, f"Failed to create DStv transaction - Status: {response.status_code if response else 'No Response'}")
        
        transaction = response.json()
        tx_id = transaction.get('id')
        self.log_result("Create DStv Transaction", True, f"DStv transaction created with ID: {tx_id}")
        
        # Initiate payment (demo mode)
        response, success = self.make_request('POST', f'/payments/initiate?transaction_id={tx_id}')
        if success:
            payment_response = response.json()
            if payment_response.get('success') and payment_response.get('demo_mode'):
                updated_tx = payment_response.get('transaction', {})
                token = updated_tx.get('token')
                token_units = updated_tx.get('token_units')
                if token:
                    # For TV subscriptions, token_units should represent days
                    self.log_result("DStv Payment Processing", True, f"DStv payment successful, confirmation: {token}, days: {token_units}")
                    return True
                else:
                    return self.log_result("DStv Payment Processing", False, "No confirmation code generated for DStv")
            else:
                return self.log_result("DStv Payment Processing", False, "DStv payment processing failed")
        else:
            return self.log_result("DStv Payment Processing", False, f"Failed to initiate DStv payment - Status: {response.status_code if response else 'No Response'}")

        # Test GOtv subscription
        tx_data = {
            "provider_code": "GOTV",
            "account_number": "1234567890",  # IUC number
            "amount": 6500.0,  # GOtv Plus price
        }
        
        response, success = self.make_request('POST', '/transactions', tx_data)
        if not success:
            return self.log_result("Create GOtv Transaction", False, f"Failed to create GOtv transaction - Status: {response.status_code if response else 'No Response'}")
        
        transaction = response.json()
        tx_id = transaction.get('id')
        self.log_result("Create GOtv Transaction", True, f"GOtv transaction created with ID: {tx_id}")
        
        # Initiate payment (demo mode)
        response, success = self.make_request('POST', f'/payments/initiate?transaction_id={tx_id}')
        if success:
            payment_response = response.json()
            if payment_response.get('success') and payment_response.get('demo_mode'):
                updated_tx = payment_response.get('transaction', {})
                token = updated_tx.get('token')
                if token:
                    self.log_result("GOtv Payment Processing", True, f"GOtv payment successful, confirmation: {token}")
                    return True
                else:
                    return self.log_result("GOtv Payment Processing", False, "No confirmation code generated for GOtv")
            else:
                return self.log_result("GOtv Payment Processing", False, "GOtv payment processing failed")
        else:
            return self.log_result("GOtv Payment Processing", False, f"Failed to initiate GOtv payment - Status: {response.status_code if response else 'No Response'}")
        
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