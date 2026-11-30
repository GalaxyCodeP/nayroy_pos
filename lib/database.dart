import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// ฐานข้อมูลในเครื่อง (SQLite) — ทำงานออฟไลน์ 100%
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get db async => _db ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'nayroy_pos.db');
    return openDatabase(
      path,
      version: 3,
      onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
      onCreate: (d, v) async {
        await d.execute(
            'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE)');
        await d.execute('''
          CREATE TABLE products(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            barcode TEXT NOT NULL DEFAULT '',
            name TEXT NOT NULL,
            price INTEGER NOT NULL,
            cost INTEGER NOT NULL DEFAULT 0,
            stock INTEGER NOT NULL DEFAULT 0,
            category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
            available_for_sale INTEGER NOT NULL DEFAULT 1
          )''');
        await d.execute(
            "CREATE UNIQUE INDEX idx_products_barcode ON products(barcode) WHERE barcode <> ''");
        await d.execute('''
          CREATE TABLE sales(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at INTEGER NOT NULL,
            subtotal INTEGER NOT NULL,
            discount INTEGER NOT NULL,
            total INTEGER NOT NULL,
            received INTEGER NOT NULL,
            change_amt INTEGER NOT NULL,
            method TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'paid'
          )''');
        await d.execute('CREATE INDEX idx_sales_created ON sales(created_at)');
        await d.execute('''
          CREATE TABLE sale_items(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sale_id INTEGER NOT NULL,
            product_id INTEGER,
            barcode TEXT NOT NULL DEFAULT '',
            name TEXT NOT NULL,
            price INTEGER NOT NULL,
            cost INTEGER NOT NULL DEFAULT 0,
            qty INTEGER NOT NULL,
            FOREIGN KEY(sale_id) REFERENCES sales(id) ON DELETE CASCADE
          )''');
        await d.execute('CREATE INDEX idx_items_sale ON sale_items(sale_id)');
      },
      onUpgrade: (d, oldV, newV) async => _ensureSchema(d),
      onOpen: (d) async => _ensureSchema(d),
    );
  }

  /// เติมตาราง/คอลัมน์ที่ขาดอยู่ (ปลอดภัยที่จะรันซ้ำ)
  Future<void> _ensureSchema(Database d) async {
    await d.execute(
        'CREATE TABLE IF NOT EXISTS categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE)');
    await d.execute('''
      CREATE TABLE IF NOT EXISTS products(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL,
        price INTEGER NOT NULL,
        cost INTEGER NOT NULL DEFAULT 0,
        stock INTEGER NOT NULL DEFAULT 0,
        category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
        available_for_sale INTEGER NOT NULL DEFAULT 1
      )''');
    final cols = (await d.rawQuery('PRAGMA table_info(products)'))
        .map((r) => r['name'] as String)
        .toSet();
    if (!cols.contains('category_id')) {
      await d.execute(
          'ALTER TABLE products ADD COLUMN category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL');
    }
    if (!cols.contains('available_for_sale')) {
      await d.execute(
          'ALTER TABLE products ADD COLUMN available_for_sale INTEGER NOT NULL DEFAULT 1');
    }
    await d.execute('''
      CREATE TABLE IF NOT EXISTS sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at INTEGER NOT NULL,
        subtotal INTEGER NOT NULL,
        discount INTEGER NOT NULL,
        total INTEGER NOT NULL,
        received INTEGER NOT NULL,
        change_amt INTEGER NOT NULL,
        method TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'paid'
      )''');
    await d.execute('''
      CREATE TABLE IF NOT EXISTS sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        product_id INTEGER,
        barcode TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL,
        price INTEGER NOT NULL,
        cost INTEGER NOT NULL DEFAULT 0,
        qty INTEGER NOT NULL,
        FOREIGN KEY(sale_id) REFERENCES sales(id) ON DELETE CASCADE
      )''');
  }

  // ---------- หมวดหมู่ ----------

  Future<List<ProductCategory>> categories() async {
    final d = await db;
    final rows = await d.query('categories', orderBy: 'name COLLATE NOCASE');
    return rows.map(ProductCategory.fromMap).toList();
  }

  /// throw ถ้าชื่อซ้ำ
  Future<int> saveCategory(ProductCategory c) async {
    final d = await db;
    if (c.id == null) return d.insert('categories', {'name': c.name});
    await d.update('categories', {'name': c.name},
        where: 'id = ?', whereArgs: [c.id]);
    return c.id!;
  }

  Future<void> deleteCategory(int id) async {
    final d = await db;
    await d.transaction((tx) async {
      await tx.update('products', {'category_id': null},
          where: 'category_id = ?', whereArgs: [id]);
      await tx.delete('categories', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---------- สินค้า ----------

  Future<List<Product>> searchProducts(String q, {int limit = 200}) async {
    final d = await db;
    final text = q.trim();
    final rows = text.isEmpty
        ? await d.query('products', orderBy: 'name COLLATE NOCASE', limit: limit)
        : await d.query(
            'products',
            where: 'name LIKE ? OR barcode LIKE ?',
            whereArgs: ['%$text%', '%$text%'],
            orderBy: 'name COLLATE NOCASE',
            limit: limit,
          );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> findByBarcode(String barcode) async {
    final clean = normalizeBarcode(barcode.trim());
    final d = await db;
    final rows = await d.query('products',
        where: 'barcode = ?', whereArgs: [clean], limit: 1);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// คืนค่า id ของสินค้า; throw ถ้าบาร์โค้ดซ้ำ
  Future<int> saveProduct(Product pr) async {
    final cleanBarcode = normalizeBarcode(pr.barcode.trim());
    final normalizedPr = pr.barcode != cleanBarcode
        ? Product(
            id: pr.id,
            barcode: cleanBarcode,
            name: pr.name,
            price: pr.price,
            cost: pr.cost,
            categoryId: pr.categoryId,
            availableForSale: pr.availableForSale,
          )
        : pr;
    final d = await db;
    if (normalizedPr.id == null) return d.insert('products', normalizedPr.toMap());
    await d.update('products', normalizedPr.toMap(),
        where: 'id = ?', whereArgs: [normalizedPr.id]);
    return normalizedPr.id!;
  }

  Future<void> deleteProduct(int id) async {
    final d = await db;
    await d.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  /// ลบสินค้าทั้งหมด (ประวัติการขายยังอยู่ เพราะ sale_items เก็บชื่อ/ราคาไว้เอง)
  Future<int> deleteAllProducts() async {
    final d = await db;
    return d.delete('products');
  }

  /// เพิ่มหมวดหมู่หลายรายการ ข้ามชื่อที่มีอยู่แล้ว (ไม่สนตัวพิมพ์เล็ก/ใหญ่)
  /// คืนค่าจำนวนที่เพิ่มใหม่
  Future<int> insertCategories(Iterable<String> names) async {
    final d = await db;
    var added = 0;
    await d.transaction((tx) async {
      final existing = (await tx.query('categories', columns: ['name']))
          .map((r) => (r['name'] as String).trim().toLowerCase())
          .toSet();
      for (final name in names) {
        if (!existing.add(name.trim().toLowerCase())) continue;
        await tx.insert('categories', {'name': name.trim()});
        added++;
      }
    });
    return added;
  }

  /// คืนค่าโรงงาน: ลบข้อมูลทั้งหมด (สินค้า หมวดหมู่ ประวัติการขาย) และรีเซ็ตเลขลำดับ
  Future<void> wipeAllData() async {
    final d = await db;
    await d.transaction((tx) async {
      await tx.delete('sale_items');
      await tx.delete('sales');
      await tx.delete('products');
      await tx.delete('categories');
      final seq = await tx.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='sqlite_sequence'");
      if (seq.isNotEmpty) await tx.delete('sqlite_sequence');
    });
  }

  // ---------- การขาย ----------

  Future<int> createSale(Sale sale, List<SaleItem> items) async {
    final d = await db;
    return d.transaction((tx) async {
      final id = await tx.insert('sales', {
        'created_at': sale.createdAt.millisecondsSinceEpoch,
        'subtotal': sale.subtotal,
        'discount': sale.discount,
        'total': sale.total,
        'received': sale.received,
        'change_amt': sale.change,
        'method': sale.method,
        'status': 'paid',
      });
      for (final it in items) {
        await tx.insert('sale_items', it.toMap(id));
      }
      return id;
    });
  }

  Future<void> voidSale(int saleId) async {
    final d = await db;
    await d.update('sales', {'status': 'void'},
        where: 'id = ?', whereArgs: [saleId]);
  }

  Future<List<Sale>> salesOfDay(DateTime day) async {
    final d = await db;
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final rows = await d.query('sales',
        where: 'created_at >= ? AND created_at < ?',
        whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
        orderBy: 'id DESC');
    return rows.map(Sale.fromMap).toList();
  }

  Future<List<SaleItem>> itemsOfSale(int saleId) async {
    final d = await db;
    final rows = await d
        .query('sale_items', where: 'sale_id = ?', whereArgs: [saleId], orderBy: 'id');
    return rows.map(SaleItem.fromMap).toList();
  }

  Future<DaySummary> summaryOfDay(DateTime day) async {
    final d = await db;
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    final r = await d.rawQuery('''
      SELECT
        COUNT(*) AS c,
        IFNULL(SUM(total), 0) AS t,
        IFNULL(SUM(total - (SELECT IFNULL(SUM(cost * qty), 0)
                            FROM sale_items WHERE sale_id = s.id)), 0) AS p,
        IFNULL(SUM(CASE WHEN method = 'cash' THEN total ELSE 0 END), 0) AS cash,
        IFNULL(SUM(CASE WHEN method <> 'cash' THEN total ELSE 0 END), 0) AS tr
      FROM sales s
      WHERE status = 'paid' AND created_at >= ? AND created_at < ?
    ''', [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch]);
    final m = r.first;
    return DaySummary(m['c'] as int, m['t'] as int, m['p'] as int,
        m['cash'] as int, m['tr'] as int);
  }
}
