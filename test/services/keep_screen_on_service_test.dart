import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sreerajp_qr_studio/services/keep_screen_on_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/window_awake');
  late List<bool> calls;
  late KeepScreenOnService service;

  setUp(() {
    calls = [];
    service = KeepScreenOnService(channel: channel);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'setKeepScreenOn');
          calls.add((call.arguments as Map)['on'] as bool);
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('the screen stays on until the last holder releases', () async {
    await service.acquire();
    await service.acquire();
    expect(calls, [true]);
    await service.release();
    expect(calls, [true], reason: 'one holder is left');
    await service.release();
    expect(calls, [true, false]);
    expect(service.holders, 0);
  });

  test('an extra release does nothing', () async {
    await service.release();
    expect(calls, isEmpty);
    expect(service.holders, 0);
  });

  test('a channel error never throws', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'x');
        });
    await service.acquire();
    expect(service.holders, 1);
  });
}
