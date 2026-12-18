import 'lan_screen.dart';
import 'lan.dart';

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;
import 'package:unified_esc_pos_printer/unified_esc_pos_printer.dart';

import 'database.dart';
import 'pos_state.dart';
import 'printer_service.dart';
import 'settings_service.dart';
import 'update_service.dart';
import 'usb_diagnostics.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsService s;
  bool _working = false;
  String _versionLabel = '-';
  late final TextEditingController bleService, bleWrite;
  late final TextEditingController shop, addr, phone, footer, pp, ip, port;

  @override
  void initState() {
    super.initState();
    s = context.read<SettingsService>();
    shop = TextEditingController(text: s.shopName);
    addr = TextEditingController(text: s.address);
    phone = TextEditingController(text: s.phone);
    footer = TextEditingController(text: s.footer);
    pp = TextEditingController(text: s.promptPayId);
    ip = TextEditingController(text: s.lanIp);
    port = TextEditingController(text: '${s.lanPort}');
    bleService = TextEditingController(text: s.bleServiceUuid);
    bleWrite = TextEditingController(text: s.bleWriteUuid);
    UpdateService.getCurrentVersionLabel().then((v) {
      if (mounted) setState(() => _versionLabel = v);
    });
  }

  Future<void> _save({bool quiet = false}) async {
    s.bleServiceUuid = bleService.text.trim();
    s.bleWriteUuid = bleWrite.text.trim();
    if (!s.paired) {
      s.shopName = shop.text.trim();
      s.address = addr.text.trim();
      s.phone = phone.text.trim();
      s.footer = footer.text.trim();
      s.promptPayId = pp.text.trim();
    }
    s.lanIp = ip.text.trim();
    s.lanPort = int.tryParse(port.text) ?? 9100;
    await s.save();
    if (!quiet && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('บันทึกการตั้งค่าแล้ว')));
    }
  }

  @override
  void dispose() {
    for (final c in [
      shop,
      addr,
      phone,
      footer,
      pp,
      ip,
      port,
      bleService,
      bleWrite,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickLogo() async {
    if (s.paired) return;
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        dialogTitle: 'เลือกรูปโลโก้ร้าน',
      );
      if (!mounted || res.isEmpty) return;
      final file = res.single;
      final bytes = await file.readAsBytes();
      if (bytes.length > 20 * 1024 * 1024)
        throw StateError('กรุณาเลือกโลโก้ไม่เกิน 20 MB');
      final dbPath = await getDatabasesPath();
      final ext = p.extension(file.name).isEmpty
          ? '.png'
          : p.extension(file.name);
      final destPath = p.join(dbPath, 'shop_logo$ext');
      await File(destPath).writeAsBytes(bytes);
      setState(() {
        s.logoPath = destPath;
      });
      await s.save();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('อัปเดตโลโก้ร้านแล้ว')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เลือกรูปไม่สำเร็จ: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  Future<void> _removeLogo() async {
    if (s.paired) return;
    if (s.logoPath.isNotEmpty) {
      final f = File(s.logoPath);
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    setState(() {
      s.logoPath = '';
    });
    await s.save();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ลบโลโก้ร้านแล้ว')));
    }
  }

  Future<void> _run(Future<void> Function() job) async {
    if (_working) return;
    setState(() => _working = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _save(quiet: true);
      if (!mounted) return;
      await job();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: Colors.red[700]),
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _pickUsb() async {
    final printer = context.read<PrinterService>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final devices = await printer.scanUsbPrinters();
      if (!mounted) return;
      if (devices.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'ไม่พบ USB Printer — เปิดเครื่องพิมพ์ ต่อสาย USB-B ผ่าน OTG แล้วลองค้นหาอีกครั้ง',
            ),
            duration: Duration(seconds: 7),
          ),
        );
        return;
      }
      final picked = await showDialog<UsbPrinterDevice>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('เลือกเครื่องพิมพ์ USB'),
          children: [
            for (final d in devices)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: ListTile(
                  leading: const Icon(Icons.usb),
                  title: Text(d.name),
                  subtitle: Text(d.identifier),
                ),
              ),
          ],
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          s.usbIdentifier = picked.identifier;
          s.usbName = picked.name;
          s.escPosConfirmed = false;
          s.cutterSupported = false;
          s.drawerSupported = false;
        });
        await _save(quiet: true);
        messenger.showSnackBar(
          SnackBar(content: Text('เลือก ${picked.name} แล้ว')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('ค้นหา USB ไม่สำเร็จ: $e'),
          backgroundColor: Colors.red[700],
        ),
      );
    }
  }

  Future<void> _useJhpA1UsbProfile() async {
    await context.read<PrinterService>().disconnect();
    if (!mounted) return;
    setState(s.useJhpA1UsbProfile);
    await _save(quiet: true);
  }

  Future<void> _showUsbDiagnostics() async {
    final report = await UsbDiagnostics.read();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ข้อมูล USB OTG'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(child: SelectableText(report)),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('คัดลอกข้อมูล USB แล้ว')),
                );
              }
            },
            child: const Text('คัดลอกข้อมูล'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ปิด'),
          ),
        ],
      ),
    );
  }

  Future<void> _factoryReset() async {
    if (lan.client || lan.master) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ปิดการรีเซ็ตขณะใช้ระบบ Wi-Fi')),
      );
      return;
    }
    var wipeData = false;
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('คืนค่าโรงงาน?'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'การตั้งค่าทั้งหมดจะถูกล้างและกลับเป็นค่าเริ่มต้น '
                  'รวมถึงเครื่องพิมพ์ที่เลือกไว้',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: wipeData,
                  onChanged: (v) => setS(() => wipeData = v ?? false),
                  title: const Text(
                    'ลบข้อมูลทั้งหมดด้วย (สินค้า หมวดหมู่ ประวัติการขาย)',
                  ),
                  subtitle: Text(
                    'ไม่สามารถกู้คืนได้',
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                ),
                const Text('พิมพ์คำว่า "รีเซ็ต" เพื่อยืนยัน'),
                TextField(controller: confirm, onChanged: (_) => setS(() {})),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
              ),
              onPressed: confirm.text.trim() == 'รีเซ็ต'
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: const Text('คืนค่าโรงงาน'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final printer = context.read<PrinterService>();
    final pos = context.read<PosState>();
    final messenger = ScaffoldMessenger.of(context);
    await printer.disconnect();
    await s.resetToDefaults();
    if (wipeData) {
      await AppDatabase.instance.wipeAllData();
      pos.clear();
    }
    if (!mounted) return;
    setState(() {
      shop.text = s.shopName;
      addr.text = s.address;
      phone.text = s.phone;
      footer.text = s.footer;
      pp.text = s.promptPayId;
      ip.text = s.lanIp;
      port.text = '${s.lanPort}';
      bleService.text = s.bleServiceUuid;
      bleWrite.text = s.bleWriteUuid;
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          wipeData
              ? 'คืนค่าโรงงานแล้ว: ล้างการตั้งค่าและข้อมูลทั้งหมด'
              : 'คืนค่าโรงงานแล้ว: ล้างการตั้งค่าทั้งหมด',
        ),
      ),
    );
  }

  Future<void> _pickBluetooth() async {
    final printer = context.read<PrinterService>();
    final devices = await printer.scanBluetooth();
    if (!mounted) return;
    if (devices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'ไม่พบอุปกรณ์ เปิด Bluetooth และโหมดค้นพบของเครื่องพิมพ์; Android 11 หรือต่ำกว่าอาจต้องเปิดตำแหน่ง',
          ),
        ),
      );
      return;
    }
    final picked = await showDialog<PrinterDevice>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(
          s.btBle
              ? 'เลือกอุปกรณ์ BLE (ต้องรองรับ ESC/POS)'
              : 'เลือก Bluetooth Classic / SPP',
        ),
        children: [
          for (final d in devices)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, d),
              child: ListTile(
                title: Text(d.name),
                subtitle: Text(
                  d is BlePrinterDevice
                      ? d.deviceId
                      : (d as BluetoothPrinterDevice).address,
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      s.btMac = picked is BlePrinterDevice
          ? picked.deviceId
          : (picked as BluetoothPrinterDevice).address;
      s.btName = picked.name;
      s.escPosConfirmed = false;
      s.cutterSupported = false;
      s.drawerSupported = false;
    });
    await _save(quiet: true);
  }

  @override
  Widget build(BuildContext context) {
    final printer = context.read<PrinterService>();

    final paired = context.select<SettingsService, bool>(
      (value) => value.paired,
    );
    Widget section(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('ตั้งค่า'),
        actions: [
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('บันทึก'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ValueListenableBuilder<bool>(
            valueListenable: printer.busy,
            builder: (context, printerBusy, _) => AbsorbPointer(
              absorbing: _working || printerBusy,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ListTile(
                    leading: const Icon(Icons.wifi),
                    title: const Text('ซิงก์ Wi-Fi และสำรองข้อมูล'),
                    onTap: () async {
                      final wasPaired = s.paired;
                      await Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LanScreen()),
                      );
                      if (mounted && wasPaired && !s.paired) {
                        shop.text = s.shopName;
                        addr.text = s.address;
                        phone.text = s.phone;
                        footer.text = s.footer;
                        pp.text = s.promptPayId;
                      }
                    },
                  ),
                  ListenableBuilder(
                    listenable: s,
                    builder: (context, _) {
                      if (!s.paired) return const SizedBox.shrink();
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.lock_outline),
                                title: Text(
                                  'ข้อมูลร้านและพร้อมเพย์จากเครื่องหลัก',
                                ),
                                subtitle: Text(
                                  'แก้ไขและบันทึกที่เครื่อง 1 • เครื่องพิมพ์และลิ้นชักตั้งค่าแยกกัน',
                                ),
                              ),
                              if (!s.profileReady)
                                const Text('กำลังรอข้อมูลจากเครื่องหลัก')
                              else ...[
                                if (s.logoPath.isNotEmpty)
                                  Image.file(
                                    File(s.logoPath),
                                    height: 80,
                                    errorBuilder: (_, __, ___) =>
                                        const Text('แสดงโลโก้ไม่ได้'),
                                  ),
                                Text(
                                  s.shopName,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                Text('ที่อยู่  ${s.address}'),
                                Text('โทรศัพท์  ${s.phone}'),
                                Text('ท้ายใบเสร็จ  ${s.footer}'),
                                Text(
                                  'พร้อมเพย์  ${s.promptPayId.isEmpty ? "ยังไม่ได้ตั้งค่า" : s.promptPayId}',
                                ),
                              ],
                              ListenableBuilder(
                                listenable: lan,
                                builder: (_, __) => Text(
                                  lan.online
                                      ? 'เชื่อมต่อแล้ว'
                                      : lan.syncError ?? 'รอเชื่อมต่อ • ข้อมูลที่แสดงอาจไม่ใช่ค่าล่าสุด',
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  if (!paired) ...[
                    section('ข้อมูลร้าน (แสดงบนใบเสร็จ)'),
                    const SizedBox(height: 4),
                    if (s.logoPath.isNotEmpty &&
                        File(s.logoPath).existsSync()) ...[
                      Center(
                        child: Column(
                          children: [
                            Container(
                              constraints: const BoxConstraints(
                                maxHeight: 100,
                                maxWidth: 200,
                              ),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Image.file(
                                File(s.logoPath),
                                fit: BoxFit.contain,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              children: [
                                TextButton.icon(
                                  onPressed: _pickLogo,
                                  icon: const Icon(
                                    Icons.photo_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('เปลี่ยนโลโก้'),
                                ),
                                TextButton.icon(
                                  onPressed: _removeLogo,
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.red,
                                  ),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  label: const Text('ลบโลโก้'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: _pickLogo,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: const Text(
                            'อัปโหลดโลโก้ร้าน (พิมพ์ตรงกลางด้านบนสลิป)',
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: shop,
                      decoration: const InputDecoration(labelText: 'ชื่อร้าน'),
                    ),
                    TextField(
                      controller: addr,
                      decoration: const InputDecoration(labelText: 'ที่อยู่'),
                    ),
                    TextField(
                      controller: phone,
                      decoration: const InputDecoration(labelText: 'เบอร์โทร'),
                    ),
                    TextField(
                      controller: footer,
                      decoration: const InputDecoration(
                        labelText: 'ข้อความท้ายใบเสร็จ',
                      ),
                    ),
                    section('รับเงินโอน'),
                    TextField(
                      controller: pp,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'เลขพร้อมเพย์ (เบอร์โทร 10 หลัก หรือ เลขบัตร 13 หลัก)',
                        helperText: 'ใช้สร้าง QR พร้อมยอดเงินตอนชำระ — QR สร้างในเครื่อง ไม่ต้องใช้เน็ต',
                      ),
                    ),
                  ],
                  section('เครื่องพิมพ์ใบเสร็จ + ลิ้นชักเก็บเงิน'),
                  OutlinedButton.icon(
                    onPressed: () => _run(_useJhpA1UsbProfile),
                    icon: const Icon(Icons.usb),
                    label: const Text(
                      'ตั้งค่า PHOMARK JHP-A1 • USB OTG • 80 mm',
                    ),
                  ),
                  if (s.printerModel == 'PHOMARK JHP-A1')
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'JHP-A1: เปิดเครื่องด้วยอะแดปเตอร์ของเครื่อง ต่อสายข้อมูล USB ผ่าน OTG แล้วค้นหาและเลือกอุปกรณ์จริง\n'
                        'ภาษาไทยพิมพ์เป็นภาพ ต้องทดสอบกับ firmware เครื่องนี้; เปิด cutter/ลิ้นชักเมื่อยืนยันฮาร์ดแวร์แล้ว',
                      ),
                    ),
                  ValueListenableBuilder<String>(
                    valueListenable: printer.status,
                    builder: (_, status, _) => ListTile(
                      leading: Icon(
                        printerBusy ? Icons.hourglass_top : Icons.print,
                      ),
                      title: Text(status),
                    ),
                  ),
                  const Text(
                    'เครื่องที่เลือกและบันทึกคือเครื่องพิมพ์เริ่มต้น การเลือกยังไม่ใช่การเชื่อมต่อ',
                  ),
                  SegmentedButton<PrinterType>(
                    segments: const [
                      ButtonSegment(
                        value: PrinterType.none,
                        label: Text('ไม่ใช้'),
                      ),
                      ButtonSegment(
                        value: PrinterType.lan,
                        label: Text('LAN / Wi-Fi'),
                      ),
                      ButtonSegment(
                        value: PrinterType.bluetooth,
                        label: Text('Bluetooth'),
                      ),
                      ButtonSegment(
                        value: PrinterType.usb,
                        label: Text('USB OTG'),
                      ),
                    ],
                    selected: {s.printerType},
                    onSelectionChanged: (v) => _run(() async {
                      await printer.disconnect();
                      if (!mounted) return;
                      setState(() {
                        s.printerType = v.first;
                        s.escPosConfirmed = false;
                        s.cutterSupported = false;
                        s.drawerSupported = false;
                      });
                      await _save(quiet: true);
                    }),
                  ),
                  const SizedBox(height: 12),
                  if (s.printerType == PrinterType.lan)
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: ip,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'IP เครื่องพิมพ์ เช่น 192.168.1.50',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: port,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Port',
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (s.printerType == PrinterType.usb)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.usb),
                      title: Text(
                        s.usbName.isEmpty
                            ? 'ยังไม่ได้เลือกเครื่องพิมพ์ USB'
                            : s.usbName,
                      ),
                      subtitle: Text(
                        s.usbIdentifier.isEmpty
                            ? 'ต่อสาย USB-C OTG แล้วค้นหา'
                            : 'USB ID: ${s.usbIdentifier}',
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => _run(_pickUsb),
                        child: const Text('ค้นหา USB'),
                      ),
                    ),
                  if (s.printerType == PrinterType.usb)
                    OutlinedButton.icon(
                      onPressed: () => _run(_showUsbDiagnostics),
                      icon: const Icon(Icons.info_outline),
                      label: const Text('ข้อมูล USB OTG สำหรับตรวจปัญหา'),
                    ),
                  if (s.printerType == PrinterType.bluetooth) ...[
                    SwitchListTile(
                      title: const Text('Bluetooth Low Energy (BLE)'),
                      subtitle: const Text(
                        'ปิด = Classic / SPP; เลือกตามคู่มือเครื่องพิมพ์',
                      ),
                      value: s.btBle,
                      onChanged: (v) => _run(() async {
                        await printer.disconnect();
                        setState(() {
                          s.btBle = v;
                          s.btMac = '';
                          s.btName = '';
                          s.escPosConfirmed = false;
                          s.cutterSupported = false;
                          s.drawerSupported = false;
                        });
                        await _save(quiet: true);
                      }),
                    ),
                    if (s.btBle) ...[
                      TextField(
                        controller: bleService,
                        decoration: const InputDecoration(
                          labelText: 'BLE service UUID (จากผู้ผลิต)',
                        ),
                      ),
                      TextField(
                        controller: bleWrite,
                        decoration: const InputDecoration(
                          labelText:
                              'BLE write characteristic UUID (จากผู้ผลิต)',
                        ),
                      ),
                      const Text(
                        'BLE รองรับ Android; ต้องเป็นช่องรับ ESC/POS ตามคู่มือ ไม่มี UUID สากลสำหรับเครื่องพิมพ์ทุกรุ่น',
                      ),
                    ] else
                      const Text(
                        'Android จะแสดงคำขอจับคู่ขณะเชื่อมต่อ; Windows ให้จับคู่ใน Settings ก่อนค้นหา',
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bluetooth),
                      title: Text(
                        s.btMac.isEmpty
                            ? 'ยังไม่ได้เลือกเครื่องพิมพ์'
                            : s.btName,
                      ),
                      subtitle: Text(s.btMac),
                      trailing: FilledButton.tonal(
                        onPressed: () => _run(_pickBluetooth),
                        child: const Text('ค้นหา Bluetooth'),
                      ),
                    ),
                  ],
                  SwitchListTile(
                    title: const Text(
                      'ยืนยันเครื่องพิมพ์รองรับ ESC/POS raster (GS v 0)',
                    ),
                    subtitle: const Text('ตรวจจากคู่มือผู้ผลิตก่อนเปิดใช้งาน'),
                    value: s.escPosConfirmed,
                    onChanged: (v) => setState(() => s.escPosConfirmed = v),
                  ),
                  SwitchListTile(
                    title: const Text('มีใบมีดตัดกระดาษ รองรับ GS V'),
                    value: s.cutterSupported,
                    onChanged: (v) => setState(() => s.cutterSupported = v),
                  ),
                  SwitchListTile(
                    title: const Text('มีลิ้นชัก รองรับ ESC p'),
                    value: s.drawerSupported,
                    onChanged: (v) => setState(() => s.drawerSupported = v),
                  ),
                  if (s.drawerSupported)
                    SwitchListTile(
                      title: const Text('ใช้ขาลิ้นชัก pin 5 (ปิด = pin 2)'),
                      value: s.drawerPin5,
                      onChanged: (v) => setState(() => s.drawerPin5 = v),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('ขนาดกระดาษ'),
                      const SizedBox(width: 16),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 58, label: Text('58 mm')),
                          ButtonSegment(value: 80, label: Text('80 mm')),
                        ],
                        selected: {s.paperMm},
                        onSelectionChanged: (v) =>
                            setState(() => s.paperMm = v.first),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('พิมพ์ใบเสร็จอัตโนมัติหลังชำระเงิน'),
                    value: s.autoPrint,
                    onChanged: (v) => setState(() => s.autoPrint = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('เปิดลิ้นชักอัตโนมัติเมื่อรับเงินสด'),
                    subtitle: const Text(
                      'ลิ้นชักต้องเสียบสาย RJ11 กับเครื่องพิมพ์',
                    ),
                    value: s.openDrawerOnCash,
                    onChanged: (v) => setState(() => s.openDrawerOnCash = v),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => _run(printer.connect),
                        child: const Text('เชื่อมต่อ / เชื่อมต่อใหม่'),
                      ),
                      OutlinedButton(
                        onPressed: () => _run(printer.disconnect),
                        child: const Text('ตัดการเชื่อมต่อ'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _run(printer.testPrint),
                        icon: const Icon(Icons.print),
                        label: const Text('ทดสอบพิมพ์'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _run(printer.openDrawer),
                        icon: const Icon(Icons.inventory_2),
                        label: const Text('ทดสอบเปิดลิ้นชัก'),
                      ),
                    ],
                  ),
                  section('อัปเดตแอพ'),
                  Text('เวอร์ชันปัจจุบัน: $_versionLabel'),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => _run(
                        () => UpdateService.checkAndPrompt(
                          context,
                          silent: false,
                        ),
                      ),
                      icon: const Icon(Icons.system_update),
                      label: const Text('ตรวจสอบอัปเดต'),
                    ),
                  ),
                  section('คืนค่าโรงงาน'),
                  const Text(
                    'ตั้งค่าทั้งหมดจะกลับเป็นค่าเริ่มต้น (ข้อมูลร้าน พร้อมเพย์ เครื่องพิมพ์) '
                    'และเลือกได้ว่าจะลบข้อมูลสินค้า หมวดหมู่ และประวัติการขายด้วยหรือไม่',
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                      ),
                      onPressed: () => _run(_factoryReset),
                      icon: const Icon(Icons.restore),
                      label: const Text('คืนค่าโรงงาน'),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
