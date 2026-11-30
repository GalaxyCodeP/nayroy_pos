import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:unified_esc_pos_printer/unified_esc_pos_printer.dart';

/// Injectable boundary: production always uses native transports.
abstract class PrinterTransport {
  Stream<PrinterConnectionState> get states;
  bool get connected;
  Future<List<UsbPrinterDevice>> scanUsb();
  Future<List<BlePrinterDevice>> scanBle();
  Future<List<BluetoothPrinterDevice>> scanClassic();
  Future<void> connect(PrinterDevice device);
  Future<void> write(List<int> bytes);
  Future<void> disconnect();
  Future<void> dispose();
}

class NativePrinterTransport implements PrinterTransport {
  final UsbConnector _usb = UsbConnector();
  final BleConnector _ble = BleConnector();
  final BluetoothConnector _classic = BluetoothConnector();
  late final PrinterManager _manager = PrinterManager(
    usbConnector: _usb,
    bleConnector: _ble,
    bluetoothConnector: _classic,
  );

  void _supported({bool ble = false}) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            (ble || defaultTargetPlatform != TargetPlatform.windows))) {
      throw UnsupportedError(
        ble
            ? 'BLE รองรับในแอป Android เท่านั้น'
            : 'USB / Bluetooth Classic รองรับในแอป Android และ Windows',
      );
    }
  }

  @override
  Stream<PrinterConnectionState> get states => _manager.stateStream;
  @override
  bool get connected => _manager.isConnected;

  // Use connector streams directly: manager.scanPrinters swallows scan errors.
  @override
  Future<List<UsbPrinterDevice>> scanUsb() async {
    _supported();
    var found = <UsbPrinterDevice>[];
    await for (final batch in _usb.scan()) {
      found = batch;
    }
    return found;
  }

  @override
  Future<List<BlePrinterDevice>> scanBle() async {
    _supported(ble: true);
    var found = <BlePrinterDevice>[];
    try {
      await for (final batch in _ble.scan(
        timeout: const Duration(seconds: 10),
      )) {
        found = batch;
      }
      return found;
    } finally {
      await _ble.stopScan();
    }
  }

  @override
  Future<List<BluetoothPrinterDevice>> scanClassic() async {
    _supported();
    var found = <BluetoothPrinterDevice>[];
    try {
      await for (final batch in _classic.scan(
        timeout: const Duration(seconds: 12),
      )) {
        found = batch;
      }
      return found;
    } finally {
      await _classic.stopScan();
    }
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    if (device is! NetworkPrinterDevice) {
      _supported(ble: device is BlePrinterDevice);
    }
    await _manager.connect(device, timeout: const Duration(seconds: 30));
    if (!_manager.isConnected) throw StateError('การเชื่อมต่อยังไม่พร้อม');
  }

  @override
  Future<void> write(List<int> bytes) async {
    await _manager.printBytes(bytes);
    await _manager.waitWriteComplete();
  }

  @override
  Future<void> disconnect() => _manager.disconnect();
  @override
  Future<void> dispose() => _manager.dispose();
}
