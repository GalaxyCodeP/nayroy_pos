import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unified_esc_pos_printer/unified_esc_pos_printer.dart' as esc;
import 'package:unified_esc_pos_printer/src/connectors/usb/usb_connector_android.dart'
    as usb;
import 'package:nayroy_pos/printer_service.dart';
import 'package:nayroy_pos/printer_transport.dart';
import 'package:nayroy_pos/settings_service.dart';
import 'package:nayroy_pos/settings_screen.dart';

class RecordingTransport implements PrinterTransport {
  final events = StreamController<esc.PrinterConnectionState>.broadcast(
    sync: true,
  );
  final writes = <List<int>>[];
  final connections = <esc.PrinterDevice>[];
  Object? failure;
  Completer<void>? writeGate;
  List<esc.UsbPrinterDevice> devices = const [
    esc.UsbPrinterDevice(
      name: 'Test fixture',
      identifier: '1:2:/dev/bus/usb/001/002',
      usbPlatform: esc.UsbPlatform.android,
    ),
  ];
  @override
  bool connected = false;
  @override
  Stream<esc.PrinterConnectionState> get states => events.stream;
  @override
  Future<List<esc.UsbPrinterDevice>> scanUsb() async {
    if (failure != null) throw failure!;
    return devices;
  }

  @override
  Future<List<esc.BlePrinterDevice>> scanBle() async => [];
  @override
  Future<List<esc.BluetoothPrinterDevice>> scanClassic() async => [];
  @override
  Future<void> connect(esc.PrinterDevice device) async {
    if (failure != null) throw failure!;
    connections.add(device);
    connected = true;
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    events.add(esc.PrinterConnectionState.disconnected);
  }

  @override
  Future<void> write(List<int> bytes) async {
    writes.add(List.of(bytes));
    await writeGate?.future;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> dispose() => events.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SettingsService settings;
  late RecordingTransport transport;
  late PrinterService printer;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsService();
    await settings.load();
    settings.printerType = PrinterType.usb;
    settings.escPosConfirmed = true;
    transport = RecordingTransport();
    settings.usbIdentifier = transport.devices.single.identifier;
    printer = PrinterService(settings, transport: transport);
  });
  tearDown(() => printer.dispose());

  testWidgets('settings connect/disconnect controls reflect transport state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1024, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          Provider<PrinterService>.value(value: printer),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    final connect = find.text('เชื่อมต่อ / เชื่อมต่อใหม่');
    await tester.scrollUntilVisible(
      connect,
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(transport.connected, isTrue);
    expect(printer.status.value, contains('เชื่อมต่อช่องทางแล้ว'));
    await tester.tap(find.text('ตัดการเชื่อมต่อ'));
    await tester.pumpAndSettle();
    expect(transport.connected, isFalse);
    expect(printer.status.value, 'ยังไม่ได้เชื่อมต่อ');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('discovery does not claim connection', () async {
    expect(await printer.scanUsbPrinters(), hasLength(1));
    expect(transport.connections, isEmpty);
    expect(printer.status.value, contains('ยังไม่ได้เชื่อมต่อ'));
  });
  test(
    'connect uses discovered exact USB identity; reselect after detach',
    () async {
      await printer.connect();
      expect(
        (transport.connections.single as esc.UsbPrinterDevice).identifier,
        settings.usbIdentifier,
      );
      await transport.disconnect();
      expect(printer.status.value, contains('ไม่ได้เชื่อมต่อ'));
      await printer.connect();
      expect(transport.connections, hasLength(2));
      transport.devices = [];
      await printer.disconnect();
      await expectLater(printer.connect(), throwsA(isA<PrinterException>()));
    },
  );
  test('permission failure is actionable and never connected', () async {
    transport.failure = PlatformException(code: 'PERMISSION_DENIED');
    await expectLater(printer.connect(), throwsA(isA<PrinterException>()));
    expect(printer.status.value, contains('สิทธิ์'));
    expect(transport.connected, isFalse);
  });
  test('ESC/POS capability must be explicitly configured', () async {
    settings.escPosConfirmed = false;
    await expectLater(printer.connect(), throwsA(isA<PrinterException>()));
    expect(transport.connections, isEmpty);
  });
  test('switching Classic devices never reuses previous address', () async {
    settings.printerType = PrinterType.bluetooth;
    settings.btMac = 'AA:BB:CC:DD:EE:01';
    await printer.connect();
    settings.btMac = 'AA:BB:CC:DD:EE:02';
    await printer.connect();
    expect(
      (transport.connections.last as esc.BluetoothPrinterDevice).address,
      settings.btMac,
    );
  });
  test('BLE requires explicit UUIDs and uses BLE device type', () async {
    settings.printerType = PrinterType.bluetooth;
    settings.btMac = 'AA:BB:CC:DD:EE:01';
    settings.btBle = true;
    await expectLater(printer.connect(), throwsA(isA<PrinterException>()));
    expect(transport.connections, isEmpty);
    settings.bleServiceUuid = '0000ffe0-0000-1000-8000-00805f9b34fb';
    settings.bleWriteUuid = '0000ffe1-0000-1000-8000-00805f9b34fb';
    await printer.connect();
    final d = transport.connections.single as esc.BlePrinterDevice;
    expect(d.txCharacteristicUuid, settings.bleWriteUuid);
  });
  test('raster bytes are contiguous and cut is opt-in', () async {
    await printer.testPrint();
    final bytes = transport.writes.single;
    expect(bytes.take(2), [0x1b, 0x40]);
    var offset = 2;
    var bands = 0;
    while (bytes[offset] == 0x1d) {
      expect(bytes.sublist(offset, offset + 4), [0x1d, 0x76, 0x30, 0]);
      final width = bytes[offset + 4] + bytes[offset + 5] * 256;
      final height = bytes[offset + 6] + bytes[offset + 7] * 256;
      expect(width, 48);
      expect(height, inInclusiveRange(1, 192));
      offset += 8 + width * height;
      bands++;
    }
    expect(bands, greaterThan(0));
    expect(bytes.sublist(offset), [0x1b, 0x64, 4]);
    expect(printer.status.value, contains('ไม่ใช่การยืนยันพิมพ์เสร็จ'));
    settings.cutterSupported = true;
    await printer.testPrint();
    expect(transport.writes.last.sublist(transport.writes.last.length - 4), [
      0x1d,
      0x56,
      0x42,
      0,
    ]);
  });
  test(
    'duplicate click blocked during in-flight send; no automatic retry',
    () async {
      transport.writeGate = Completer();
      final job = printer.testPrint();
      await expectLater(printer.testPrint(), throwsA(isA<PrinterException>()));
      while (transport.writes.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      transport.failure = PlatformException(code: 'WRITE_FAILED');
      transport.writeGate!.complete();
      await expectLater(job, throwsA(isA<PrinterException>()));
      expect(transport.writes, hasLength(1));
      expect(printer.status.value, contains('บางส่วน'));
      expect(printer.busy.value, isFalse);
    },
  );
  test('drawer sends only configured pin and requires hardware flag', () async {
    await expectLater(printer.openDrawer(), throwsA(isA<PrinterException>()));
    expect(transport.writes, isEmpty);
    settings.drawerSupported = true;
    settings.drawerPin5 = true;
    await printer.openDrawer();
    expect(transport.writes.single, [0x1b, 0x40, 0x1b, 0x70, 1, 0x19, 0xfa]);
  });
  test('printer settings survive reload', () async {
    settings.btBle = true;
    settings.cutterSupported = true;
    settings.bleServiceUuid = 'service';
    await settings.save();
    final restored = SettingsService();
    await restored.load();
    expect(restored.usbIdentifier, settings.usbIdentifier);
    expect(restored.btBle, isTrue);
    expect(restored.cutterSupported, isTrue);
    expect(restored.bleServiceUuid, 'service');
  });
  test('receipt source contains actual Thai, not mojibake', () {
    final source = File('lib/printer_service.dart').readAsStringSync();
    expect(source, contains('ใบเสร็จรับเงิน'));
    expect(source, isNot(contains('à¸')));
  });

  test(
    'Android USB opens the exact discovered path and writes bytes unchanged',
    () async {
      const channel = MethodChannel(
        'com.elriztechnology.unified_esc_pos_printer/methods',
      );
      const events = MethodChannel(
        'com.elriztechnology.unified_esc_pos_printer/connection_state',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(events, (_) async => null);
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'usbListDevices') {
          return [
            {
              'vid': 1,
              'pid': 2,
              'deviceName': '/usb/2',
              'productName': 'Fixture',
              'hasPrinterClass': true,
              'interfaceClasses': [7],
            },
          ];
        }
        return null;
      });
      final connector = usb.UsbConnectorImpl();
      try {
        final device = (await connector.scan().first).single;
        // scan's finally resets state when the async generator unwinds.
        await Future<void>.delayed(Duration.zero);
        await connector.connect(device);
        final open = calls.singleWhere(
          (c) => c.method == 'usbOpenPrinterClass',
        );
        expect((open.arguments as Map)['deviceName'], '/usb/2');
        const data = [0x1d, 0x76, 0x30, 0, 1, 0, 1, 0, 0xa5];
        await connector.writeBytes(data);
        final write = calls.lastWhere((c) => c.method == 'usbWrite');
        expect((write.arguments as Map)['data'], data);
        await connector.disconnect();
        expect(calls.last.method, 'usbClose');
      } finally {
        await connector.dispose();
        messenger.setMockMethodCallHandler(channel, null);
        messenger.setMockMethodCallHandler(events, null);
      }
    },
  );

  test(
    'Android USB class scan preserves identical-model ports and excludes HID',
    () async {
      const channel = MethodChannel(
        'com.elriztechnology.unified_esc_pos_printer/methods',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'usbListDevices') {
          return [
            for (final path in ['/usb/1', '/usb/2'])
              {
                'vid': 1,
                'pid': 2,
                'deviceName': path,
                'productName': 'Fixture',
                'hasPrinterClass': true,
                'interfaceClasses': [7],
              },
            {
              'vid': 3,
              'pid': 4,
              'deviceName': '/usb/3',
              'productName': 'Keyboard',
              'hasPrinterClass': false,
              'interfaceClasses': [3],
            },
          ];
        }
        return null;
      });
      final connector = usb.UsbConnectorImpl();
      final devices = await connector.scan().first;
      expect(devices.map((d) => d.identifier), ['1:2:/usb/1', '1:2:/usb/2']);
      await connector.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    },
  );
}
