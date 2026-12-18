import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:nayroy_pos/lan.dart';
import 'package:nayroy_pos/database.dart';
import 'package:nayroy_pos/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('old database, concurrent LAN sale, retry, void, restore', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('naylan');
    await databaseFactory.setDatabasesPath(dir.path);
    final old = await openDatabase(
      '${dir.path}/nayroy_pos.db',
      version: 3,
      onCreate: (d, v) async {
        await d.execute(
          'CREATE TABLE sales(id INTEGER PRIMARY KEY AUTOINCREMENT, created_at INTEGER NOT NULL, subtotal INTEGER NOT NULL, discount INTEGER NOT NULL,total INTEGER NOT NULL,received INTEGER NOT NULL,change_amt INTEGER NOT NULL,method TEXT NOT NULL,status TEXT NOT NULL)',
        );
        await d.execute(
          "INSERT INTO sales VALUES(42,100,200,0,200,200,0,'cash','paid')",
        );
      },
    );
    await old.close();
    final store = AppDatabase.instance;
    final d = await store.db;
    final host = Lan()..key = randomCode();
    try {
      expect((await d.query('sales')).single['id'], 42);
      expect(
        await Directory('${dir.path}/nayroy_pos.db.pre-lan').exists(),
        isTrue,
      );
      final id = await store.saveProduct(const Product(name: 'ชา', price: 100));
      await store.setStock(id, 2);
      await host.listen();
      Future<dynamic> send(RowData data) =>
          request(data, '127.0.0.1', host.key);
      expect(await send({'op': 'ping'}), true);
      await expectLater(
        request({'op': 'ping'}, '127.0.0.1', randomCode()),
        throwsA(anything),
      );
      final item = SaleItem(productId: id, name: 'ชา', price: 100, qty: 1);
      final sale = Sale(
        createdAt: DateTime.now(),
        subtotal: 100,
        total: 100,
        received: 100,
        change: 0,
        discount: 0,
        method: 'cash',
      );
      final m = {
        'op': 'sale',
        'token': randomCode(),
        'sale': {
          'subtotal': 100,
          'total': 100,
          'discount': 0,
          'received': 100,
          'change_amt': 0,
          'method': 'cash',
        },
        'items': [item.toMap(0)],
      };
      final results = await Future.wait<dynamic>([
        send(m),
        store.createSale(sale, [item]),
        send(m),
      ]);
      expect(results[0], results[2]);
      expect(results[1], isNot(results[0]));
      expect((await d.query('products')).single['stock'], 0);
      await expectLater(
        send({...m, 'token': randomCode()}),
        throwsA(isA<Rejected>()),
      );
      expect((await d.query('sales')).length, 3);
      await store.voidSale(results[0]);
      await store.voidSale(results[0]);
      expect((await d.query('products')).single['stock'], 1);
      final client = Lan()
        ..host = '127.0.0.1'
        ..key = host.key;
      await d.insert('lan_config', {
        'id': 1,
        'host': client.host,
        'secret': client.key,
      });
      final recovered = {...m, 'token': randomCode()};
      final committed = await send(recovered);
      client.pending = recovered;
      expect(await client.resume(), committed);
      expect(client.pending, isNull);
      await store.voidSale(committed);
      await d.delete('lan_config');
      final backup = await host.backup();
      final local = Lan();
      await expectLater(local.restore(backup), throwsStateError);
      await store.wipeAllData();
      await local.restore(backup);
      expect((await d.query('sales')).length, 4);
      expect((await d.query('sale_items')).length, 3);
      expect(await send(m), results[0]);
      expect(
        (await send({
          'op': 'report',
          'start': 0,
          'end': DateTime.now().millisecondsSinceEpoch + 5000,
        }))[0].length,
        4,
      );
    } finally {
      await host.server?.close();
      await d.close();
      await dir.delete(recursive: true);
    }
  });
}
