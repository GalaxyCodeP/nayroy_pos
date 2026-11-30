import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:unified_esc_pos_printer/unified_esc_pos_printer.dart' as esc;

import 'printer_transport.dart';
import 'settings_service.dart';

class PrinterException implements Exception {
  final String message;
  PrinterException(this.message);
  @override
  String toString() => message;
}

/// One owner for transport state; selecting a default does not connect it.
class PrinterConnection {
  final SettingsService settings;
  final PrinterTransport transport;
  final status = ValueNotifier('ยังไม่ได้เชื่อมต่อ');
  final busy = ValueNotifier(false);
  StreamSubscription<esc.PrinterConnectionState>? _subscription;
  String? _connectedKey;

  PrinterConnection(this.settings, {PrinterTransport? transport})
    : transport = transport ?? NativePrinterTransport() {
    _subscription = this.transport.states.listen((state) {
      if (state == esc.PrinterConnectionState.disconnected ||
          state == esc.PrinterConnectionState.error) {
        _connectedKey = null;
        status.value = 'ไม่ได้เชื่อมต่อ / การเชื่อมต่อสิ้นสุด';
      }
    });
  }

  static String errorMessage(Object error) {
    if (error is PrinterException) return error.message;
    if (error is esc.PrinterException) {
      if (error.cause != null) return errorMessage(error.cause!);
      if (error is esc.PrinterPermissionException) {
        return 'ไม่มีสิทธิ์เข้าถึงอุปกรณ์ กรุณาอนุญาต USB หรืออุปกรณ์ใกล้เคียง';
      }
    }
    if (error is PlatformException) {
      final code = error.code.toUpperCase();
      if (code.contains('PERMISSION')) {
        return 'ไม่มีสิทธิ์เข้าถึงอุปกรณ์ กรุณาอนุญาตแล้วเชื่อมต่อใหม่';
      }
      if (code.contains('DISABLED') || code.contains('OFF')) {
        return 'กรุณาเปิด Bluetooth ในการตั้งค่าระบบ';
      }
      if (code.contains('CHARACTERISTIC')) {
        return 'ไม่พบ BLE UUID ที่กำหนด ตรวจคู่มือรุ่นเครื่องพิมพ์';
      }
      if (code.contains('TIMEOUT')) return 'อุปกรณ์ไม่ตอบสนองภายในเวลาที่กำหนด';
      if (code.contains('NOT_FOUND')) {
        return 'ไม่พบอุปกรณ์ที่เลือก กรุณาค้นหาและเลือกใหม่';
      }
      if (code.contains('SCAN_FAILED')) {
        return 'เริ่มค้นหาไม่ได้ ตรวจ Bluetooth และเปิดตำแหน่งบน Android 11 หรือต่ำกว่า';
      }
    }
    if (error is UnsupportedError) return error.message ?? 'แพลตฟอร์มไม่รองรับ';
    return 'ติดต่อเครื่องพิมพ์ไม่สำเร็จ ตรวจไฟ สาย สิทธิ์ และชนิดการเชื่อมต่อ แล้วเชื่อมต่อใหม่';
  }

  Future<T> exclusive<T>(Future<T> Function() job) async {
    if (busy.value) {
      throw PrinterException('กำลังทำงานกับเครื่องพิมพ์ กรุณารอ ไม่ต้องกดซ้ำ');
    }
    busy.value = true;
    try {
      return await job();
    } catch (e) {
      _connectedKey = null;
      try {
        await transport.disconnect();
      } catch (_) {}
      final message = errorMessage(e);
      status.value = 'เกิดข้อผิดพลาด: $message';
      throw PrinterException(message);
    } finally {
      busy.value = false;
    }
  }

  Future<void> disconnect() => exclusive(() async {
    await transport.disconnect();
    _connectedKey = null;
    status.value = 'ยังไม่ได้เชื่อมต่อ';
  });

  Future<void> connect() => exclusive(connectSelected);

  Future<void> connectSelected() async {
    if (!settings.escPosConfirmed) {
      throw PrinterException(
        'กรุณายืนยันจากคู่มือว่าเครื่องพิมพ์รองรับ ESC/POS raster ก่อนส่งคำสั่ง',
      );
    }
    final key =
        '${settings.printerType}:${settings.usbIdentifier}:${settings.btMac}:${settings.btBle}:${settings.bleServiceUuid}:${settings.bleWriteUuid}:${settings.lanIp}:${settings.lanPort}';
    if (_connectedKey == key && transport.connected) return;
    await transport.disconnect();
    status.value = 'กำลังเชื่อมต่อ';
    final esc.PrinterDevice device;
    switch (settings.printerType) {
      case PrinterType.none:
        throw PrinterException('ยังไม่ได้ตั้งค่าเครื่องพิมพ์');
      case PrinterType.usb:
        final devices = await transport.scanUsb();
        final matches = devices
            .where((d) => d.identifier == settings.usbIdentifier)
            .toList();
        if (matches.length != 1) {
          throw PrinterException(
            'ไม่พบ USB ที่เลือก กรุณาค้นหาและเลือกใหม่หลังเสียบสาย',
          );
        }
        device = matches.single;
      case PrinterType.bluetooth:
        if (settings.btMac.isEmpty) {
          throw PrinterException('กรุณาค้นหาและเลือกเครื่องพิมพ์ Bluetooth');
        }
        if (settings.btBle) {
          final uuid = RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          );
          if (!uuid.hasMatch(settings.bleServiceUuid) ||
              !uuid.hasMatch(settings.bleWriteUuid)) {
            throw PrinterException(
              'กรอก BLE service UUID และ write characteristic UUID แบบเต็มตามคู่มือผู้ผลิต',
            );
          }
          device = esc.BlePrinterDevice(
            name: settings.btName,
            deviceId: settings.btMac,
            serviceUuid: settings.bleServiceUuid,
            txCharacteristicUuid: settings.bleWriteUuid,
          );
        } else {
          device = esc.BluetoothPrinterDevice(
            name: settings.btName,
            address: settings.btMac,
          );
        }
      case PrinterType.lan:
        if (settings.lanIp.isEmpty) {
          throw PrinterException('กรุณากรอก IP เครื่องพิมพ์');
        }
        device = esc.NetworkPrinterDevice(
          name: 'LAN',
          host: settings.lanIp,
          port: settings.lanPort,
        );
    }
    await transport.connect(device);
    _connectedKey = key;
    status.value = 'เชื่อมต่อช่องทางแล้ว (ยังไม่ยืนยันกระดาษ/ผลพิมพ์)';
  }

  Future<void> send(List<int> bytes) async {
    await connectSelected();
    status.value = 'กำลังส่งข้อมูล';
    try {
      await transport.write(bytes);
      status.value =
          'ส่งข้อมูลแล้ว กรุณาตรวจสลิปจริง (ไม่ใช่การยืนยันพิมพ์เสร็จ)';
    } catch (e) {
      throw PrinterException(
        '${errorMessage(e)} อาจพิมพ์ไปแล้วบางส่วน ตรวจสลิปก่อนสั่งพิมพ์ซ้ำ',
      );
    }
  }

  Future<List<esc.UsbPrinterDevice>> scanUsbPrinters() => exclusive(() async {
    await transport.disconnect();
    status.value = 'กำลังค้นหา USB';
    final devices = await transport.scanUsb();
    status.value = 'ค้นพบ ${devices.length} อุปกรณ์ ยังไม่ได้เชื่อมต่อ';
    return devices;
  });

  Future<List<esc.PrinterDevice>> scanBluetooth() => exclusive(() async {
    await transport.disconnect();
    status.value = 'กำลังค้นหา Bluetooth';
    final List<esc.PrinterDevice> devices = settings.btBle
        ? await transport.scanBle()
        : await transport.scanClassic();
    status.value = 'ค้นพบ ${devices.length} อุปกรณ์ ยังไม่ได้เชื่อมต่อ';
    return devices;
  });

  Future<void> dispose() async {
    await _subscription?.cancel();
    await transport.dispose();
    status.dispose();
    busy.dispose();
  }
}
