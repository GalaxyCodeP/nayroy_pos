import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'csv_utils.dart';
import 'database.dart';
import 'dialogs.dart';
import 'models.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _search = TextEditingController();
  List<Product> _items = [];
  List<ProductCategory> _categories = [];
  bool _importing = false;
  bool _exporting = false;
  bool get _busy => _importing || _exporting;
  Map<int, String> get _categoryNames => {for (final c in _categories) c.id!: c.name};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final results = await Future.wait<Object>([
      AppDatabase.instance.searchProducts(_search.text, limit: 2000),
      AppDatabase.instance.categories(),
    ]);
    if (mounted) {
      setState(() {
        _items = results[0] as List<Product>;
        _categories = results[1] as List<ProductCategory>;
      });
    }
  }

  Future<void> _edit([Product? p]) async {
    await showProductDialog(context, product: p);
    _load();
  }

  // CSV parser that supports quoted fields, commas inside quotes, and escaped quotes.
  List<List<String>> _parseCsv(String source) => parseCsv(source);

  Future<void> _deleteAll() async {
    if (_importing) return;
    final total = (await AppDatabase.instance.searchProducts('', limit: 1000000)).length;
    if (!mounted) return;
    if (total == 0) {
      _message('ยังไม่มีสินค้าให้ลบ');
      return;
    }
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => AlertDialog(
        title: const Text('ลบสินค้าทั้งหมด?'),
        content: SizedBox(width: 400, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('สินค้าทั้งหมด $total รายการจะถูกลบถาวร และไม่สามารถกู้คืนได้\n'
              'ประวัติการขายและหมวดหมู่จะยังอยู่\n\nพิมพ์คำว่า "ลบ" เพื่อยืนยัน'),
          TextField(controller: confirm, autofocus: true, onChanged: (_) => setS(() {})),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: confirm.text.trim() == 'ลบ' ? () => Navigator.pop(ctx, true) : null,
            child: const Text('ลบทั้งหมด'),
          ),
        ],
      )),
    );
    if (ok != true) return;
    final deleted = await AppDatabase.instance.deleteAllProducts();
    await _load();
    _message('ลบสินค้าแล้ว $deleted รายการ');
  }

  String _cleanMoney(String value) =>
      value.replaceAll('฿', '').replaceAll('THB', '').replaceAll(' ', '').trim();

  Future<void> _importCsv() async {
    if (_importing) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        dialogTitle: 'เลือกไฟล์ CSV สินค้า',
      );
      if (!mounted || files.isEmpty) return;
      final file = files.single;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      var source = utf8.decode(bytes, allowMalformed: true);
      source = source.replaceFirst('\uFEFF', '');
      final rows = _parseCsv(source);
      if (rows.length < 2) {
        _message('ไฟล์ต้องมีแถวหัวตารางและรายการสินค้าอย่างน้อย 1 รายการ', error: true);
        return;
      }

      String normalizeHeader(String value) => value
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
          .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
          .replaceAll(RegExp(r'\s+'), '');
      final headers = rows.first.map(normalizeHeader).toList();
      int col(String name) => headers.indexOf(normalizeHeader(name));
      // Only Name is required. Other columns may be omitted or left blank;
      // missing values are imported as unresolved values for staff to complete later.
      const required = ['name'];
      final missing = required.where((h) => col(h) < 0).toList();
      if (missing.isNotEmpty) {
        _message('ไม่พบคอลัมน์: ${missing.join(', ')}\nไฟล์ CSV ต้องมีคอลัมน์ Name อย่างน้อย 1 คอลัมน์', error: true);
        return;
      }

      final dataRows = rows.skip(1).where((r) => r.any((v) => v.trim().isNotEmpty)).toList();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('นำเข้าสินค้าจาก CSV'),
          content: Text('ไฟล์: ${file.name}\nพบรายการสินค้า ${dataRows.length} แถว\n\nต้องมีคอลัมน์ Name ส่วน Category, Cost, Barcode และ Price เป็นข้อมูลเสริม จะเว้นว่างหรือไม่มีคอลัมน์ก็ได้\n\nสินค้าที่ข้อมูลไม่ครบจะยังถูกนำเข้า โดยแสดงข้อมูลที่ต้องเติมเป็นสีแดงเพื่อให้แก้ไขภายหลังได้ และบาร์โค้ดที่มีอยู่จะอัปเดตสินค้าเดิม'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('นำเข้า')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      setState(() => _importing = true);
      var added = 0;
      var updated = 0;
      var skipped = 0;
      final errors = <String>[];
      final db = AppDatabase.instance;
      var categories = await db.categories();
      final categoryIds = <String, int>{
        for (final c in categories) c.name.trim().toLowerCase(): c.id!,
      };
      final products = await db.searchProducts('', limit: 100000);
      final barcodeProducts = <String, Product>{
        for (final p in products.where((p) => p.barcode.trim().isNotEmpty))
          p.barcode.trim(): p,
      };

      for (var i = 0; i < dataRows.length; i++) {
        final row = dataRows[i];
        String value(String key) {
          final index = col(key);
          return index >= 0 && index < row.length ? row[index].trim() : '';
        }
        final name = value('name');
        final categoryName = value('category');
        final barcode = value('barcode');
        final priceText = _cleanMoney(value('price'));
        final costText = _cleanMoney(value('cost'));
        final parsedPrice = double.tryParse(priceText.replaceAll(',', ''));
        final priceIsValid = parsedPrice != null && parsedPrice > 0;
        final price = priceIsValid ? parseMoney(priceText) : 0;
        final parsedCost = double.tryParse(costText.replaceAll(',', ''));
        final cost = parsedCost != null && parsedCost >= 0 ? parseMoney(costText) : 0;
        if (name.isEmpty) {
          skipped++;
          if (errors.length < 8) errors.add('แถว ${i + 2}: ไม่มีชื่อสินค้า');
          continue;
        }
        try {
          // Keep invalid/missing categories unresolved so staff can fix them later.
          final categoryId = categoryName.isEmpty
              ? null
              : categoryIds[categoryName.toLowerCase()];
          final existing = barcode.isEmpty ? null : barcodeProducts[barcode];
          final product = Product(
            id: existing?.id,
            name: name,
            categoryId: categoryId,
            cost: cost,
            barcode: barcode,
            price: price,
            availableForSale: existing?.availableForSale ?? true,
          );
          final id = await db.saveProduct(product);
          final saved = Product(
            id: id,
            name: name,
            categoryId: categoryId,
            cost: cost,
            barcode: barcode,
            price: price,
            availableForSale: product.availableForSale,
          );
          if (categoryId == null && errors.length < 8) {
            errors.add('แถว ${i + 2}: ยังไม่ระบุประเภทสินค้า "$name"');
          }
          if (!priceIsValid && errors.length < 8) {
            errors.add('แถว ${i + 2}: ยังไม่กำหนดราคาขาย "$name"');
          }
          if (existing == null) {
            added++;
          } else {
            updated++;
          }
          if (barcode.isNotEmpty) barcodeProducts[barcode] = saved;
        } catch (e) {
          skipped++;
          if (errors.length < 8) errors.add('แถว ${i + 2}: ${e.toString().replaceFirst('Exception: ', '')}');
        }
      }
      categories = await db.categories();
      if (mounted) {
        setState(() {
          _categories = categories;
          _importing = false;
        });
      }
      await _load();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('นำเข้าสินค้าเสร็จแล้ว'),
          content: SingleChildScrollView(child: Text(
            'เพิ่มใหม่: $added รายการ\nอัปเดตจากบาร์โค้ดเดิม: $updated รายการ\nข้าม: $skipped รายการ'
            '${errors.isEmpty ? '' : '\n\nตัวอย่างปัญหา:\n${errors.join('\n')}'}',
          )),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('ตกลง'))],
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _importing = false);
        _message('นำเข้าไม่สำเร็จ: $e', error: true);
      }
    }
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red.shade700 : null,
    ));
  }

  Future<void> _exportCsv() async {
    if (_busy) return;
    setState(() => _exporting = true);
    try {
      final results = await Future.wait<Object>([
        AppDatabase.instance.searchProducts('', limit: 100000),
        AppDatabase.instance.categories(),
      ]);
      final products = results[0] as List<Product>;
      final categories = results[1] as List<ProductCategory>;
      if (!mounted) return;
      if (products.isEmpty) {
        _message('ยังไม่มีสินค้าให้ส่งออก');
        return;
      }
      final catNames = {for (final c in categories) c.id!: c.name};
      final rows = <List<String>>[
        ['Name', 'Category', 'Barcode', 'Price', 'Cost'],
        for (final p in products)
          [
            p.name,
            p.categoryId != null ? (catNames[p.categoryId] ?? '') : '',
            p.barcode,
            p.price > 0 ? (p.price / 100).toStringAsFixed(2) : '',
            p.cost > 0 ? (p.cost / 100).toStringAsFixed(2) : '',
          ],
      ];
      final csv = '\uFEFF${encodeCsv(rows)}';
      final bytes = Uint8List.fromList(utf8.encode(csv));
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'ส่งออกไฟล์ CSV สินค้า',
        fileName: 'nayroy_products.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: bytes,
      );
      if (!mounted || savedPath == null) return;
      _message('ส่งออกสินค้า ${products.length} รายการเรียบร้อย');
    } catch (e) {
      if (mounted) _message('ส่งออกไม่สำเร็จ: $e', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('สินค้า'),
      actions: [
        TextButton.icon(
          onPressed: _busy ? null : _exportCsv,
          icon: _exporting
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.file_download_outlined),
          label: Text(_exporting ? 'กำลังส่งออก...' : 'ส่งออก CSV'),
        ),
        TextButton.icon(
          onPressed: _busy ? null : _importCsv,
          icon: _importing
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.file_upload_outlined),
          label: Text(_importing ? 'กำลังนำเข้า...' : 'นำเข้า CSV'),
        ),
        TextButton.icon(
          onPressed: _busy ? null : _deleteAll,
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          icon: const Icon(Icons.delete_sweep_outlined),
          label: const Text('ลบสินค้าทั้งหมด'),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Center(child: Text('${_items.length} รายการ'))),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _busy ? null : () => _edit(),
      icon: const Icon(Icons.add),
      label: const Text('เพิ่มสินค้า'),
    ),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _search,
        decoration: const InputDecoration(
          hintText: 'ค้นหาชื่อ / บาร์โค้ด',
          prefixIcon: Icon(Icons.search),
          border: OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: (_) => _load(),
      )),
      Expanded(child: _items.isEmpty
        ? const Center(child: Text('ไม่พบสินค้า'))
        : ListView.separated(
            padding: const EdgeInsets.only(bottom: 88),
            itemCount: _items.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final p = _items[i];
              final hasCategory = _categoryNames.containsKey(p.categoryId);
              final category = hasCategory ? _categoryNames[p.categoryId]! : 'ยังไม่ระบุประเภท';
              final hasPrice = p.price > 0;
              return ListTile(
                leading: Icon(
                  p.availableForSale ? Icons.check_circle_outline : Icons.remove_circle_outline,
                  color: p.availableForSale ? Colors.green : Colors.grey,
                ),
                title: Text(p.name),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.barcode.isEmpty ? 'ยังไม่ระบุบาร์โค้ด' : p.barcode,
                      style: TextStyle(
                        color: p.barcode.isEmpty ? Colors.red.shade700 : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: p.barcode.isEmpty ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    Wrap(spacing: 8, runSpacing: 2, children: [
                      Text(category, style: TextStyle(
                        color: hasCategory ? Theme.of(context).colorScheme.onSurfaceVariant : Colors.red.shade700,
                        fontWeight: hasCategory ? FontWeight.normal : FontWeight.w600,
                      )),
                      Text(
                        p.availableForSale ? 'Available for sale' : 'ปิดการขาย',
                        style: TextStyle(color: p.availableForSale ? Colors.green.shade700 : Colors.grey),
                      ),
                    ]),
                  ],
                ),
                trailing: Text(
                  hasPrice ? '${money(p.price)} ฿' : 'ยังไม่กำหนด',
                  style: TextStyle(
                    fontSize: hasPrice ? 18 : 14,
                    fontWeight: FontWeight.bold,
                    color: hasPrice ? Theme.of(context).colorScheme.onSurface : Colors.red.shade700,
                  ),
                ),
                onTap: () => _edit(p),
              );
            },
          ),
      ),
    ]),
  );
}
