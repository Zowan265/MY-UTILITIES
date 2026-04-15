import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

// ============================================
// MAIN ENTRY POINT
// ============================================
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyUtilitiesApp());
}

// ============================================
// MAIN APP
// ============================================
class MyUtilitiesApp extends StatefulWidget {
  const MyUtilitiesApp({super.key});

  @override
  State<MyUtilitiesApp> createState() => _MyUtilitiesAppState();
}

class _MyUtilitiesAppState extends State<MyUtilitiesApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My Utilities',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.deepPurple,
        scaffoldBackgroundColor: const Color(0xFFFAFAFA),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF1F2937),
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF7C3AED),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF9FAFB),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF7C3AED), width: 2),
          ),
        ),
      ),
      home: const AuthChecker(),
    );
  }
}

// ============================================
// API SERVICE
// ============================================
class ApiService {
  // ⚠️ CHANGE THIS URL TO YOUR BACKEND
  static const String baseUrl = 'https://smartpay-utility.preview.emergentagent.com/api';
  
  // For Android emulator local testing: 'http://10.0.2.2:8001/api'
  // For iOS simulator local testing: 'http://localhost:8001/api'
  
  static String? token;

  static Map<String, String> get headers => {
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  static Future<Map<String, dynamic>> login(String identifier, String pin) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'identifier': identifier, 'pin': pin}),
    );
    return jsonDecode(response.body);
  }

  static Future<Map<String, dynamic>> register(String phone, String fullName, String pin, String? email) async {
    final body = {
      'phone': phone,
      'full_name': fullName,
      'pin': pin,
    };
    if (email != null && email.isNotEmpty) {
      body['email'] = email;
    }
    final response = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    return jsonDecode(response.body);
  }

  static Future<List<dynamic>> getProviders() async {
    final response = await http.get(Uri.parse('$baseUrl/providers'), headers: headers);
    return jsonDecode(response.body);
  }

  static Future<List<dynamic>> getTransactions() async {
    final response = await http.get(Uri.parse('$baseUrl/transactions'), headers: headers);
    return jsonDecode(response.body);
  }

  static Future<Map<String, dynamic>> createTransaction(String providerCode, String accountNumber, double amount) async {
    final response = await http.post(
      Uri.parse('$baseUrl/transactions'),
      headers: headers,
      body: jsonEncode({
        'provider_code': providerCode,
        'account_number': accountNumber,
        'amount': amount,
      }),
    );
    return jsonDecode(response.body);
  }

  static Future<Map<String, dynamic>> initiatePayment(String transactionId) async {
    final response = await http.post(
      Uri.parse('$baseUrl/payments/initiate?transaction_id=$transactionId'),
      headers: headers,
    );
    return jsonDecode(response.body);
  }
}

// ============================================
// AUTH CHECKER
// ============================================
class AuthChecker extends StatefulWidget {
  const AuthChecker({super.key});

  @override
  State<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends State<AuthChecker> {
  bool isLoading = true;
  bool isLoggedIn = false;
  Map<String, dynamic>? userData;

  @override
  void initState() {
    super.initState();
    checkAuth();
  }

  Future<void> checkAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final user = prefs.getString('user');
    
    if (token != null && user != null) {
      ApiService.token = token;
      setState(() {
        isLoggedIn = true;
        userData = jsonDecode(user);
        isLoading = false;
      });
    } else {
      setState(() {
        isLoading = false;
      });
    }
  }

  void login(String token, Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
    await prefs.setString('user', jsonEncode(user));
    ApiService.token = token;
    setState(() {
      isLoggedIn = true;
      userData = user;
    });
  }

  void logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user');
    ApiService.token = null;
    setState(() {
      isLoggedIn = false;
      userData = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: Color(0xFF7C3AED))),
      );
    }
    
    if (isLoggedIn) {
      return MainNavigation(user: userData!, onLogout: logout);
    }
    
    return LandingPage(onLogin: login);
  }
}

// ============================================
// LANDING PAGE
// ============================================
class LandingPage extends StatelessWidget {
  final Function(String, Map<String, dynamic>) onLogin;
  
  const LandingPage({super.key, required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF7C3AED), Color(0xFFA78BFA)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.bolt, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        const Text('My Utilities', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => LoginPage(onLogin: onLogin),
                        ));
                      },
                      child: const Text('Login'),
                    ),
                  ],
                ),
              ),
              
              // Hero
              Container(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text(
                      'Pay Your Utility\nBills in Seconds',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.2),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Buy electricity tokens, pay water bills, renew TV subscriptions.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => RegisterPage(onLogin: onLogin),
                        ));
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.rocket_launch),
                          SizedBox(width: 8),
                          Text('Get Started Free'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => LoginPage(onLogin: onLogin),
                        ));
                      },
                      child: const Text('Already have an account? Login'),
                    ),
                    const SizedBox(height: 32),
                    
                    // Stats
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _buildStat('50K+', 'Users'),
                        _buildStat('MWK 2B+', 'Transactions'),
                        _buildStat('99.9%', 'Uptime'),
                      ],
                    ),
                    
                    const SizedBox(height: 32),
                    
                    // Services
                    const Text('Our Services', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    _buildServiceCard(Icons.bolt, 'Electricity', 'Buy ESCOM tokens', const Color(0xFFFEF3C7), const Color(0xFFD97706)),
                    _buildServiceCard(Icons.water_drop, 'Water', 'Pay water bills', const Color(0xFFCFFAFE), const Color(0xFF0891B2)),
                    _buildServiceCard(Icons.tv, 'TV', 'Renew DStv & GOtv', const Color(0xFFDBEAFE), const Color(0xFF2563EB)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStat(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED))),
        Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 12)),
      ],
    );
  }

  Widget _buildServiceCard(IconData icon, String title, String subtitle, Color bgColor, Color iconColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: iconColor),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Text(subtitle, style: TextStyle(color: Colors.grey[600], fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================
// LOGIN PAGE
// ============================================
class LoginPage extends StatefulWidget {
  final Function(String, Map<String, dynamic>) onLogin;
  
  const LoginPage({super.key, required this.onLogin});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final identifierController = TextEditingController();
  final pinController = TextEditingController();
  bool isLoading = false;
  bool obscurePin = true;

  void doLogin() async {
    if (identifierController.text.isEmpty || pinController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await ApiService.login(identifierController.text, pinController.text);
      setState(() => isLoading = false);

      if (response['access_token'] != null) {
        widget.onLogin(response['access_token'], response['user']);
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(response['detail'] ?? 'Login failed'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connection error. Try again.'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 20),
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF7C3AED), Color(0xFFA78BFA)]),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.bolt, color: Colors.white, size: 36),
            ),
            const SizedBox(height: 16),
            const Text('My Utilities', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 32),
            
            // Demo credentials
            GestureDetector(
              onTap: () {
                identifierController.text = '0984664723';
                pinController.text = '7575';
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Demo credentials filled!'), backgroundColor: Color(0xFF10B981)),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.info_outline, size: 18, color: Color(0xFF166534)),
                        SizedBox(width: 8),
                        Text('Demo Credentials (Tap to fill)', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF166534))),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text('Phone: 0984664723 | PIN: 7575', style: TextStyle(fontFamily: 'monospace', color: Color(0xFF166534))),
                  ],
                ),
              ),
            ),
            
            const SizedBox(height: 24),
            
            TextField(
              controller: identifierController,
              decoration: const InputDecoration(
                labelText: 'Email or Phone',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: pinController,
              decoration: InputDecoration(
                labelText: 'PIN',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(obscurePin ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => obscurePin = !obscurePin),
                ),
              ),
              obscureText: obscurePin,
              keyboardType: TextInputType.number,
              maxLength: 6,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : doLogin,
                child: isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Login'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    identifierController.dispose();
    pinController.dispose();
    super.dispose();
  }
}

// ============================================
// REGISTER PAGE
// ============================================
class RegisterPage extends StatefulWidget {
  final Function(String, Map<String, dynamic>) onLogin;
  
  const RegisterPage({super.key, required this.onLogin});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final nameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final pinController = TextEditingController();
  final confirmPinController = TextEditingController();
  bool isLoading = false;

  void doRegister() async {
    if (nameController.text.isEmpty || phoneController.text.isEmpty || pinController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill required fields'), backgroundColor: Colors.red),
      );
      return;
    }
    if (pinController.text != confirmPinController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PINs do not match'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final response = await ApiService.register(
        phoneController.text,
        nameController.text,
        pinController.text,
        emailController.text,
      );
      setState(() => isLoading = false);

      if (response['id'] != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account created! Please login.'), backgroundColor: Color(0xFF10B981)),
        );
        Navigator.pushReplacement(context, MaterialPageRoute(
          builder: (_) => LoginPage(onLogin: widget.onLogin),
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(response['detail'] ?? 'Registration failed'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connection error'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Full Name *', prefixIcon: Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(labelText: 'Phone Number *', prefixIcon: Icon(Icons.phone_outlined)),
              keyboardType: TextInputType.phone,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailController,
              decoration: const InputDecoration(labelText: 'Email (Optional)', prefixIcon: Icon(Icons.email_outlined)),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: pinController,
              decoration: const InputDecoration(labelText: 'Create PIN *', prefixIcon: Icon(Icons.lock_outline)),
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: confirmPinController,
              decoration: const InputDecoration(labelText: 'Confirm PIN *', prefixIcon: Icon(Icons.lock_outline)),
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : doRegister,
                child: isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Create Account'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    pinController.dispose();
    confirmPinController.dispose();
    super.dispose();
  }
}

// ============================================
// MAIN NAVIGATION
// ============================================
class MainNavigation extends StatefulWidget {
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  
  const MainNavigation({super.key, required this.user, required this.onLogout});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(user: widget.user),
      const BuyTokenPage(),
      const HistoryPage(),
      ProfilePage(user: widget.user, onLogout: widget.onLogout),
    ];

    return Scaffold(
      body: pages[currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentIndex,
        onTap: (index) => setState(() => currentIndex = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF7C3AED),
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Buy'),
          BottomNavigationBarItem(icon: Icon(Icons.history), label: 'History'),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

// ============================================
// HOME PAGE
// ============================================
class HomePage extends StatefulWidget {
  final Map<String, dynamic> user;
  
  const HomePage({super.key, required this.user});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<dynamic> transactions = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadData();
  }

  Future<void> loadData() async {
    try {
      final data = await ApiService.getTransactions();
      setState(() {
        transactions = data.take(5).toList();
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userName = widget.user['full_name']?.toString().split(' ')[0] ?? 'User';

    return Scaffold(
      appBar: AppBar(
        title: Text('Hello, $userName! 👋', style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: loadData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Quick Actions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _buildQuickAction(Icons.bolt, 'Electricity', const Color(0xFFFEF3C7), const Color(0xFFD97706))),
                  const SizedBox(width: 12),
                  Expanded(child: _buildQuickAction(Icons.water_drop, 'Water', const Color(0xFFCFFAFE), const Color(0xFF0891B2))),
                  const SizedBox(width: 12),
                  Expanded(child: _buildQuickAction(Icons.tv, 'TV', const Color(0xFFDBEAFE), const Color(0xFF2563EB))),
                ],
              ),
              const SizedBox(height: 24),
              const Text('Recent Transactions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              if (isLoading)
                const Center(child: CircularProgressIndicator())
              else if (transactions.isEmpty)
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.receipt_long, size: 48, color: Colors.grey[400]),
                      const SizedBox(height: 12),
                      Text('No transactions yet', style: TextStyle(color: Colors.grey[600])),
                    ],
                  ),
                )
              else
                ...transactions.map((tx) => _buildTransactionItem(tx)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAction(IconData icon, String label, Color bgColor, Color iconColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: iconColor),
          ),
          const SizedBox(height: 8),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildTransactionItem(dynamic tx) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.bolt, color: Color(0xFFD97706)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tx['provider_code'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(tx['account_number'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
          Text('MWK ${tx['amount']?.toStringAsFixed(0) ?? '0'}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ============================================
// BUY TOKEN PAGE
// ============================================
class BuyTokenPage extends StatefulWidget {
  const BuyTokenPage({super.key});

  @override
  State<BuyTokenPage> createState() => _BuyTokenPageState();
}

class _BuyTokenPageState extends State<BuyTokenPage> {
  List<dynamic> providers = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadProviders();
  }

  Future<void> loadProviders() async {
    try {
      final data = await ApiService.getProviders();
      setState(() {
        providers = data;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Buy Token')),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Electricity', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...providers.where((p) => p['type'] == 'electricity').map((p) => _buildProviderCard(p)),
                const SizedBox(height: 24),
                const Text('Water', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...providers.where((p) => p['type'] == 'water').map((p) => _buildProviderCard(p)),
                const SizedBox(height: 24),
                const Text('TV Subscriptions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...providers.where((p) => p['type'] == 'tv').map((p) => _buildProviderCard(p)),
              ],
            ),
    );
  }

  Widget _buildProviderCard(dynamic provider) {
    IconData icon = Icons.bolt;
    Color bgColor = const Color(0xFFFEF3C7);
    Color iconColor = const Color(0xFFD97706);

    if (provider['type'] == 'water') {
      icon = Icons.water_drop;
      bgColor = const Color(0xFFCFFAFE);
      iconColor = const Color(0xFF0891B2);
    } else if (provider['type'] == 'tv') {
      icon = Icons.tv;
      bgColor = const Color(0xFFDBEAFE);
      iconColor = const Color(0xFF2563EB);
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(
          builder: (_) => BuyTokenFormPage(provider: provider),
        ));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: iconColor, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(provider['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  Text(provider['description'] ?? '', style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}

// ============================================
// BUY TOKEN FORM PAGE
// ============================================
class BuyTokenFormPage extends StatefulWidget {
  final dynamic provider;

  const BuyTokenFormPage({super.key, required this.provider});

  @override
  State<BuyTokenFormPage> createState() => _BuyTokenFormPageState();
}

class _BuyTokenFormPageState extends State<BuyTokenFormPage> {
  final accountController = TextEditingController();
  final amountController = TextEditingController();
  bool isLoading = false;

  void buyToken() async {
    if (accountController.text.isEmpty || amountController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all fields'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => isLoading = true);

    try {
      final txResponse = await ApiService.createTransaction(
        widget.provider['code'],
        accountController.text,
        double.parse(amountController.text),
      );

      if (txResponse['id'] != null) {
        final payResponse = await ApiService.initiatePayment(txResponse['id']);
        setState(() => isLoading = false);

        if (payResponse['demo_mode'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Token purchased! (Demo Mode)'), backgroundColor: Color(0xFF10B981)),
          );
          Navigator.pop(context);
        } else if (payResponse['checkout_url'] != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Opening payment page...'), backgroundColor: Color(0xFF10B981)),
          );
          Navigator.pop(context);
        }
      }
    } catch (e) {
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error. Try again.'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Buy ${widget.provider['name']}')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: accountController,
              decoration: InputDecoration(
                labelText: widget.provider['account_label'] ?? 'Account Number',
                prefixIcon: const Icon(Icons.numbers),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: amountController,
              decoration: const InputDecoration(
                labelText: 'Amount (MWK)',
                prefixIcon: Icon(Icons.payments_outlined),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 24),
            const Text('Quick Amounts', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [1000, 2000, 5000, 10000, 20000].map((amount) {
                return GestureDetector(
                  onTap: () => amountController.text = amount.toString(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('MWK $amount', style: const TextStyle(color: Color(0xFF7C3AED), fontWeight: FontWeight.w500)),
                  ),
                );
              }).toList(),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isLoading ? null : buyToken,
                child: isLoading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : const Text('Continue to Payment'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    accountController.dispose();
    amountController.dispose();
    super.dispose();
  }
}

// ============================================
// HISTORY PAGE
// ============================================
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<dynamic> transactions = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    loadTransactions();
  }

  Future<void> loadTransactions() async {
    try {
      final data = await ApiService.getTransactions();
      setState(() {
        transactions = data;
        isLoading = false;
      });
    } catch (e) {
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction History')),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : transactions.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_long, size: 64, color: Colors.grey[400]),
                      const SizedBox(height: 16),
                      Text('No transactions yet', style: TextStyle(color: Colors.grey[600])),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: loadTransactions,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: transactions.length,
                    itemBuilder: (context, index) {
                      final tx = transactions[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(tx['provider_code'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: tx['status'] == 'success' ? const Color(0xFFDCFCE7) : const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(tx['status'] ?? '', style: TextStyle(
                                    fontSize: 12,
                                    color: tx['status'] == 'success' ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                                  )),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('Account: ${tx['account_number']}', style: TextStyle(color: Colors.grey[600])),
                            Text('MWK ${tx['amount']?.toStringAsFixed(0)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED))),
                            if (tx['token'] != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(tx['token'], style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.bold))),
                                    IconButton(
                                      icon: const Icon(Icons.copy, size: 20),
                                      onPressed: () {
                                        Clipboard.setData(ClipboardData(text: tx['token']));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('Token copied!'), backgroundColor: Color(0xFF10B981)),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

// ============================================
// PROFILE PAGE
// ============================================
class ProfilePage extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback onLogout;
  
  const ProfilePage({super.key, required this.user, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: const Color(0xFF7C3AED),
                    child: Text(
                      (user['full_name'] ?? 'U')[0].toUpperCase(),
                      style: const TextStyle(fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(user['full_name'] ?? 'User', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text(user['phone'] ?? '', style: TextStyle(color: Colors.grey[600])),
                  if (user['email'] != null)
                    Text(user['email'], style: TextStyle(color: Colors.grey[600])),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _buildMenuItem(Icons.person_outline, 'Edit Profile'),
            _buildMenuItem(Icons.lock_outline, 'Change PIN'),
            _buildMenuItem(Icons.notifications_outlined, 'Notifications'),
            _buildMenuItem(Icons.help_outline, 'Help & Support'),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onLogout,
                icon: const Icon(Icons.logout),
                label: const Text('Logout'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red[50],
                  foregroundColor: Colors.red,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItem(IconData icon, String title) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey[600]),
          const SizedBox(width: 16),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w500))),
          Icon(Icons.chevron_right, color: Colors.grey[400]),
        ],
      ),
    );
  }
}
