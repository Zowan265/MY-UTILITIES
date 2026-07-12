import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../widgets/app_background.dart';
import 'ios_ui.dart';

/// Shared navigation so iOS and Android use the same routes and transitions.
class AppNavigation {
  AppNavigation._();

  static Route<T> _route<T>(Widget page) {
    if (useIosNativeChrome) {
      return CupertinoPageRoute<T>(builder: (_) => _screenShell(page));
    }
    return MaterialPageRoute<T>(builder: (_) => _screenShell(page));
  }

  /// Ensures pushed routes get the same themed backdrop as [MainScreen].
  static Widget _screenShell(Widget page) {
    if (page is AppBackground) return page;
    return AppBackground(subtle: true, child: page);
  }

  static Future<T?> push<T>(BuildContext context, Widget page) {
    return Navigator.push<T>(context, _route<T>(page));
  }

  static Future<T?> pushReplacement<T>(BuildContext context, Widget page) {
    return Navigator.pushReplacement<T, void>(context, _route<T>(page));
  }

  static void popToRootAndPush(BuildContext context, Widget page) {
    Navigator.pushAndRemoveUntil(context, _route(page), (_) => false);
  }
}
