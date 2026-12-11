import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paper/core/usage_heartbeat.dart';
import 'package:shared_preferences/shared_preferences.dart';

const UsageDevice _device = UsageDevice(
  platform: 'android',
  osVersion: '14',
  locale: 'en-US',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late List<http.Request> requests;
  late int status;
  late bool throwOnSend;
  late DateTime now;
  late bool enabled;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    prefs = await SharedPreferences.getInstance();
    requests = <http.Request>[];
    status = 204;
    throwOnSend = false;
    now = DateTime.utc(2026, 12, 11, 9);
    enabled = true;
  });

  UsageHeartbeat make({bool signedIn = false}) => UsageHeartbeat(
    prefs: prefs,
    httpClient: MockClient((request) async {
      requests.add(request);
      if (throwOnSend) throw http.ClientException('offline');
      return http.Response('', status);
    }),
    endpoint: heartbeatUri(Uri.parse('https://paper.college')),
    enabled: () => enabled,
    signedIn: () => signedIn,
    device: () async => _device,
    appVersion: '1.2.3',
    now: () => now,
  );

  test('sends an anonymous payload to /api/app/heartbeat', () async {
    final hb = make(signedIn: true);
    expect(await hb.maybeSend(), isTrue);
    expect(requests, hasLength(1));
    final r = requests.single;
    expect(r.method, 'POST');
    expect(r.url.toString(), 'https://paper.college/api/app/heartbeat');
    expect(
      r.headers.keys.map((k) => k.toLowerCase()),
      isNot(contains('cookie')),
    );
    expect(
      r.headers.keys.map((k) => k.toLowerCase()),
      isNot(contains('authorization')),
    );
    final body = jsonDecode(r.body) as Map<String, Object?>;
    expect(body.keys.toSet(), <String>{
      'install_id',
      'platform',
      'app_version',
      'os_version',
      'locale',
      'signed_in',
    });
    expect(
      body['install_id'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(body['platform'], 'android');
    expect(body['app_version'], '1.2.3');
    expect(body['os_version'], '14');
    expect(body['locale'], 'en-US');
    expect(body['signed_in'], isTrue);
  });

  test('sends at most once per UTC day', () async {
    final hb = make();
    expect(await hb.maybeSend(), isTrue);
    now = now.add(const Duration(hours: 2));
    expect(await hb.maybeSend(), isFalse);
    // 23:59 UTC is still the same day.
    now = DateTime.utc(2026, 12, 11, 23, 59);
    expect(await hb.maybeSend(), isFalse);
    expect(requests, hasLength(1));

    // A new instance (app restart) remembers the day too.
    expect(await make().maybeSend(), isFalse);
    expect(requests, hasLength(1));

    now = DateTime.utc(2026, 12, 12, 0, 1);
    expect(await hb.maybeSend(), isTrue);
    expect(requests, hasLength(2));
  });

  test('keeps the same install id across days and restarts', () async {
    await make().maybeSend();
    now = DateTime.utc(2026, 12, 12, 9);
    await make().maybeSend();
    final ids = requests
        .map((r) => (jsonDecode(r.body) as Map<String, Object?>)['install_id'])
        .toSet();
    expect(ids, hasLength(1));
    expect(prefs.getString(UsagePrefKeys.installId), ids.single);
  });

  test('opted out: sends nothing and makes no install id', () async {
    enabled = false;
    final hb = make();
    expect(await hb.maybeSend(), isFalse);
    now = DateTime.utc(2026, 12, 12, 9);
    expect(await hb.maybeSend(), isFalse);
    expect(requests, isEmpty);
    expect(prefs.getString(UsagePrefKeys.installId), isNull);
  });

  test('failures are silent and retried at most once an hour', () async {
    throwOnSend = true;
    final hb = make();
    expect(await hb.maybeSend(), isFalse);
    expect(await hb.maybeSend(), isFalse);
    now = now.add(const Duration(minutes: 30));
    expect(await hb.maybeSend(), isFalse);
    expect(requests, hasLength(1));

    throwOnSend = false;
    now = now.add(const Duration(minutes: 31));
    expect(await hb.maybeSend(), isTrue);
    expect(requests, hasLength(2));
  });

  test('a 5xx or 429 is retried later; a 400 closes the day', () async {
    status = 500;
    final hb = make();
    expect(await hb.maybeSend(), isFalse);
    expect(prefs.getString(UsagePrefKeys.lastSentDay), isNull);

    status = 400;
    now = now.add(const Duration(hours: 1));
    expect(await hb.maybeSend(), isFalse);
    expect(prefs.getString(UsagePrefKeys.lastSentDay), '2026-12-11');
    now = now.add(const Duration(hours: 1));
    expect(await hb.maybeSend(), isFalse);
    expect(requests, hasLength(2));
  });

  test('unsupported platform sends nothing', () async {
    final hb = UsageHeartbeat(
      prefs: prefs,
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response('', 204);
      }),
      endpoint: heartbeatUri(Uri.parse('https://paper.college')),
      enabled: () => true,
      signedIn: () => false,
      device: () async => null,
      appVersion: '1.2.3',
      now: () => now,
    );
    expect(await hb.maybeSend(), isFalse);
    expect(requests, isEmpty);
  });

  test('follows one 308 redirect to the www host', () async {
    final hb = UsageHeartbeat(
      prefs: prefs,
      httpClient: MockClient((request) async {
        requests.add(request);
        if (request.url.host == 'paper.college') {
          return http.Response(
            '',
            308,
            headers: <String, String>{
              'location': 'https://www.paper.college/api/app/heartbeat',
            },
          );
        }
        return http.Response('', 204);
      }),
      endpoint: heartbeatUri(Uri.parse('https://paper.college')),
      enabled: () => true,
      signedIn: () => false,
      device: () async => _device,
      appVersion: '1.2.3',
      now: () => now,
    );
    expect(await hb.maybeSend(), isTrue);
    expect(requests.map((r) => r.url.host), <String>[
      'paper.college',
      'www.paper.college',
    ]);
    expect(requests.last.body, requests.first.body);
    expect(prefs.getString(UsagePrefKeys.lastSentDay), '2026-12-11');
  });

  group('osMajorVersion', () {
    test('windows', () {
      expect(
        osMajorVersion('windows', '"Windows 10 Pro" 10.0 (Build 22631)'),
        '11',
      );
      expect(
        osMajorVersion('windows', '"Windows 10 Pro" 10.0 (Build 19045)'),
        '10',
      );
    });

    test('macos', () {
      expect(osMajorVersion('macos', 'Version 14.5 (Build 23F79)'), '14');
    });

    test('android', () {
      expect(osMajorVersion('android', '14\n'), '14');
      expect(osMajorVersion('android', '8.1.0'), '8');
      expect(osMajorVersion('android', ''), isNull);
    });
  });

  test('heartbeatUri keeps a base path', () {
    expect(
      heartbeatUri(Uri.parse('https://example.com/rpr/')).toString(),
      'https://example.com/rpr/api/app/heartbeat',
    );
  });

  test('utcDay converts to UTC first', () {
    final local = DateTime.utc(2026, 12, 11, 23, 30).toLocal();
    expect(utcDay(local), '2026-12-11');
  });
}
