import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'lan.dart';
import 'models.dart';
import 'pos_state.dart';

class LanScreen extends StatefulWidget {
  const LanScreen({super.key});
  @override
  State<LanScreen> createState() => _LanScreenState();
}

class _LanScreenState extends State<LanScreen> {
  bool working = false;
  String message = '';
  List<String> ips = [];
  @override
  void initState() {
    super.initState();
    addresses();
  }

  Future<void> addresses() async {
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);
    if (mounted)
      setState(
        () => ips = list
            .expand((e) => e.addresses)
            .map((a) => a.address)
            .where(privateIp)
            .toList(),
      );
  }

  Future<void> run(Future<String> Function() task) async {
    if (working) return;
    setState(() {
      working = true;
      message = '';
    });
    try {
      message = await task();
    } catch (e) {
      message = e is StateError
          ? e.message
          : 'ทำรายการไม่สำเร็จ ตรวจ Wi-Fi รหัสจับคู่ หรือไฟล์สำรอง ($e)';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<bool> export() async {
    final data = await lan.backup();
    final path = await FilePicker.saveFile(
      fileName: 'nayroy-${DateTime.now().millisecondsSinceEpoch}.json',
      bytes: data,
    );
    if (path == null) return false;
    if (Platform.isWindows)
      await File.fromUri(path).writeAsBytes(data, flush: true);
    return true;
  }

  Future<void> showQr(String ip) async {
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ให้เครื่อง 2 สแกน • เก็บรหัสเป็นความลับ'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImageView(
                backgroundColor: Colors.white,
                data: 'nay1|$ip|${lan.key}',
                size: 190,
              ),
              SelectableText('$ip\n${lan.key}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('ปิด'),
          ),
        ],
      ),
    );
  }

  Future<String> pair(bool camera) async {
    String? code;
    if (camera) {
      bool done = false;
      code = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: const Text('สแกน QR จากเครื่องหลัก')),
            body: MobileScanner(
              onDetect: (b) {
                final raw = b.barcodes.firstOrNull?.rawValue;
                if (!done && raw != null && raw.startsWith('nay1|')) {
                  done = true;
                  Navigator.pop(ctx, raw);
                }
              },
            ),
          ),
        ),
      );
    } else {
      String ip = lan.host, k = '';
      code = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('จับคู่ด้วยตนเอง'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: ip,
                  onChanged: (v) => ip = v.trim(),
                  decoration: const InputDecoration(
                    labelText: 'IP เครื่องหลัก',
                  ),
                ),
                TextField(
                  onChanged: (v) => k = v.trim(),
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'รหัสจากเครื่องหลัก',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(c, 'nay1|$ip|$k'),
              child: const Text('เชื่อมต่อ'),
            ),
          ],
        ),
      );
    }
    if (code == null) return '';
    final parts = code.split('|');
    if (parts.length != 3) throw StateError('QR ไม่ถูกต้อง');
    await lan.configure(parts[1], parts[2]);
    return 'จับคู่สำเร็จ • ตรวจสอบสินค้าและยอดก่อนขาย';
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.read<PosState>();
    return PopScope(
      canPop: !working,
      child: Scaffold(
        appBar: AppBar(title: const Text('ซิงก์ Wi-Fi และสำรองข้อมูล')),
        body: ListenableBuilder(
          listenable: lan,
          builder: (context, _) => AbsorbPointer(
            absorbing: working,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  lan.client
                      ? 'เครื่อง 2 • ${lan.host} • ${lan.online ? "เชื่อมต่อแล้ว" : "ขาดการเชื่อมต่อ"}'
                      : lan.master
                      ? 'เครื่อง 1 • ${lan.server == null ? "ยังไม่เปิดบริการ" : "เปิดบริการแล้ว"}'
                      : 'ใช้งานเครื่องเดียว',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (lan.client && lan.syncError != null)
                  Text(
                    lan.syncError!,
                    style: const TextStyle(color: Colors.red),
                  ),
                if (working) const LinearProgressIndicator(),
                if (message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      message,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                if (lan.pending != null) ...[
                  Text(
                    'บิลรอยืนยัน ${money(lan.pending!["sale"]["total"])} บาท • ห้ามรับเงินซ้ำ',
                  ),
                  FilledButton(
                    onPressed: () => run(() async {
                      final id = await lan.resume();
                      pos.clear();
                      return 'บันทึกแล้ว บิล #$id • พิมพ์ได้จากประวัติ';
                    }),
                    child: const Text('ส่งบิลเดิมอีกครั้ง / ตรวจเลขบิล'),
                  ),
                ],
                if (!lan.client) ...[
                  const Text(
                    'ข้อมูลสินค้า หมวดหมู่ สต๊อก และบิล • เก็บไฟล์สำรองไว้ในที่ปลอดภัยนอกเครื่อง ไฟล์สำรองไม่รวมข้อมูลร้าน พร้อมเพย์ และอุปกรณ์',
                  ),
                  OutlinedButton(
                    onPressed: () => run(
                      () async => await export() ? 'บันทึกไฟล์สำรองแล้ว' : '',
                    ),
                    child: const Text('ส่งออกไฟล์สำรอง'),
                  ),
                  if (!lan.master) ...[
                    OutlinedButton(
                      onPressed: () => run(() async {
                        final f = await FilePicker.pickFiles();
                        if (f.isEmpty) return '';
                        await lan.restore(await f.single.readAsBytes());
                        return 'กู้คืนแล้ว ตรวจสอบประวัติและสินค้า';
                      }),
                      child: const Text('กู้คืนจากไฟล์ • เฉพาะฐานข้อมูลว่าง'),
                    ),
                    FilledButton(
                      onPressed: () => run(() async {
                        if (!await export()) return 'ยกเลิกการเปิดเครื่องหลัก';
                        await lan.configure('', randomCode());
                        await addresses();
                        return 'เปิดแอปค้างไว้และให้เครื่อง 2 สแกน QR';
                      }),
                      child: const Text(
                        'เครื่อง 1 • สำรองแล้วเปิดเป็นเครื่องหลัก',
                      ),
                    ),
                  ] else ...[
                    Text(
                      'ติดต่อครั้งล่าสุด ${lan.last?.toLocal().toString().split(".").first ?? "รอเครื่องรอง"}',
                    ),
                    if (lan.server == null)
                      FilledButton(
                        onPressed: () => run(() async {
                          await lan.listen();
                          return 'เปิดบริการแล้ว';
                        }),
                        child: const Text('เปิดบริการอีกครั้ง'),
                      ),
                    TextButton(
                      onPressed: () => run(() async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text(
                              'ปิดเครื่องหลักและยกเลิกรหัสจับคู่?',
                            ),
                            content: const Text(
                              'ตรวจว่าเครื่องรองไม่มีบิลค้างก่อน หากเปิดใหม่ต้องเลิกจับคู่แล้วสแกนใหม่',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('ยืนยันปิด'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) await lan.configure('', '');
                        return '';
                      }),
                      child: const Text('ปิดการแชร์และยกเลิกรหัส'),
                    ),
                    for (final ip in ips)
                      FilledButton.icon(
                        onPressed: () => showQr(ip),
                        icon: const Icon(Icons.qr_code),
                        label: Text('แสดง QR จับคู่ • $ip'),
                      ),
                    TextButton(
                      onPressed: addresses,
                      child: const Text('ตรวจ IP ของ Wi-Fi อีกครั้ง'),
                    ),
                    const Text(
                      'ให้เครื่องหลักเปิดแอปค้างไว้ • หาก IP เปลี่ยน ให้สแกน QR ใหม่',
                    ),
                  ],
                  OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StockPage()),
                    ),
                    child: const Text('ตั้งค่านับสต๊อกสินค้า'),
                  ),
                ],
                if (!lan.master) ...[
                  const Divider(),
                  const Text(
                    'เครื่อง 2 ใช้สินค้าและบิลจากเครื่องหลัก จัดการสินค้าและยกเลิกบิลที่เครื่อง 1 เท่านั้น ข้อมูลร้านและพร้อมเพย์มาจากเครื่อง 1 • ตั้งค่าเครื่องพิมพ์และลิ้นชักแยกที่แต่ละเครื่อง',
                  ),
                  if (pos.items.isEmpty || lan.client) ...[
                    FilledButton.icon(
                      onPressed: () => run(() => pair(true)),
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('เครื่อง 2 • สแกน QR จับคู่'),
                    ),
                    OutlinedButton(
                      onPressed: () => run(() => pair(false)),
                      child: const Text('กรอก IP และรหัสเอง'),
                    ),
                  ] else
                    const Text('กรุณาปิดบิลในตะกร้าก่อนจับคู่'),
                  if (lan.client && lan.pending == null)
                    TextButton(
                      onPressed: () => run(() async {
                        if (pos.items.isNotEmpty)
                          throw StateError('มีสินค้าในตะกร้า');
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (c) => AlertDialog(
                            title: const Text('หยุดใช้ข้อมูลเครื่องหลัก?'),
                            content: const Text(
                              'เครื่องนี้จะกลับไปใช้ฐานข้อมูลในเครื่อง บิลใหม่จะไม่รวมกับเครื่องหลัก',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(c, true),
                                child: const Text('ยืนยันเลิกจับคู่'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) await lan.configure('', '');
                        return '';
                      }),
                      child: const Text('เลิกจับคู่'),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StockPage extends StatefulWidget {
  const StockPage({super.key});
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  String q = '';
  Future<List<Map<String, Object?>>> rows() async => (await lan.db).rawQuery(
    'SELECT p.*,t.product_id FROM products p LEFT JOIN tracked t ON p.id=t.product_id WHERE name LIKE ? OR barcode LIKE ? ORDER BY name',
    ['%$q%', '%$q%'],
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('นับสต๊อก • ตั้งยอดเมื่อหยุดขายทั้งสองเครื่อง'),
    ),
    body: Column(
      children: [
        TextField(
          onChanged: (v) => setState(() => q = v),
          decoration: const InputDecoration(labelText: 'ค้นหาชื่อหรือบาร์โค้ด'),
        ),
        Expanded(
          child: FutureBuilder(
            future: rows(),
            builder: (c, s) {
              if (!s.hasData)
                return const Center(child: CircularProgressIndicator());
              return ListView.builder(
                itemCount: s.data!.length,
                itemBuilder: (c, i) {
                  final r = s.data![i];
                  return ListTile(
                    title: Text('${r["name"]} • ${r["barcode"]}'),
                    trailing: Text(
                      r['product_id'] == null
                          ? 'ไม่นับ'
                          : 'เหลือ ${r["stock"]}',
                    ),
                    onTap: () async {
                      int? amount;
                      final v = await showDialog<int>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: Text(r['name'] as String),
                          content: TextField(
                            keyboardType: TextInputType.number,
                            onChanged: (v) => amount = int.tryParse(v),
                            decoration: const InputDecoration(
                              labelText: 'จำนวนคงเหลือจริง',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c, -1),
                              child: const Text('ไม่นับ'),
                            ),
                            FilledButton(
                              onPressed: () {
                                if ((amount ?? -1) >= 0)
                                  Navigator.pop(c, amount);
                              },
                              child: const Text('บันทึก'),
                            ),
                          ],
                        ),
                      );
                      if (v != null) {
                        await lan.store.setStock(
                          r['id'] as int,
                          v < 0 ? null : v,
                        );
                        if (mounted) setState(() {});
                      }
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
