import 'package:flutter/material.dart';

/// Shared navigation so iOS and Android use the same routes and transitions.
class AppNavigation {
  AppNavigation._();

  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(
      context,
      MaterialPageRoute<T>(builder: (_) => page),
    );
  }

  static Future<T?> pushReplacement<T>(BuildContext context, Widget page) {
    return Navigator.pushReplacement<T, void>(
      context,
      MaterialPageRoute<T>(builder: (_) => page),
    );
  }

  static void popToRootAndPush(BuildContext context, Widget page) {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => page),
      (_) => false,
    );
  }
}
