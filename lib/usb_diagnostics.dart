import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Read-only Android USB descriptors. No open, permission request or print data.
class UsbDiagnostics {
  static const _channel = MethodChannel(
    'com.elriztechnology.unified_esc_pos_printer/methods',
  );

  static Future<String> read() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError('ข้อมูล USB OTG นี้ใช้ได้ในแอป Android เท่านั้น');
    }
    final raw = await _channel.invokeMethod<List<dynamic>>('usbListDevices');
    if (raw == null || raw.isEmpty) {
      return 'Android ยังไม่พบอุปกรณ์ USB\nตรวจไฟเครื่องพิมพ์ สายข้อมูล และสาย OTG/USB Host แล้วลองใหม่';
    }
    // Explicit allowlist excludes serial numbers and any unrelated device data.
    final devices = raw
        .whereType<Map>()
        .map(
          (d) => {
            for (final key in [
              'vid',
              'pid',
              'deviceName',
              'productName',
              'manufacturerName',
              'interfaceClasses',
              'interfaces',
              'hasPrinterClass',
              'hasPermission',
            ])
              key: d[key],
          },
        )
        .toList();
    return 'รายการนี้เป็นอุปกรณ์ USB ที่ Android เห็นจริง\n'
        'ยังไม่ยืนยันว่าเป็นเครื่องพิมพ์ที่แอปรองรับ\n'
        'hasPermission=false ก่อนเชื่อมต่อเป็นเรื่องปกติ ระบบจะขอสิทธิ์ตอนเปิดอุปกรณ์\n\n'
        '${const JsonEncoder.withIndent('  ').convert(devices)}';
  }
}
