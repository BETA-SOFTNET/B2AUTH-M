/// Parses raw HTTP User-Agent strings into human-readable device/OS and
/// browser/client labels matching the B2Auth web dashboard.
class UserAgentParser {
  UserAgentParser._();

  /// Returns a friendly device / OS name (e.g. `MacBook`, `Windows PC`,
  /// `Android Device`, `iPhone`, `iPad`, `Linux PC`, or `Unknown Device`).
  static String parseDeviceName(String? userAgent) {
    final ua = (userAgent ?? '').trim();
    if (ua.isEmpty) return 'Unknown Device';

    final lower = ua.toLowerCase();
    if (lower.contains('iphone')) return 'iPhone';
    if (lower.contains('ipad')) return 'iPad';
    if (lower.contains('android')) return 'Android Device';
    if (lower.contains('macintosh') ||
        lower.contains('mac os x') ||
        lower.contains('mac os')) {
      return 'MacBook';
    }
    if (lower.contains('windows')) return 'Windows PC';
    if (lower.contains('cros')) return 'Chromebook';
    if (lower.contains('linux')) return 'Linux PC';

    return 'Unknown Device';
  }

  /// Returns a friendly browser / client name (e.g. `Chrome`, `Safari`,
  /// `Firefox`, `Edge`, `Opera`, or `Web Browser`).
  static String parseBrowserName(String? userAgent) {
    final ua = (userAgent ?? '').trim();
    if (ua.isEmpty) return '';

    final lower = ua.toLowerCase();
    if (lower.contains('edg/') || lower.contains('edge/')) return 'Edge';
    if (lower.contains('opr/') || lower.contains('opera')) return 'Opera';
    if (lower.contains('chrome/') || lower.contains('crios/')) return 'Chrome';
    if (lower.contains('firefox/') || lower.contains('fxios/')) {
      return 'Firefox';
    }
    if (lower.contains('safari/') &&
        !lower.contains('chrome/') &&
        !lower.contains('chromium')) {
      return 'Safari';
    }

    return 'Web Browser';
  }

  /// Formats a combined label such as `Chrome on MacBook` when both browser
  /// and OS/device are known, or just the browser name otherwise.
  static String formatBrowserOnDevice(String? userAgent) {
    final browser = parseBrowserName(userAgent);
    final device = parseDeviceName(userAgent);
    if (browser.isEmpty) return '';
    if (device == 'Unknown Device') return browser;
    return '$browser on $device';
  }
}
