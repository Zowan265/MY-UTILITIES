import 'package:flutter/material.dart';
import 'login_screen.dart';

/// Redirects to unified auth screen in register mode.
class RegisterScreen extends StatelessWidget {
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LoginScreen(startInRegisterMode: true);
  }
}
