import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

bool get useIosNativeChrome {
  if (kIsWeb) return false;
  return defaultTargetPlatform == TargetPlatform.iOS;
}

/// System UI overlay tuned for light/dark iOS status bar.
void applyIosSystemChrome({required bool isDark}) {
  if (!useIosNativeChrome) return;
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness:
        isDark ? Brightness.light : Brightness.dark,
  ));
}

/// Large-title style app bar for primary tabs on iOS.
PreferredSizeWidget iosTabAppBar({
  required BuildContext context,
  required String title,
  List<Widget>? actions,
  bool large = true,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  if (!useIosNativeChrome) {
    return AppBar(
      title: Text(title),
      centerTitle: false,
      elevation: 0,
      actions: actions,
    );
  }

  return AppBar(
    title: Text(
      title,
      style: TextStyle(
        fontSize: large ? 28 : 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
      ),
    ),
    centerTitle: false,
    elevation: 0,
    scrolledUnderElevation: 0,
    actions: actions,
    toolbarHeight: large ? 56 : kToolbarHeight,
  );
}
