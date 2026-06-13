import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../screens/payment_return_screen.dart';
import '../screens/payment_screen.dart';

/// PayChangu → /api/payment/app-return → myutilities://payment/callback?tx_ref=...
class PaymentDeepLinkService {
  PaymentDeepLinkService._();
  static final PaymentDeepLinkService instance = PaymentDeepLinkService._();

  final AppLinks _appLinks = AppLinks();
  GlobalKey<NavigatorState>? _navigatorKey;
  StreamSubscription<Uri>? _linkSub;
  bool _initialized = false;

  Future<void> init(GlobalKey<NavigatorState> navigatorKey) async {
    if (_initialized) return;
    _initialized = true;
    _navigatorKey = navigatorKey;

    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleUri(initial);
        });
      }
    } catch (_) {
      /* simulator */
    }

    _linkSub = _appLinks.uriLinkStream.listen(
      _handleUri,
      onError: (_) {},
    );
  }

  void dispose() {
    _linkSub?.cancel();
  }

  static PaymentReturnParams? parseUri(Uri uri) {
    if (uri.scheme != 'myutilities') return null;
    final isPaymentPath = uri.host == 'payment' ||
        uri.path.startsWith('/payment') ||
        uri.path.contains('callback');
    if (!isPaymentPath) return null;

    return PaymentReturnParams(
      txRef: uri.queryParameters['tx_ref'],
      txId: uri.queryParameters['tx'],
      status: uri.queryParameters['status'],
    );
  }

  void _handleUri(Uri uri) {
    final params = parseUri(uri);
    if (params == null || !params.hasReference) return;

    final nav = _navigatorKey?.currentState;
    if (nav == null) return;

    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: PaymentReturnScreen.routeName),
      builder: (_) => PaymentReturnScreen(params: params),
    );

    final currentName = ModalRoute.of(nav.context)?.settings.name;

    if (currentName == PaymentScreen.routeName && nav.canPop()) {
      nav.pushReplacement(route);
      return;
    }

    nav.push(route);
  }
}

class PaymentReturnParams {
  final String? txRef;
  final String? txId;
  final String? status;

  const PaymentReturnParams({this.txRef, this.txId, this.status});

  bool get hasReference =>
      (txRef != null && txRef!.isNotEmpty) ||
      (txId != null && txId!.isNotEmpty);
}
