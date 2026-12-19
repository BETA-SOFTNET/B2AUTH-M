import 'dart:io';
import 'package:flutter/foundation.dart';

/// Lightweight connectivity probe used during cold-start bootstrap.
class ConnectivityChecker {
  /// Optional override for deterministic unit/widget testing.
  @visibleForTesting
  static Future<bool> Function()? debugCheckOverride;

  /// Returns `true` if DNS/network reachability is available.
  static Future<bool> hasInternet({
    String host = 'api.bnxmail.com',
    Duration timeout = const Duration(milliseconds: 2500),
  }) async {
    if (debugCheckOverride != null) {
      return debugCheckOverride!();
    }
    if (kIsWeb) {
      // On Web, dart:io InternetAddress.lookup is unsupported; let HTTP probe decide.
      return true;
    }
    try {
      final result = await InternetAddress.lookup(host).timeout(timeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
