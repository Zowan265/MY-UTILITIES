import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Broad category of failure so the UI can explain *why*, not just *that*,
/// something went wrong.
enum AppErrorKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  notFound,
  validation,
  server,
  unknown,
}

/// A classified, user-presentable error.
class AppError {
  const AppError({required this.kind, required this.message, this.statusCode});

  final AppErrorKind kind;
  final String message;
  final int? statusCode;

  /// Classifies a thrown exception (network failure, timeout, bad JSON, ...).
  factory AppError.fromException(Object error) {
    if (error is SocketException) {
      return const AppError(
        kind: AppErrorKind.network,
        message: 'No internet connection. Check your network and try again.',
      );
    }
    if (error is TimeoutException) {
      return const AppError(
        kind: AppErrorKind.timeout,
        message: 'That took too long to respond. Please try again.',
      );
    }
    if (error is http.ClientException) {
      return const AppError(
        kind: AppErrorKind.network,
        message: 'Could not reach the server. Check your connection and try again.',
      );
    }
    if (error is FormatException) {
      return const AppError(
        kind: AppErrorKind.server,
        message: 'The server sent back an unexpected response. Please try again shortly.',
      );
    }
    return const AppError(
      kind: AppErrorKind.unknown,
      message: 'Something went wrong. Please try again.',
    );
  }

  /// Classifies an HTTP response by status code.
  factory AppError.fromStatusCode(int statusCode, {String? detail}) {
    switch (statusCode) {
      case 401:
        return AppError(
          kind: AppErrorKind.unauthorized,
          message: detail ?? 'Your session has expired. Please log in again.',
          statusCode: statusCode,
        );
      case 403:
        return AppError(
          kind: AppErrorKind.forbidden,
          message: detail ?? 'You do not have permission to do that.',
          statusCode: statusCode,
        );
      case 404:
        return AppError(
          kind: AppErrorKind.notFound,
          message: detail ?? 'We could not find what you were looking for.',
          statusCode: statusCode,
        );
      case 400:
      case 422:
        return AppError(
          kind: AppErrorKind.validation,
          message: detail ?? 'Please check the information you entered.',
          statusCode: statusCode,
        );
      case 413:
        return AppError(
          kind: AppErrorKind.validation,
          message: detail ??
              'That photo is too large (max 3.5 MB). Try a closer shot of the meter display.',
          statusCode: statusCode,
        );
      case 429:
        return AppError(
          kind: AppErrorKind.validation,
          message: detail ?? 'Too many attempts. Please wait a moment and try again.',
          statusCode: statusCode,
        );
      default:
        if (statusCode >= 500) {
          return AppError(
            kind: AppErrorKind.server,
            message: detail ?? 'Our servers are having trouble right now. Please try again shortly.',
            statusCode: statusCode,
          );
        }
        return AppError(
          kind: AppErrorKind.unknown,
          message: detail ?? 'Something went wrong (code $statusCode).',
          statusCode: statusCode,
        );
    }
  }

  /// Best-effort classification of an already-stringified error message —
  /// for the many API calls that catch exceptions internally and return
  /// `{'success': false, 'error': '...'}` instead of throwing.
  factory AppError.fromMessage(String message) {
    final lower = message.toLowerCase();
    final AppErrorKind kind;
    if (lower.contains('cannot reach') ||
        lower.contains('connection error') ||
        lower.contains('connection refused') ||
        lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('no internet')) {
      kind = AppErrorKind.network;
    } else if (lower.contains('timeoutexception') || lower.contains('timed out')) {
      kind = AppErrorKind.timeout;
    } else if ((lower.contains('session') && lower.contains('expired')) ||
        lower.contains('unauthorized') ||
        lower.contains('not authenticated') ||
        lower.contains('invalid token') ||
        lower.contains('log in again')) {
      kind = AppErrorKind.unauthorized;
    } else if (lower.contains('locked') ||
        lower.contains('permission') ||
        lower.contains('denied') ||
        lower.contains('forbidden')) {
      kind = AppErrorKind.forbidden;
    } else if (lower.contains('not found')) {
      kind = AppErrorKind.notFound;
    } else if (lower.contains('internal server') ||
        lower.contains('server error') ||
        lower.contains('gateway') ||
        lower.contains('unavailable') ||
        lower.contains('bad gateway')) {
      kind = AppErrorKind.server;
    } else {
      kind = AppErrorKind.validation;
    }

    // Some API calls fall back to a raw `Exception.toString()` on failure
    // (e.g. "ClientException: Failed host lookup..."). That's Dart internals,
    // not something a user should read — swap it for a clean explanation.
    final looksLikeRawException = lower.contains('exception') ||
        lower.startsWith('instance of') ||
        lower.contains('#0 ') ||
        lower.contains('errno');
    return AppError(
      kind: kind,
      message: looksLikeRawException ? _canonicalMessage(kind) : message,
    );
  }

  static String _canonicalMessage(AppErrorKind kind) => switch (kind) {
        AppErrorKind.network => 'No internet connection. Check your network and try again.',
        AppErrorKind.timeout => 'That took too long to respond. Please try again.',
        AppErrorKind.unauthorized => 'Your session has expired. Please log in again.',
        AppErrorKind.forbidden => 'You do not have permission to do that.',
        AppErrorKind.notFound => 'We could not find what you were looking for.',
        AppErrorKind.validation => 'Please check the information you entered and try again.',
        AppErrorKind.server => 'Our servers are having trouble right now. Please try again shortly.',
        AppErrorKind.unknown => 'Something went wrong. Please try again.',
      };

  /// Classifies whatever came back from an `ApiService` action call —
  /// pass the response map's `error`/`message` string (may be null/empty).
  factory AppError.fromApiResult(String? error, {String fallback = 'Something went wrong. Please try again.'}) {
    if (error == null || error.trim().isEmpty) {
      return AppError(kind: AppErrorKind.unknown, message: fallback);
    }
    return AppError.fromMessage(error);
  }

  IconData get icon => switch (kind) {
        AppErrorKind.network => Icons.wifi_off_rounded,
        AppErrorKind.timeout => Icons.hourglass_disabled_rounded,
        AppErrorKind.unauthorized => Icons.lock_outline_rounded,
        AppErrorKind.forbidden => Icons.block_rounded,
        AppErrorKind.notFound => Icons.search_off_rounded,
        AppErrorKind.validation => Icons.error_outline_rounded,
        AppErrorKind.server => Icons.cloud_off_rounded,
        AppErrorKind.unknown => Icons.error_outline_rounded,
      };

  String get title => switch (kind) {
        AppErrorKind.network => 'No Internet Connection',
        AppErrorKind.timeout => 'Request Timed Out',
        AppErrorKind.unauthorized => 'Session Expired',
        AppErrorKind.forbidden => 'Access Denied',
        AppErrorKind.notFound => 'Not Found',
        AppErrorKind.validation => 'Check Your Input',
        AppErrorKind.server => 'Server Error',
        AppErrorKind.unknown => 'Something Went Wrong',
      };

  /// Whether re-tapping the same action is likely to help (vs. needing the
  /// user to change something first, e.g. fix a validation error).
  bool get isRetryable => kind != AppErrorKind.validation && kind != AppErrorKind.forbidden;
}

/// Thrown by `ApiService` read methods that need to surface a classified
/// failure instead of silently degrading to an empty list/map.
class ApiException implements Exception {
  const ApiException(this.error);

  final AppError error;

  @override
  String toString() => error.message;
}
