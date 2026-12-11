import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paper/app/app_settings.dart';
import 'package:paper/app/usage_heartbeat_lifecycle.dart';
import 'package:paper/core/usage_heartbeat.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

void main() {
  late SharedPreferences prefs;
  late List<http.Request> requests;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    requests = <http.Request>[];
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          usageHeartbeatProvider.overrideWith(
            (ref) => UsageHeartbeat(
              prefs: prefs,
              httpClient: MockClient((request) async {
                requests.add(request);
                return http.Response('', 204);
              }),
              endpoint: heartbeatUri(Uri.parse('https://paper.college')),
              enabled: () => ref.read(shareUsageProvider),
              signedIn: () => false,
              device: () async => const UsageDevice(
                platform: 'windows',
                osVersion: '11',
                locale: 'en-US',
              ),
              appVersion: '1.0.0',
            ),
          ),
        ],
        child: const UsageHeartbeatLifecycle(child: SizedBox.shrink()),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('sends one check-in when the app starts online', (tester) async {
    await pump(tester);
    expect(requests, hasLength(1));
    await disposeTree(tester);
  });

  testWidgets('sends nothing when the setting is off', (tester) async {
    await prefs.setBool(PrefKeys.shareUsageCount, false);
    await pump(tester);
    expect(requests, isEmpty);
    expect(prefs.getString(UsagePrefKeys.installId), isNull);
    await disposeTree(tester);
  });

  testWidgets('unconfigured builds have no heartbeat', (tester) async {
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    expect(container.read(usageHeartbeatProvider), isNull);
  });
}
