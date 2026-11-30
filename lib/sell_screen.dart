import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'database.dart';
import 'dialogs.dart';
import 'models.dart';
import 'pos_state.dart';
import 'printer_service.dart';
import 'settings_service.dart';

const _posGreen = Color(0xFF4CAF50);

class SellScreen extends StatefulWidget {
  const SellScreen({super.key});

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final _search = TextEditingController();
  List<Product> _products = [];
  List<ProductCategory> _categories = [];
  int? _selectedCategoryId;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait<Object>([
      AppDatabase.instance.searchProducts(_search.text),
      AppDatabase.instance.categories(),
    ]);
    final products = results[0] as List<Product>;
    final categories = results[1] as List<ProductCategory>;
    final list = products.where((p) => p.availableForSale &&
      (_selectedCategoryId == null || p.categoryId == _selectedCategoryId)).toList();
    if (mounted) setState(() { _products = list; _categories = categories; });
  }

  Future<void> _onScan(String code) async {
    final cleanCode = normalizeBarcode(code.trim());
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _search.clear();
    final p = await AppDatabase.instance.findByBarcode(cleanCode);
    if (!mounted) return;
    if (p != null) {
      _addToCart(p);
      _load();
      return;
    }
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ไม่พบสินค้านี้'),
        content: Text('บาร์โค้ด $cleanCode ยังไม่มีในระบบ\nต้องการเพิ่มสินค้าใหม่ไหม?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('ไม่')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('เพิ่มสินค้า')),
        ],
      ),
    );
    if (add == true && mounted) {
      final saved = await showProductDialog(context, barcode: cleanCode);
      if (saved != null && saved.id != -1) _addToCart(saved);
    }
    _load();
  }

  void _addToCart(Product product) {
    final pos = context.read<PosState>();
    if (!pos.add(product)) {
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
        SnackBar(content: Text('สินค้า "${product.name}" ปิดการขายอยู่'), backgroundColor: Colors.red[700]));
    }
  }

  /// พิมพ์บาร์โค้ดเอง (เช่น ตอนทดสอบบนคอมที่ไม่มีเครื่องสแกน)
  Future<void> _askBarcode() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ใส่บาร์โค้ด'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
              prefixIcon: Icon(Icons.qr_code_scanner),
              hintText: 'พิมพ์หรือยิงบาร์โค้ด'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text), child: const Text('ตกลง')),
        ],
      ),
    );
    if (code != null && code.trim().isNotEmpty) _onScan(code.trim());
  }

  void _setCartQty(PosState pos, int index, int qty) {
    if (pos.setQty(index, qty)) return;
    if (!mounted || index < 0 || index >= pos.items.length) return;
    final item = pos.items[index];
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
      SnackBar(content: Text('ไม่สามารถเปลี่ยนจำนวนสินค้า "${item.product.name}" ได้'), backgroundColor: Colors.red[700]));
  }

  Future<void> _checkout() async {
    final pos = context.read<PosState>();
    final settings = context.read<SettingsService>();
    final printer = context.read<PrinterService>();
    final messenger = ScaffoldMessenger.of(context);
    if (pos.items.isEmpty) return;

    final res = await showPayDialog(context,
        total: pos.total, promptPayId: settings.promptPayId);
    if (res == null) return;

    // แสดงหน้าต่างเงินทอน ค้างไว้จนกว่าผู้ใช้จะกดปิดเอง (เฉพาะเงินสด)
    // และเปิดลิ้นชักพร้อมกันเลย เพื่อให้ทอนเงินได้ทันที
    if (res.method == 'cash') {
      if (!mounted) return;
      final kick = settings.openDrawerOnCash;
      if (kick && settings.printerType != PrinterType.none) {
        unawaited(printer.openDrawer().catchError((_) {}));
      }
      await showChangeDialog(context,
          received: res.received, change: res.change, total: pos.total);
      if (!mounted) return;
    }

    final items = pos.items
        .map((c) => SaleItem(
            productId: c.product.id,
            barcode: c.product.barcode,
            name: c.product.name,
            price: c.product.price,
            cost: c.product.cost,
            qty: c.qty))
        .toList();
    final draft = Sale(
        createdAt: DateTime.now(),
        subtotal: pos.subtotal,
        discount: pos.discount,
        total: pos.total,
        received: res.received,
        change: res.change,
        method: res.method);
    late final int id;
    try {
      id = await AppDatabase.instance.createSale(draft, items);
    } on StateError catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: Colors.red[700],
        duration: const Duration(seconds: 5),
      ));
      await _load();
      return;
    }
    final saved = Sale(
        id: id,
        createdAt: draft.createdAt,
        subtotal: draft.subtotal,
        discount: draft.discount,
        total: draft.total,
        received: draft.received,
        change: draft.change,
        method: draft.method);
    pos.clear();
    _load();

    // ลิ้นชักเงินสด: เปิดแล้วตอน showChangeDialog ด้านบน จึงไม่ต้องเปิดซ้ำที่นี่
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
        content: Text(res.method == 'cash'
            ? 'บันทึกบิล #${saved.receiptNo} — เงินทอน ${money(res.change, always2: true)} บาท'
            : 'บันทึกบิล #${saved.receiptNo} เรียบร้อย')));

    if (settings.printerType != PrinterType.none) {
      // เงินสด: เปิดลิ้นชักก่อนหน้านี้แล้ว ส่ง openDrawer: false เพื่อไม่เปิดซ้ำ
      // โอน/พร้อมเพย์: ไม่เปิดลิ้นชัก
      final job = settings.autoPrint
          ? printer.printReceipt(saved, items, openDrawer: false)
          : Future<void>.value();
      unawaited(job.catchError((Object e) {
        messenger.showSnackBar(SnackBar(
            content: Text('พิมพ์ไม่สำเร็จ: $e (บิลถูกบันทึกแล้ว พิมพ์ซ้ำได้ที่หน้า ประวัติ)'),
            backgroundColor: Colors.red[700],
            duration: const Duration(seconds: 6)));
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScannerListener(
      onScan: _onScan,
      child: Row(children: [
        Expanded(child: _productPane()),
        const VerticalDivider(width: 1),
        SizedBox(width: 380, child: _cartPane()),
      ]),
    );
  }

  // ---------- ฝั่งซ้าย: รายการสินค้า ----------

  Widget _productPane() {
    return Column(children: [
      _header(),
      Expanded(
        child: _products.isEmpty
            ? Center(
                child: Text(
                    'ไม่มีสินค้าที่เปิดขายในหมวดนี้\nเพิ่มหรือเปิดขายสินค้าได้ที่เมนู "สินค้า"',
                    textAlign: TextAlign.center))
            : ListView.separated(
                itemCount: _products.length,
                separatorBuilder: (_, _) => const Divider(height: 1, indent: 84),
                itemBuilder: (_, i) => _tile(_products[i]),
              ),
      ),
    ]);
  }

  Widget _header() {
    const white = Colors.white;
    return Material(
      color: _posGreen,
      elevation: 3,
      child: SizedBox(
        height: 60,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _searching
              ? Row(children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: white),
                    onPressed: () {
                      setState(() => _searching = false);
                      _search.clear();
                      _load();
                    },
                  ),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      cursorColor: white,
                      style: const TextStyle(color: white, fontSize: 18),
                      decoration: const InputDecoration(
                        hintText: 'ค้นหาชื่อสินค้า',
                        hintStyle: TextStyle(color: Colors.white70),
                        border: InputBorder.none,
                      ),
                      onChanged: (_) => _load(),
                    ),
                  ),
                  if (_search.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear, color: white),
                      onPressed: () {
                        _search.clear();
                        _load();
                      },
                    ),
                ])
              : Row(children: [
                  IconButton(
                    tooltip: 'ค้นหา',
                    icon: const Icon(Icons.search, color: white, size: 28),
                    onPressed: () => setState(() => _searching = true),
                  ),
                  IconButton(
                    tooltip: 'ใส่บาร์โค้ด',
                    icon: const Icon(Icons.qr_code_scanner, color: white, size: 28),
                    onPressed: _askBarcode,
                  ),
                  IconButton(
                    tooltip: 'ราคาอิสระ',
                    icon: const Icon(Icons.edit_note, color: white, size: 30),
                    onPressed: () async {
                      final pos = context.read<PosState>();
                      final p = await askCustomItem(context);
                      if (p != null) pos.add(p);
                    },
                  ),
                  const Spacer(),
                  DropdownButton<int?>(
                    value: _selectedCategoryId,
                    dropdownColor: _posGreen,
                    underline: const SizedBox.shrink(),
                    iconEnabledColor: white,
                    style: const TextStyle(color: white, fontSize: 18, fontWeight: FontWeight.w500),
                    hint: const Text('หมวดหมู่สินค้า', style: TextStyle(color: white)),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('ทุกหมวดหมู่', style: TextStyle(color: white))),
                      for (final c in _categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.name, style: const TextStyle(color: white))),
                    ],
                    onChanged: (v) { setState(() => _selectedCategoryId = v); _load(); },
                  ),
                ]),
        ),
      ),
    );
  }

  String _initial(String name) {
    const skip = 'เแโใไ';
    final r = name.trim().runes.where((c) => !skip.runes.contains(c));
    return r.isEmpty ? '?' : String.fromCharCode(r.first);
  }

  Widget _tile(Product p) {
    final avatarColor =
        HSLColor.fromAHSL(1, (p.name.hashCode.abs() % 360).toDouble(), 0.45, 0.45)
            .toColor();

    return InkWell(
      onTap: () => _addToCart(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(children: [
          Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(
              radius: 25,
              backgroundColor: avatarColor,
              child: Text(_initial(p.name),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
            ),

          ]),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 2),
              Text(_categories.where((c) => c.id == p.categoryId).map((c) => c.name).firstOrNull ?? 'ไม่ระบุหมวดหมู่',
                  style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)), 
            ]),
          ),
          Text('฿${money(p.price, always2: true)}',
              style: const TextStyle(fontSize: 19)),
        ]),
      ),
    );
  }

  // ---------- ฝั่งขวา: ตะกร้า ----------

  Widget _cartPane() {
    final pos = context.watch<PosState>();
    final cs = Theme.of(context).colorScheme;
    return Container(
      color: cs.surfaceContainerLowest,
      child: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(children: [
            Text('ตะกร้า (${pos.count})',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const Spacer(),
            TextButton.icon(
              onPressed: pos.items.isEmpty ? null : pos.clear,
              icon: const Icon(Icons.delete_sweep),
              label: const Text('ล้าง'),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: pos.items.isEmpty
              ? const Center(child: Text('สแกนหรือแตะสินค้าเพื่อเริ่มขาย'))
              : ListView.separated(
                  itemCount: pos.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final it = pos.items[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(children: [
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(it.product.name,
                                    maxLines: 2, overflow: TextOverflow.ellipsis),
                                Text('${money(it.product.price)} บาท',
                                    style: TextStyle(
                                        fontSize: 12, color: cs.onSurfaceVariant)),
                              ]),
                        ),
                        IconButton(
                            onPressed: () => _setCartQty(pos, i, it.qty - 1),
                            icon: const Icon(Icons.remove_circle_outline)),
                        InkWell(
                          onTap: () async {
                            final q = await askInt(context, 'จำนวน', it.qty);
                            if (q != null) _setCartQty(pos, i, q);
                          },
                          child: SizedBox(
                              width: 32,
                              child: Text('${it.qty}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 18, fontWeight: FontWeight.bold))),
                        ),
                        IconButton(
                            onPressed: () => _setCartQty(pos, i, it.qty + 1),
                            icon: const Icon(Icons.add_circle_outline)),
                        SizedBox(
                            width: 64,
                            child: Text(money(it.total),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontWeight: FontWeight.w600))),
                      ]),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (pos.discount > 0 || pos.items.isNotEmpty)
              Row(children: [
                const Text('ส่วนลด'),
                const Spacer(),
                TextButton(
                  onPressed: pos.items.isEmpty
                      ? null
                      : () async {
                          final v = await askMoney(context, 'ส่วนลดทั้งบิล',
                              initial: pos.discount);
                          if (v != null) pos.setDiscount(v);
                        },
                  child: Text(pos.discount > 0
                      ? '-${money(pos.discount)} บาท'
                      : 'ใส่ส่วนลด'),
                ),
              ]),
            Row(children: [
              const Text('รวมทั้งสิ้น', style: TextStyle(fontSize: 18)),
              const Spacer(),
              Text(money(pos.total, always2: true),
                  style: TextStyle(
                      fontSize: 34, fontWeight: FontWeight.bold, color: cs.primary)),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 64,
              child: FilledButton.icon(
                onPressed: pos.items.isEmpty ? null : _checkout,
                icon: const Icon(Icons.payments, size: 28),
                label: const Text('ชำระเงิน', style: TextStyle(fontSize: 22)),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
