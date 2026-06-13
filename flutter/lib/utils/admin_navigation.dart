import 'package:flutter/material.dart';
import '../screens/admin_dashboard_screen.dart';
import '../screens/app_unlock_screen.dart';
import '../services/app_unlock_service.dart';
import 'app_navigation.dart';

/// Opens the admin dashboard after app-guard unlock (when enabled).
Future<void> openAdminDashboard(BuildContext context) async {
  await AppUnlockService.initialize();
  if (!context.mounted) return;
  if (AppUnlockService.guardEnabled && !AppUnlockService.isUnlocked) {
    final unlocked = await AppNavigation.push<bool>(
      context,
      const AppUnlockScreen(),
    );
    if (unlocked != true || !context.mounted) return;
  }
  AppNavigation.push(context, const AdminDashboardScreen());
}
