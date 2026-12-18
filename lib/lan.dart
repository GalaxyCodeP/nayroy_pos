import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'database.dart';
import 'models.dart';
import 'settings_service.dart';

import 'package:path/path.dart' as path;

typedef RowData = Map<String, dynamic>;
const tables = [
  'categories',
  'products',
  'sales',
  'sale_items',
  'lan_sales',
  'tracked',
  'movements',
];
const port = 38471;
String randomCode() =>
    base64UrlEncode(List.generate(24, (_) => Random.secure().nextInt(256)));
String digest(Object data) =>
    sha256.convert(utf8.encode(jsonEncode(data))).toString();
bool privateIp(String ip) =>
    RegExp(r'^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)').hasMatch(ip) &&
    InternetAddress.tryParse(ip)?.type == InternetAddressType.IPv4;
final lan = Lan();

class Lan extends ChangeNotifier {
  SettingsService settings = SettingsService();
  String? syncError;
  int _epoch = 0;
  Future<bool>? _refresh;
  String _logoHash = '';
  Future<RowData> _profile(String? known) async {
    final fields = settings.receiptProfile;
    final logo = settings.logoPath;
    if (logo.isEmpty || !await File(logo).exists())
      return {...fields, 'logoHash': ''};
    final bytes = await File(logo).readAsBytes();
    if (bytes.length > 20 * 1024 * 1024)
      throw StateError('โลโก้ใหญ่เกิน 20 MB กรุณาลดขนาดบนเครื่องหลัก');
    final hash = sha256.convert(bytes).toString();
    return {
      ...fields,
      'logoHash': hash,
      if (known != hash) 'logo': base64Encode(bytes),
    };
  }

  Future<void> _applyProfile(RowData data, int epoch) async {
    final fields = {
      for (final k in settings.receiptProfile.keys) k: data[k] as String,
    };
    final hash = data['logoHash'] as String;
    String file = '';
    if (hash.isNotEmpty) {
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(hash))
        throw const FormatException();
      if (data['logo'] != null) {
        final bytes = base64Decode(data['logo'] as String);
        if (sha256.convert(bytes).toString() != hash)
          throw const FormatException();
        file = path.join(await getDatabasesPath(), 'lan_logo_$hash');
        await File(file).writeAsBytes(bytes, flush: true);
      } else {
        if (hash != _logoHash ||
            settings.logoPath.isEmpty ||
            !await File(settings.logoPath).exists())
          throw const FormatException();
        file = settings.logoPath;
      }
    }
    if (epoch != _epoch || !client) return;
    _logoHash = hash;
    settings.useProfile({...fields, 'logoPath': file});
  }

  final locked = ValueNotifier(false);
  final store = AppDatabase.instance;
  ServerSocket? server;
  String host = '', key = '';
  bool get client => host.isNotEmpty;
  bool get master => !client && key.isNotEmpty;
  bool online = false, busy = false;
  RowData? pending;
  DateTime? last;
  Timer? timer;
  Future<Database> get db => store.db;
  Future<void> init() async {
    final d = await db;
    final c = await d.query('lan_config');
    if (c.isNotEmpty) {
      host = c.first['host'] as String;
      key = c.first['secret'] as String;
      pending = jsonDecode(c.first['pending'] as String? ?? 'null');
      if (master) {
        try {
          await listen();
        } catch (_) {}
      }
      if (client) {
        settings.useProfile({});
        unawaited(check());
      }
    }
    timer ??= Timer.periodic(const Duration(seconds: 6), (_) {
      if (client && !busy && !locked.value) unawaited(check());
      if (master) notifyListeners();
    });
  }

  Future<void> configure(String ip, String secret) async {
    if ((pending != null && (ip.isEmpty || key != secret)) || busy)
      throw StateError('ตรวจสอบบิลค้างก่อน');
    RowData? profile;
    if (ip.isNotEmpty) {
      if (!privateIp(ip) ||
          secret.length != 32 ||
          master ||
          client && key != secret)
        throw StateError('รหัสจับคู่ไม่ถูกต้อง หรือยังผูกกับร้านอื่น');
      if (!client && !(await empty(await db)))
        throw StateError('เครื่องนี้มีข้อมูลเดิม จึงไม่เปลี่ยนเป็นเครื่องรอง');
      try {
        profile = await request({'op': 'shop'}, ip, secret) as RowData;
      } on Rejected catch (e) {
        throw StateError('กรุณาใช้ 1.0.6 ขึ้นไปทั้งสองเครื่อง • ${e.message}');
      }
    }
    await (await db).insert('lan_config', {
      'id': 1,
      'host': ip,
      'secret': secret,
      'pending': pending == null ? null : jsonEncode(pending),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await server?.close();
    server = null;
    host = ip;
    key = secret;
    _epoch++;
    _refresh = null;
    _logoHash = '';
    syncError = null;
    settings.useProfile(client ? <String, String>{} : null);
    online = false;
    if (profile != null) {
      await _applyProfile(profile, _epoch);
      online = true;
    }
    if (master) await listen();
    notifyListeners();
  }

  Future<void> listen() async {
    if (server != null) return;
    server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    server!.listen((s) => unawaited(serve(s)));
    notifyListeners();
  }

  Future<bool> check() {
    if (!client) return Future.value(true);
    final epoch = _epoch;
    return _refresh ??= _sync(epoch).whenComplete(() {
      if (epoch == _epoch) _refresh = null;
    });
  }

  Future<bool> _sync(int epoch) async {
    String? error;
    try {
      final existing = settings.logoPath;
      final known = existing.isNotEmpty && File(existing).existsSync()
          ? _logoHash
          : '';
      final data = await call({'op': 'shop', 'logoHash': known}) as RowData;
      if (epoch != _epoch) return false;
      await _applyProfile(data, epoch);
    } on Rejected catch (e) {
      error = 'ตรวจรุ่นเครื่องหลัก ต้องใช้ 1.0.6 ขึ้นไป • ${e.message}';
    } catch (_) {
      error = 'ซิงก์ข้อมูลร้านไม่ได้ ตรวจ Wi-Fi และเครื่องหลัก';
    }
    if (epoch != _epoch) return false;
    syncError = error;
    online = error == null;
    notifyListeners();
    return online;
  }

  Future<dynamic> call(RowData m) async {
    try {
      return await request(m, host, key);
    } on StateError {
      rethrow;
    } catch (_) {
      throw StateError(
        'ติดต่อเครื่องหลักไม่ได้ ตรวจ Wi-Fi และเปิดแอปเครื่องหลัก',
      );
    }
  }

  Future<dynamic> read(RowData m) => client ? call(m) : dispatch(m);
  Future<dynamic> dispatch(RowData m) async {
    final d = await db;
    switch (m['op']) {
      case 'shop':
        return _profile(m['logoHash'] as String?);
      case 'ping':
        return true;
      case 'validate':
        for (final i in m['items'] as List) {
          if (i['id'] == null) continue;
          final r = await d.rawQuery(
            'SELECT p.*,t.product_id FROM products p LEFT JOIN tracked t ON p.id=t.product_id WHERE p.id=?',
            [i['id']],
          );
          if (r.isEmpty ||
              r.first['available_for_sale'] != 1 ||
              [
                'name',
                'cost',
                'barcode',
                'price',
              ].any((k) => r.first[k] != i[k]))
            throw StateError('ข้อมูลเปลี่ยน กรุณาเลือกสินค้าใหม่');
          if (r.first['product_id'] != null &&
              (r.first['stock'] as int) < i['qty'])
            throw StateError('สต๊อกไม่พอ: ${i["name"]}');
        }
        return true;
      case 'catalog':
        return await d.transaction(
          (t) async => [
            await t.query('products', orderBy: 'name COLLATE NOCASE'),
            await t.query('categories', orderBy: 'name COLLATE NOCASE'),
          ],
        );
      case 'report':
        final a = m['start'] as int, b = m['end'] as int;
        return await d.transaction(
          (t) async => [
            await t.rawQuery(
              'SELECT s.*, l.token IS NOT NULL AS secondary FROM sales s LEFT JOIN lan_sales l ON l.sale_id=s.id WHERE created_at>=? AND created_at<? ORDER BY created_at',
              [a, b],
            ),
            await t.rawQuery(
              'SELECT si.sale_id,si.name,si.qty,si.price,si.cost FROM sale_items si JOIN sales s ON s.id=si.sale_id WHERE s.created_at>=? AND s.created_at<?',
              [a, b],
            ),
          ],
        );
      case 'day':
        final start = m['start'] as int;
        return await d.rawQuery(
          'SELECT s.*, l.token IS NOT NULL AS secondary, (SELECT SUM(cost*qty) FROM sale_items WHERE sale_id=s.id) AS costs FROM sales s LEFT JOIN lan_sales l ON l.sale_id=s.id WHERE created_at>=? AND created_at<? ORDER BY s.id DESC',
          [start, start + 86400000],
        );
      case 'items':
        return await d.query(
          'sale_items',
          where: 'sale_id=?',
          whereArgs: [m['id'] as int],
        );
      case 'sale':
        final sale = Sale.fromMap({
          ...m['sale'] as RowData,
          'id': 0,
          'created_at': DateTime.now().millisecondsSinceEpoch,
          'status': 'paid',
        });
        final items = (m['items'] as List)
            .map((v) => SaleItem.fromMap(v))
            .toList();
        if (items.isEmpty ||
            items.any((i) => i.qty <= 0 || i.price < 0) ||
            sale.subtotal != items.fold<int>(0, (n, i) => n + i.total) ||
            sale.discount < 0 ||
            sale.total < 0 ||
            sale.total != sale.subtotal - sale.discount ||
            sale.received < sale.total ||
            sale.change != sale.received - sale.total ||
            !['cash', 'promptpay'].contains(sale.method))
          throw StateError('ข้อมูลบิลไม่ถูกต้อง');
        return await store.createSale(
          sale,
          items,
          token: m['token'] as String,
          fingerprint: digest(m),
        );
      default:
        throw StateError('คำสั่งไม่ถูกต้อง');
    }
  }

  Future<int> submit(Sale s, List<SaleItem> items) async {
    if (!client) return store.createSale(s, items);
    if (pending != null || busy)
      throw StateError('มีบิลรอยืนยัน ไปที่เมนู Wi-Fi');
    final m = {
      'op': 'sale',
      'token': randomCode(),
      'sale': {
        'subtotal': s.subtotal,
        'total': s.total,
        'discount': s.discount,
        'received': s.received,
        'change_amt': s.change,
        'method': s.method,
      },
      'items': items.map((i) => i.toMap(0)).toList(),
    };
    await (await db).update('lan_config', {
      'pending': jsonEncode(m),
    }, where: 'id=1');
    pending = m;
    return resume();
  }

  Future<int> resume() async {
    if (busy || pending == null) throw StateError('กำลังตรวจสอบ');
    busy = true;
    try {
      final id = await call(pending!) as int;
      await clearPending();
      return id;
    } on Rejected catch (e) {
      await clearPending();
      throw StateError(e.message);
    } catch (_) {
      throw StateError(
        'ยังไม่ทราบผลบิล ห้ามรับเงินซ้ำ ไปที่ Wi-Fi เพื่อยืนยันบิลเดิม',
      );
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> clearPending() async {
    await (await db).update('lan_config', {'pending': null}, where: 'id=1');
    pending = null;
  }

  Future<void> serve(Socket s) async {
    final secret = key;
    final reader = StreamIterator(lines(s, 1500000));
    try {
      if (!master ||
          !privateIp(s.remoteAddress.address) && !s.remoteAddress.isLoopback)
        return;
      final challenge = randomCode();
      s.writeln(challenge);
      await s.flush();
      if (!await reader.moveNext()) return;
      final req = await openLine(reader.current, secret, 'in$challenge');
      if (!master || secret != key) return;
      last = DateTime.now();
      RowData answer;
      try {
        answer = {'data': await dispatch(req)};
      } on StateError catch (e) {
        answer = {'error': e.message};
      }
      s.writeln(await seal(answer, secret, 'out$challenge'));
      await s.flush();
    } catch (_) {
      // Unknown peers and broken connections receive no data.
    } finally {
      await reader.cancel();
      await s.close();
      s.destroy();
    }
  }

  Future<bool> empty(DatabaseExecutor t) async {
    for (final name in tables) {
      if ((await t.query(name, limit: 1)).isNotEmpty) return false;
    }
    return true;
  }

  Future<Uint8List> backup() async {
    final data = await (await db).transaction(
      (t) async => {
        for (final name in tables) name: await t.query(name),
        'seq': await t.query(
          'sqlite_sequence',
          where: "name IN ('sales','sale_items','products','categories')",
        ),
      },
    );
    return Uint8List.fromList(
      utf8.encode(
        jsonEncode({'nayroy': 1, 'data': data, 'hash': digest(data)}),
      ),
    );
  }

  Future<void> restore(List<int> bytes) async {
    final file = jsonDecode(utf8.decode(bytes));
    if (file['nayroy'] != 1 || file['hash'] != digest(file['data']))
      throw StateError('ไฟล์ไม่สมบูรณ์');
    await (await db).transaction((t) async {
      if (master || client || !await empty(t))
        throw StateError('กู้คืนได้เฉพาะเครื่องเปล่าในโหมดเดี่ยว');
      for (final name in tables) {
        final cols = (await t.rawQuery('PRAGMA table_info($name)'))
            .map((r) => r['name'])
            .toSet();
        for (final row in file['data'][name] as List) {
          if (!cols.containsAll((row as RowData).keys))
            throw StateError('รูปแบบข้อมูลไม่ตรง');
          await t.insert(name, row);
        }
      }
      for (final row in file['data']['seq']) {
        if (!tables.take(4).contains(row['name'])) throw StateError('ลำดับผิด');
        if (await t.rawUpdate(
              'UPDATE sqlite_sequence SET seq=MAX(seq,?) WHERE name=?',
              [row['seq'], row['name']],
            ) ==
            0)
          await t.insert('sqlite_sequence', {
            'name': row['name'],
            'seq': row['seq'],
          });
      }
      if ((await t.rawQuery('PRAGMA foreign_key_check')).isNotEmpty)
        throw StateError('ข้อมูลไม่ครบ');
    });
  }
}

class Rejected extends StateError {
  Rejected(super.message);
}

final cipher = AesGcm.with256bits();
SecretKey derive(String secret) =>
    SecretKey(sha256.convert(utf8.encode(secret)).bytes);
Future<String> seal(RowData data, String secret, String tag) async =>
    base64Encode(
      (await cipher.encrypt(
        utf8.encode(jsonEncode(data)),
        secretKey: derive(secret),
        aad: utf8.encode(tag),
      )).concatenation(),
    );
Future<RowData> openLine(String line, String secret, String tag) async =>
    jsonDecode(
      utf8.decode(
        await cipher.decrypt(
          SecretBox.fromConcatenation(
            base64Decode(line),
            nonceLength: 12,
            macLength: 16,
          ),
          secretKey: derive(secret),
          aad: utf8.encode(tag),
        ),
      ),
    );
Stream<String> lines(Socket s, int limit) {
  var n = 0;
  return s
      .timeout(const Duration(seconds: 12))
      .map<List<int>>((b) {
        n += b.length;
        if (n > limit) throw const FormatException();
        return b;
      })
      .transform(utf8.decoder)
      .transform(const LineSplitter());
}

Future<dynamic> request(RowData m, String ip, String secret) async {
  final s = await Socket.connect(ip, port, timeout: const Duration(seconds: 4));
  final it = StreamIterator(lines(s, 32000000));
  try {
    if (!await it.moveNext() || it.current.length != 32)
      throw const FormatException();
    final challenge = it.current;
    s.writeln(await seal(m, secret, 'in$challenge'));
    await s.flush();
    if (!await it.moveNext()) throw const FormatException();
    final r = await openLine(it.current, secret, 'out$challenge');
    if (r['error'] != null) throw Rejected(r['error']);
    return r['data'];
  } finally {
    await it.cancel();
    s.destroy();
  }
}
