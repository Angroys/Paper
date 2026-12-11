import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Process;
import 'dart:ui' show PlatformDispatcher;

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Anonymous daily usage check-in (README › Anonymous usage count).
///
/// At most once per UTC day, when online and when Settings › About ›
/// "Share anonymous usage count" is on, the app POSTs to
/// `<PAPER_API_BASE_URL>/api/app/heartbeat`:
///
/// * `install_id`: a random UUID v4 made on this device, never linked to
///   the account;
/// * `platform`: android, windows or macos;
/// * `app_version`, `os_version` (major only) and `locale`;
/// * `signed_in`: a boolean. Never the user id or email.
///
/// Failures are silent. A failed attempt is retried at most once per
/// [UsageHeartbeat.retryGap]; a sent check-in (or a 4xx answer) marks the
/// day as done.
abstract final class UsagePrefKeys {
  /// Never rename: persisted.
  static const String installId = 'usage.installId';
  static const String lastSentDay = 'usage.lastSentDay';
}

/// What the check-in says about the device.
@immutable
class UsageDevice {
  const UsageDevice({
    required this.platform,
    required this.osVersion,
    required this.locale,
  });

  /// android, windows or macos.
  final String platform;

  /// Major OS version only (e.g. "14", "11"), or null if unknown.
  final String? osVersion;

  /// BCP 47 tag, e.g. "en-US".
  final String? locale;
}

/// The heartbeat endpoint under the paper.college API base URL.
Uri heartbeatUri(Uri apiBase) {
  final base = apiBase.path.endsWith('/')
      ? apiBase.path.substring(0, apiBase.path.length - 1)
      : apiBase.path;
  return apiBase.replace(path: '$base/api/app/heartbeat');
}

/// UTC calendar day as YYYY-MM-DD.
String utcDay(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}-${two(u.month)}-${two(u.day)}';
}

/// Major OS version from `Platform.operatingSystemVersion` (desktop) or
/// `getprop ro.build.version.release` (Android). Null when unknown.
///
/// * Windows: `"Windows 10 Pro" 10.0 (Build 22631)`: builds from 22000 are
///   Windows 11, so this gives "11"; older builds give "10".
/// * macOS: `Version 14.5 (Build 23F79)` gives "14".
/// * Android: `14` or `8.1.0` gives "14" or "8".
String? osMajorVersion(String platform, String raw) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  switch (platform) {
    case 'windows':
      final build = RegExp(r'Build (\d+)').firstMatch(s);
      final major = RegExp(r'(\d+)\.\d+').firstMatch(s);
      if (major == null) return null;
      final n = major.group(1)!;
      if (n == '10' && build != null && int.parse(build.group(1)!) >= 22000) {
        return '11';
      }
      return n;
    case 'macos':
      final v = RegExp(r'(\d+)(?:\.\d+)*').firstMatch(s);
      return v?.group(1);
    case 'android':
      final v = RegExp(r'^(\d+)').firstMatch(s);
      return v?.group(1);
  }
  return null;
}

/// This device, or null on platforms the check-in does not cover (iOS,
/// Linux, web).
Future<UsageDevice?> currentUsageDevice() async {
  final String platform;
  String raw = '';
  if (Platform.isAndroid) {
    platform = 'android';
    try {
      final r = await Process.run('getprop', <String>[
        'ro.build.version.release',
      ]).timeout(const Duration(seconds: 2));
      raw = '${r.stdout}';
    } on Object {
      raw = '';
    }
  } else if (Platform.isWindows) {
    platform = 'windows';
    raw = Platform.operatingSystemVersion;
  } else if (Platform.isMacOS) {
    platform = 'macos';
    raw = Platform.operatingSystemVersion;
  } else {
    return null;
  }
  final locale = PlatformDispatcher.instance.locale.toLanguageTag();
  return UsageDevice(
    platform: platform,
    osVersion: osMajorVersion(platform, raw),
    locale: locale == 'und' ? null : locale,
  );
}

class UsageHeartbeat {
  UsageHeartbeat({
    required this._prefs,
    required http.Client httpClient,
    required this._endpoint,
    required this._enabled,
    required this._signedIn,
    required this._device,
    required this._appVersion,
    DateTime Function()? now,
    Uuid? uuid,
    this.retryGap = const Duration(hours: 1),
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient,
       _now = now ?? DateTime.now,
       _uuid = uuid ?? const Uuid();

  final SharedPreferences _prefs;
  final http.Client _http;
  final Uri _endpoint;
  final bool Function() _enabled;
  final bool Function() _signedIn;
  final Future<UsageDevice?> Function() _device;
  final String _appVersion;
  final DateTime Function() _now;
  final Uuid _uuid;

  /// Minimum time between two attempts in one run of the app.
  final Duration retryGap;
  final Duration timeout;

  DateTime? _lastAttempt;
  bool _inFlight = false;

  /// Sends today's check-in if it is due. Never throws. True when the
  /// server accepted a check-in on this call.
  Future<bool> maybeSend() async {
    if (_inFlight || !_enabled()) return false;
    final now = _now().toUtc();
    final today = utcDay(now);
    if (_prefs.getString(UsagePrefKeys.lastSentDay) == today) return false;
    final last = _lastAttempt;
    if (last != null && now.difference(last) < retryGap) return false;

    _inFlight = true;
    _lastAttempt = now;
    try {
      final device = await _device();
      // Re-check: the switch may have been turned off meanwhile.
      if (device == null || !_enabled()) return false;
      final body = <String, Object?>{
        'install_id': await _installId(),
        'platform': device.platform,
        'app_version': _appVersion,
        'os_version': device.osVersion,
        'locale': device.locale,
        'signed_in': _signedIn(),
      };
      final payload = jsonEncode(body);
      Future<http.Response> post(Uri uri) => _http
          .post(
            uri,
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: payload,
          )
          .timeout(timeout);
      var res = await post(_endpoint);
      // paper.college answers 308 to www.paper.college, and package:http
      // does not follow redirects for POST. Follow one 307/308 by hand.
      final location = res.headers['location'];
      if ((res.statusCode == 307 || res.statusCode == 308) &&
          location != null) {
        final target = _endpoint.resolve(location);
        if (target.scheme == 'https') res = await post(target);
      }
      final ok = res.statusCode >= 200 && res.statusCode < 300;
      // A 4xx other than 429 will not get better by retrying today.
      final rejected =
          res.statusCode >= 400 &&
          res.statusCode < 500 &&
          res.statusCode != 429;
      if (ok || rejected) {
        await _prefs.setString(UsagePrefKeys.lastSentDay, today);
      }
      return ok;
    } on Object {
      return false;
    } finally {
      _inFlight = false;
    }
  }

  Future<String> _installId() async {
    final existing = _prefs.getString(UsagePrefKeys.installId);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = _uuid.v4();
    await _prefs.setString(UsagePrefKeys.installId, id);
    return id;
  }
}
