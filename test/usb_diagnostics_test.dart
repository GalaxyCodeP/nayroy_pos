import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nayroy_pos/usb_diagnostics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(
    'com.elriztechnology.unified_esc_pos_printer/methods',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('diagnostics includes unsupported interfaces without opening them or exposing serial', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return [
        {
          'vid': 123,
          'pid': 456,
          'deviceName': '/usb/1',
          'interfaceClasses': [255],
          'hasPrinterClass': false,
          'hasPermission': false,
          'interfaces': [
            {
              'class': 255,
              'endpoints': [
                {'direction': 'OUT', 'type': 2},
              ],
            },
          ],
          'serialNumber': 'PRIVATE-SERIAL',
        },
      ];
    });
    final report = await UsbDiagnostics.read();
    expect(report, contains('255'));
    expect(report, contains('OUT'));
    expect(report, isNot(contains('PRIVATE-SERIAL')));
    expect(report, contains('ยังไม่ยืนยัน'));
    expect(calls, ['usbListDevices']);
  });

  test(
    'no USB devices gives cabling guidance rather than a fabricated printer',
    () async {
      messenger.setMockMethodCallHandler(channel, (_) async => []);
      expect(
        await UsbDiagnostics.read(),
        contains('Android ยังไม่พบอุปกรณ์ USB'),
      );
    },
  );
}
