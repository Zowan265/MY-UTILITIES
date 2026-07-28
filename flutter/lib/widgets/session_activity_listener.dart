import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/session_timeout_service.dart';
import '../screens/login_screen.dart';

/// Tracks user activity and enforces persisted inactivity logout.
class SessionActivityListener extends StatefulWidget {
  final Widget child;

  const SessionActivityListener({required this.child, super.key});

  @override
  State<SessionActivityListener> createState() =>
      _SessionActivityListenerState();
}

class _SessionActivityListenerState extends State<SessionActivityListener>
    with WidgetsBindingObserver {
  bool _dialogVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimeout();
  }

  Future<void> _startTimeout() async {
    await SessionTimeoutService.instance.start(
      onTimeout: () {
        if (mounted) {
          _showTimeoutDialog();
        }
      },
    );
  }

  Future<void> _showTimeoutDialog() async {
    if (_dialogVisible || !mounted) return;
    _dialogVisible = true;
    SessionTimeoutService.instance.stop();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.lock_clock_rounded),
            SizedBox(width: 8),
            Text('Session Expired'),
          ],
        ),
        content: const Text(
          'Your session has expired due to inactivity. Please sign in again to continue.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Sign In Again'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    _dialogVisible = false;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    await auth.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      SessionTimeoutService.instance.recordActivity();
      return;
    }

    if (state == AppLifecycleState.resumed) {
      unawaited(_checkExpiredOnResume());
    }
  }

  Future<void> _checkExpiredOnResume() async {
    if (!mounted) return;
    if (await SessionTimeoutService.instance.hasExpiredSinceLastActivity()) {
      _showTimeoutDialog();
      return;
    }
    SessionTimeoutService.instance.resetActivity();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SessionTimeoutService.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => SessionTimeoutService.instance.resetActivity(),
      onPointerMove: (_) => SessionTimeoutService.instance.resetActivity(),
      child: widget.child,
    );
  }
}
