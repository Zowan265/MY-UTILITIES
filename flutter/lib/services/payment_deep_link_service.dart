import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import '../models/models.dart' as models;
import '../screens/buy_token_screen.dart';
import '../screens/monitoring_tab.dart';
import '../screens/payment_return_screen.dart';
import 'api_service.dart';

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

  /// `myutilities://buy?meter=...&provider=...&amount=...`
  /// Amount is omitted for postpaid bill payment.
  static ({String meterNumber, String providerCode, double? amount})? parseBuyUri(Uri uri) {
    if (uri.scheme != 'myutilities') return null;
    if (uri.host != 'buy') return null;
    final meter = uri.queryParameters['meter'];
    if (meter == null || meter.isEmpty) return null;
    final rawAmount = uri.queryParameters['amount'];
    final parsed = rawAmount == null ? null : double.tryParse(rawAmount);
    return (
      meterNumber: meter,
      providerCode: uri.queryParameters['provider'] ?? '',
      amount: (parsed != null && parsed > 0) ? parsed : null,
    );
  }

  /// `myutilities://monitoring/scan?meter=...&provider=...`
  static ({String meterNumber, String providerCode})? parseScanUri(Uri uri) {
    if (uri.scheme != 'myutilities') return null;
    final isScan = (uri.host == 'monitoring' && uri.path.contains('scan')) || uri.host == 'scan';
    if (!isScan) return null;
    final meter = uri.queryParameters['meter'];
    if (meter == null || meter.isEmpty) return null;
    return (meterNumber: meter, providerCode: uri.queryParameters['provider'] ?? '');
  }

  void openUri(Uri uri) => _handleUri(uri);

  void _handleUri(Uri uri) {
    final nav = _navigatorKey?.currentState;
    if (nav == null) return;

    final params = parseUri(uri);
    if (params != null && params.hasReference) {
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => PaymentReturnScreen(params: params),
        ),
      );
      return;
    }

    final scan = parseScanUri(uri);
    if (scan != null) {
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => MonitoringTab(
            focusMeterNumber: scan.meterNumber,
            focusProviderCode: scan.providerCode,
            openScan: true,
          ),
        ),
      );
      return;
    }

    final buy = parseBuyUri(uri);
    if (buy == null) return;
    _openBuy(nav, buy);
  }

  Future<void> _openBuy(
    NavigatorState nav,
    ({String meterNumber, String providerCode, double? amount}) buy,
  ) async {
    models.Provider? provider;
    try {
      final providers = await ApiService.getProviders();
      for (final candidate in providers) {
        if (candidate.code == buy.providerCode) {
          provider = candidate;
          break;
        }
      }
    } catch (_) {
      provider = null;
    }
    if (!nav.mounted) return;
    final selected = provider;
    if (selected == null) {
      final messenger = ScaffoldMessenger.maybeOf(nav.context);
      messenger?.showSnackBar(
        const SnackBar(content: Text('This provider is not available for purchase')),
      );
      return;
    }
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => BuyTokenScreen(
          provider: selected,
          prefilledAccount: buy.meterNumber,
          prefilledAmount: buy.amount,
        ),
      ),
    );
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
