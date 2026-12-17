import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;

/// Utility class to determine platform types with strict mobile isolation.
class PlatformUtils {
  /// Optional override used in tests to exercise mobile layout on desktop hosts.
  static bool? debugOverrideMobile;

  /// Returns true only on Android and iOS mobile operating systems.
  static bool get isMobile =>
      debugOverrideMobile ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

  /// Returns true on all non-mobile operating systems (macOS, Windows, Linux, and Web).
  static bool get isDesktopOrWeb => !isMobile;
}
