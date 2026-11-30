import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:nayroy_pos/database.dart';
import 'package:nayroy_pos/models.dart';
import 'package:nayroy_pos/pos_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'sale totals, SQLite persistence, history and void remain intact',
    () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final directory = await Directory.systemTemp.createTemp(
        'nayroy-pos-test-',
      );
      await databaseFactory.setDatabasesPath(directory.path);
      final db = AppDatabase.instance;
      try {
        final productId = await db.saveProduct(
          const Product(name: 'นมสด', price: 4500),
        );
        final product = (await db.searchProducts('นมสด')).single;
        expect(product.id, productId);
        final cart = PosState();
        cart.add(product, qty: 2);
        cart.setDiscount(500);
        expect(cart.subtotal, 9000);
        expect(cart.total, 8500);
        final now = DateTime(2026, 10, 27, 12);
        final id = await db.createSale(
          Sale(
            createdAt: now,
            subtotal: cart.subtotal,
            discount: cart.discount,
            total: cart.total,
            received: 10000,
            change: 1500,
            method: 'cash',
          ),
          [
            SaleItem(
              productId: productId,
              name: product.name,
              price: product.price,
              qty: 2,
            ),
          ],
        );
        final saved = (await db.salesOfDay(now)).single;
        expect(saved.id, id);
        expect(saved.total, 8500);
        expect(saved.change, 1500);
        expect((await db.itemsOfSale(id)).single.total, 9000);
        expect((await db.summaryOfDay(now)).cash, 8500);
        await db.voidSale(id);
        expect((await db.summaryOfDay(now)).total, 0);
        cart.clear();
        expect(cart.total, 0);
        cart.dispose();
      } finally {
        await (await db.db).close();
        await directory.delete(recursive: true);
      }
    },
  );
}
