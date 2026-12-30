import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'database.dart';
import 'models.dart';
import 'promptpay.dart';

const _numKb = TextInputType.numberWithOptions(decimal: true);
final _numFmt = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];

/// ถามตัวเลขเงิน (บาท) คืนค่าเป็นสตางค์
Future<int?> askMoney(BuildContext context, String title,
    {int initial = 0, String suffix = 'บาท'}) {
  final c = TextEditingController(text: initial > 0 ? (initial / 100).toString() : '');
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: _numKb,
        inputFormatters: _numFmt,
        style: const TextStyle(fontSize: 24),
        decoration: InputDecoration(suffixText: suffix),
        onSubmitted: (_) => Navigator.pop(ctx, parseMoney(c.text)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, parseMoney(c.text)),
            child: const Text('ตกลง')),
      ],
    ),
  );
}

Future<int?> askInt(BuildContext context, String title, int initial) {
  final c = TextEditingController(text: '$initial');
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: const TextStyle(fontSize: 24),
        onSubmitted: (_) => Navigator.pop(ctx, int.tryParse(c.text) ?? 0),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0),
            child: const Text('ตกลง')),
      ],
    ),
  );
}

/// สินค้าไม่มีบาร์โค้ด / ราคาอิสระ
Future<Product?> askCustomItem(BuildContext context) {
  final name = TextEditingController(text: 'สินค้าทั่วไป');
  final price = TextEditingController();
  return showDialog<Product>(
    context: context,
    builder: (ctx) {
      void submit() {
        final p = parseMoney(price.text);
        if (p <= 0) return;
        Navigator.pop(
            ctx,
            Product(
                name: name.text.trim().isEmpty ? 'สินค้าทั่วไป' : name.text.trim(),
                price: p));
      }

      return AlertDialog(
        title: const Text('ราคาอิสระ'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'ชื่อรายการ')),
          TextField(
            controller: price,
            autofocus: true,
            keyboardType: _numKb,
            inputFormatters: _numFmt,
            style: const TextStyle(fontSize: 24),
            decoration: const InputDecoration(labelText: 'ราคา', suffixText: 'บาท'),
            onSubmitted: (_) => submit(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: submit, child: const Text('เพิ่มลงตะกร้า')),
        ],
      );
    },
  );
}

/// เพิ่ม/แก้ไขสินค้า (บันทึกลงฐานข้อมูลเลย) คืนค่าสินค้าที่บันทึกแล้ว
/// ถ้าลบ จะคืน Product ที่ id = -1
Future<Product?> showProductDialog(BuildContext context,
    {Product? product, String? barcode}) async {
  final categories = await AppDatabase.instance.categories();
  if (!context.mounted) return null;
  int? categoryId = categories.any((c) => c.id == product?.categoryId) ? product?.categoryId : null;
  bool availableForSale = product?.availableForSale ?? true;
  final bc = TextEditingController(text: product?.barcode ?? barcode ?? '');
  final name = TextEditingController(text: product?.name ?? '');
  final price = TextEditingController(
      text: product == null ? '' : (product.price / 100).toString());
  final cost = TextEditingController(
      text: product == null || product.cost == 0 ? '' : (product.cost / 100).toString());
  String? error;

  return showDialog<Product>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      Future<void> save() async {
        if (name.text.trim().isEmpty || parseMoney(price.text) <= 0 || categoryId == null) {
          setS(() => error = categoryId == null ? 'กรุณาเลือกหมวดหมู่สินค้า' : 'กรุณาใส่ชื่อและราคาขาย');
          return;
        }
        final pr = Product(
          id: product?.id,
          barcode: normalizeBarcode(bc.text.trim()),
          name: name.text.trim(),
          price: parseMoney(price.text),
          cost: parseMoney(cost.text),
          categoryId: categoryId,
          availableForSale: availableForSale,
        );
        try {
          final id = await AppDatabase.instance.saveProduct(pr);
          if (ctx.mounted) {
            Navigator.pop(
                ctx,
                Product(
                    id: id,
                    barcode: pr.barcode,
                    name: pr.name,
                    price: pr.price,
                    cost: pr.cost,
                    categoryId: pr.categoryId,
                    availableForSale: pr.availableForSale));
          }
        } catch (e) {
          setS(() => error = 'บันทึกสินค้าไม่สำเร็จ: $e');
        }
      }

      return AlertDialog(
        title: Text(product == null ? 'เพิ่มสินค้า' : 'แก้ไขสินค้า'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: bc,
                decoration: const InputDecoration(
                    labelText: 'บาร์โค้ด (ยิงสแกนเนอร์ใส่ช่องนี้ได้เลย)',
                    prefixIcon: Icon(Icons.qr_code_scanner)),
              ),
              TextField(
                  controller: name,
                  autofocus: barcode != null,
                  decoration: const InputDecoration(labelText: 'ชื่อสินค้า')),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: price,
                        keyboardType: _numKb,
                        inputFormatters: _numFmt,
                        decoration: const InputDecoration(
                            labelText: 'ราคาขาย', suffixText: 'บาท'))),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                        controller: cost,
                        keyboardType: _numKb,
                        inputFormatters: _numFmt,
                        decoration: const InputDecoration(
                            labelText: 'ต้นทุน', suffixText: 'บาท'))),
              ]),
              DropdownButtonFormField<int?>(
                initialValue: categoryId,
                decoration: const InputDecoration(labelText: 'หมวดหมู่', prefixIcon: Icon(Icons.category)),
                items: [
                  for (final c in categories) DropdownMenuItem<int?>(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setS(() => categoryId = v),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available for sale'),
                subtitle: const Text('อนุญาตให้สินค้านี้แสดงในหน้าขายและขายได้'),
                value: availableForSale,
                onChanged: (v) => setS(() => availableForSale = v ?? true),
                controlAffinity: ListTileControlAffinity.leading,
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error!, style: const TextStyle(color: Colors.red)),
                ),
            ]),
          ),
        ),
        actions: [
          if (product != null)
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (c2) => AlertDialog(
                    title: Text('ลบ "${product.name}" ?'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c2, false),
                          child: const Text('ไม่ลบ')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c2, true),
                          child: const Text('ลบ')),
                    ],
                  ),
                );
                if (ok == true) {
                  await AppDatabase.instance.deleteProduct(product.id!);
                  if (ctx.mounted) {
                    Navigator.pop(ctx, const Product(id: -1, name: '', price: 0));
                  }
                }
              },
              child: const Text('ลบ', style: TextStyle(color: Colors.red)),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: save, child: const Text('บันทึก')),
        ],
      );
    }),
  );
}

class PayResult {
  final String method; // cash | promptpay
  final int received;
  final int change;
  const PayResult(this.method, this.received, this.change);
}

Future<PayResult?> showPayDialog(BuildContext context,
    {required int total, required String promptPayId}) {
  return showDialog<PayResult>(
    context: context,
    builder: (ctx) => _PayDialog(total: total, promptPayId: promptPayId),
  );
}

class _PayDialog extends StatefulWidget {
  final int total;
  final String promptPayId;
  const _PayDialog({required this.total, required this.promptPayId});

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  String method = 'cash';
  final _recv = TextEditingController();

  int get received => parseMoney(_recv.text);
  int get change => received - widget.total;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final payload = promptPayPayload(widget.promptPayId, amountSatang: widget.total);
    final canConfirm = method == 'cash' ? received >= widget.total : true;

    return AlertDialog(
      title: Text('ยอดชำระ ${money(widget.total, always2: true)} บาท',
          style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'cash', label: Text('เงินสด'), icon: Icon(Icons.payments)),
                ButtonSegment(
                    value: 'promptpay',
                    label: Text('โอน/พร้อมเพย์'),
                    icon: Icon(Icons.qr_code_2)),
              ],
              selected: {method},
              onSelectionChanged: (s) => setState(() => method = s.first),
            ),
            const SizedBox(height: 16),
            if (method == 'cash') ...[
              TextField(
                controller: _recv,
                autofocus: true,
                keyboardType: _numKb,
                inputFormatters: _numFmt,
                style: const TextStyle(fontSize: 28),
                decoration: const InputDecoration(
                    labelText: 'รับเงินมา', suffixText: 'บาท'),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (canConfirm) _confirm();
                },
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                    label: const Text('พอดี'),
                    onPressed: () => setState(
                        () => _recv.text = (widget.total / 100).toString())),
                for (final v in [20, 50, 100, 500, 1000])
                  ActionChip(
                      label: Text('$v'),
                      onPressed: () => setState(() => _recv.text = '$v')),
              ]),
              const SizedBox(height: 16),
              Text(
                received >= widget.total
                    ? 'เงินทอน ${money(change, always2: true)} บาท'
                    : 'ยังขาดอีก ${money(widget.total - received, always2: true)} บาท',
                style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: received >= widget.total ? Colors.green[700] : Colors.red),
              ),
            ] else ...[
              if (payload != null)
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(8),
                  child: QrImageView(data: payload, size: 240),
                )
              else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'ยังไม่ได้ตั้งค่าเลขพร้อมเพย์ (ไปที่ ตั้งค่า)\nหรือรับโอนผ่านวิธีอื่นแล้วกดยืนยัน',
                      textAlign: TextAlign.center),
                ),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('ยกเลิก')),
        FilledButton.icon(
          onPressed: canConfirm ? _confirm : null,
          icon: const Icon(Icons.check),
          label: Text(method == 'cash' ? 'รับเงิน' : 'ได้รับเงินโอนแล้ว'),
        ),
      ],
    );
  }

  void _confirm() {
    if (method == 'cash') {
      Navigator.pop(context, PayResult('cash', received, change));
    } else {
      Navigator.pop(context, PayResult('promptpay', widget.total, 0));
    }
  }
}

/// แสดงผลการรับเงิน (เงินสด / พร้อมเพย์) — ค้างไว้จนกว่าผู้ใช้จะเลือกว่าจะพิมพ์ใบเสร็จหรือไม่
/// คืนค่า true หากผู้ใช้เลือกพิมพ์ใบเสร็จ, false หากเลือกไม่พิมพ์
Future<bool> showChangeDialog(
  BuildContext context, {
  required int received,
  required int change,
  required int total,
  String method = 'cash',
}) async {
  // ปิดแป้นพิมพ์เมื่อ dialog เปิด
  FocusManager.instance.primaryFocus?.unfocus();
  final isCash = method == 'cash';

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      // ขยาย insetPadding ให้ dialog ใหญ่ขึ้น ~20%
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(28, 24, 28, 0),
      contentPadding: const EdgeInsets.fromLTRB(28, 16, 28, 0),
      actionsPadding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
      title: const Row(children: [
        Icon(Icons.check_circle, color: Colors.green, size: 38),
        SizedBox(width: 12),
        Text('รับเงินสำเร็จ',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22)),
      ]),
      content: SizedBox(
        // กำหนดความกว้างสูงสุดให้ใหญ่ขึ้น ~20% จาก 440 → 528
        width: 528,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(),
            const SizedBox(height: 10),
            _moneyRow('ยอดชำระ', total, Colors.black87),
            const SizedBox(height: 14),
            if (isCash)
              _moneyRow('รับเงินมา', received, Colors.blueGrey)
            else
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('วิธีชำระ',
                      style: TextStyle(fontSize: 22, color: Colors.blueGrey)),
                  Text(
                    'พร้อมเพย์',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: Colors.blueGrey,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.green, width: 2.5),
              ),
              child: Column(children: [
                Text(
                  isCash ? 'เงินทอน' : 'รับชำระเรียบร้อย (พร้อมเพย์)',
                  style: const TextStyle(fontSize: 22, color: Colors.green),
                ),
                const SizedBox(height: 8),
                Text(
                  '${money(isCash ? change : total, always2: true)} บาท',
                  style: const TextStyle(
                    fontSize: 58,
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        SizedBox(
          width: 528,
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 19),
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                    side: BorderSide(color: Colors.grey.shade500, width: 1.5),
                    foregroundColor: Colors.grey.shade800,
                  ),
                  icon: const Icon(Icons.close, size: 28),
                  label: const Text('ไม่พิมพ์'),
                  onPressed: () => Navigator.pop(ctx, false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 19),
                    textStyle: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  icon: const Icon(Icons.print, size: 28),
                  label: const Text('พิมพ์ใบเสร็จ'),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// แสดงรายการสินค้าเมื่อยิงบาร์โค้ด/QR Code แล้วพบหลายรายการที่ซ้ำกัน
Future<Product?> showBarcodeProductPickerDialog(
  BuildContext context, {
  required String barcode,
  required List<Product> products,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showDialog<Product>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            children: [
              Icon(Icons.qr_code_scanner, size: 28),
              SizedBox(width: 10),
              Text('เลือกสินค้า'),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'บาร์โค้ด: $barcode (${products.length} รายการ)',
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey[700],
                ),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: products.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final p = products[i];
              return Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          p.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (!p.availableForSale)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Text(
                            'ปิดการขาย',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  trailing: Text(
                    '${money(p.price)} บาท',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: p.availableForSale
                          ? Colors.green.shade700
                          : Colors.grey,
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, p),
                ),
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('ยกเลิก'),
        ),
      ],
    ),
  );
}

Widget _moneyRow(String label, int satang, Color color) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: TextStyle(fontSize: 22, color: color)),
      Text(
        '${money(satang, always2: true)} บาท',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: color),
      ),
    ],
  );
}
