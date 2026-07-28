import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../routes/app_routes.dart';
import '../services/session_timeout_service.dart';
import '../services/supabase_service.dart';
import './app_navigation.dart';

class AppScaffold extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const AppScaffold({required this.navigationShell, super.key});

  @override
  State<AppScaffold> createState() => _AppScaffoldState();
}

class _AppScaffoldState extends State<AppScaffold> with WidgetsBindingObserver {
  bool _dialogVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSessionTimeout();
  }

  Future<void> _startSessionTimeout() async {
    if (!SupabaseService.instance.isLoggedIn) return;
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
        title: Row(
          children: [
            Icon(
              Icons.lock_clock_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            const Text('Session Expired'),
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
    await SupabaseService.instance.signOut();
    await SessionTimeoutService.instance.clearLastActivity();
    if (mounted) context.go(AppRoutes.loginScreen);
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
      child: Scaffold(
        body: widget.navigationShell,
        bottomNavigationBar: AppNavigation(
          navigationShell: widget.navigationShell,
        ),
      ),
    );
  }
}
