import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../auth/auth_providers.dart';
import '../core/build_flags.dart';
import '../core/core_providers.dart';
import '../core/usage_heartbeat.dart';
import '../features/auth/sign_in_screen.dart' show kAppVersion;
import 'app_settings.dart';

/// The daily anonymous check-in, or null when it can never run: offline-only
/// builds, unconfigured builds (tests, bare `flutter run`) and when device
/// preferences are unavailable (the day could not be remembered).
final usageHeartbeatProvider = Provider<UsageHeartbeat?>((ref) {
  if (ref.watch(offlineOnlyProvider)) return null;
  final env = ref.watch(envProvider);
  final prefs = ref.watch(sharedPreferencesProvider);
  if (!env.isConfigured || prefs == null) return null;
  final client = http.Client();
  ref.onDispose(client.close);
  return UsageHeartbeat(
    prefs: prefs,
    httpClient: client,
    endpoint: heartbeatUri(env.paperApiBaseUri),
    enabled: () => ref.read(shareUsageProvider),
    signedIn: () => ref.read(authRepositoryProvider).currentState.isSignedIn,
    device: currentUsageDevice,
    appVersion: kAppVersion,
  );
});

/// Tries the check-in on start, when the app comes back online, on resume,
/// when the setting is turned on and once an hour (for long desktop
/// sessions that cross midnight UTC). [UsageHeartbeat.maybeSend] makes all
/// but the first per day a no-op.
class UsageHeartbeatLifecycle extends ConsumerStatefulWidget {
  const UsageHeartbeatLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UsageHeartbeatLifecycle> createState() =>
      _UsageHeartbeatLifecycleState();
}

class _UsageHeartbeatLifecycleState
    extends ConsumerState<UsageHeartbeatLifecycle> {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (ref.read(usageHeartbeatProvider) == null) return;
    ref.listenManual<AsyncValue<bool>>(isOnlineProvider, (_, next) {
      if (next.value ?? false) _send();
    }, fireImmediately: true);
    ref.listenManual<bool>(shareUsageProvider, (_, on) {
      if (on) _send();
    });
    _lifecycle = AppLifecycleListener(onResume: _send);
    _timer = Timer.periodic(const Duration(hours: 1), (_) => _send());
  }

  void _send() {
    final heartbeat = ref.read(usageHeartbeatProvider);
    if (heartbeat != null) unawaited(heartbeat.maybeSend());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
