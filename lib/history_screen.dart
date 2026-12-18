import 'lan.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'database.dart';
import 'models.dart';
import 'printer_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _day = DateTime.now();
  List<Sale> _sales = [];
  DaySummary _sum = const DaySummary(0, 0, 0, 0, 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final date = _day;
    List rows;
    try {
      rows = await lan.read({
        'op': 'day',
        'start': DateTime(
          date.year,
          date.month,
          date.day,
        ).millisecondsSinceEpoch,
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _sales = [];
          _sum = const DaySummary(0, 0, 0, 0, 0);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('โหลดประวัติไม่ได้ โปรดเชื่อมต่อใหม่')),
        );
      }
      return;
    }
    if (_day != date) return;
    final s = rows.map((r) => Sale.fromMap(r)).toList();
    final paid = rows.where((r) => r['status'] == 'paid');
    int total = 0, cash = 0, cost = 0;
    for (final r in paid) {
      total += r['total'] as int;
      cost += (r['costs'] ?? 0) as int;
      if (r['method'] == 'cash') cash += r['total'] as int;
    }
    final sum = DaySummary(
      paid.length,
      total,
      total - cost,
      cash,
      total - cash,
    );
    if (mounted) {
      setState(() {
        _sales = s;
        _sum = sum;
      });
    }
  }

  void _shift(int d) {
    setState(() => _day = _day.add(Duration(days: d)));
    _load();
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (d != null) {
      setState(() => _day = d);
      _load();
    }
  }

  Future<void> _detail(Sale s) async {
    List<SaleItem> items;
    try {
      items = (await lan.read({'op': 'items', 'id': s.id}) as List)
          .map((e) => SaleItem.fromMap(e))
          .toList();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ไม่สามารถโหลดบิลได้')));
      return;
    }
    if (!mounted) return;
    final printer = context.read<PrinterService>();
    final messenger = ScaffoldMessenger.of(context);
    final f = DateFormat('dd/MM/yyyy HH:mm');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'บิล #${s.receiptNo}${s.status == 'void' ? '  (ยกเลิกแล้ว)' : ''}',
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(f.format(s.createdAt)),
                const Divider(),
                for (final it in items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(child: Text('${it.name}  x${it.qty}')),
                        Text(money(it.total, always2: true)),
                      ],
                    ),
                  ),
                const Divider(),
                if (s.discount > 0)
                  Text('ส่วนลด -${money(s.discount, always2: true)}'),
                Text(
                  'รวม ${money(s.total, always2: true)} บาท  (${s.methodLabel})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (!lan.client && s.status == 'paid')
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: ctx,
                  builder: (c2) => AlertDialog(
                    title: Text('ยกเลิกบิล #${s.receiptNo} ?'),
                    content: const Text(
                      'รายการนี้จะถูกทำเครื่องหมายว่ายกเลิก และไม่นับรวมในยอดขาย',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c2, false),
                        child: const Text('ไม่'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(c2, true),
                        child: const Text('ยกเลิกบิล'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await AppDatabase.instance.voidSale(s.id!);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                }
              },
              child: const Text(
                'ยกเลิกบิล',
                style: TextStyle(color: Colors.red),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('ปิด'),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                await printer.printReceipt(s, items);
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('พิมพ์ไม่สำเร็จ: $e'),
                    backgroundColor: Colors.red[700],
                  ),
                );
              }
            },
            icon: const Icon(Icons.print),
            label: const Text('พิมพ์ซ้ำ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = DateFormat('d MMM yyyy', 'th');
    final tf = DateFormat('HH:mm');
    final cs = Theme.of(context).colorScheme;

    Widget stat(String label, String value) => Expanded(
      child: Column(
        children: [
          Text(label, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('ประวัติการขาย'),
        actions: [
          IconButton(
            onPressed: () => _shift(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          TextButton(onPressed: _pick, child: Text(f.format(_day))),
          IconButton(
            onPressed: DateUtils.isSameDay(_day, DateTime.now())
                ? null
                : () => _shift(1),
            icon: const Icon(Icons.chevron_right),
          ),
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  stat('ยอดขาย', money(_sum.total, always2: true)),
                  stat('จำนวนบิล', '${_sum.count}'),
                  stat('กำไรโดยประมาณ', money(_sum.profit, always2: true)),
                  stat('เงินสด', money(_sum.cash, always2: true)),
                  stat('โอน', money(_sum.transfer, always2: true)),
                ],
              ),
            ),
          ),
          Expanded(
            child: _sales.isEmpty
                ? const Center(child: Text('ไม่มีรายการขายในวันนี้'))
                : ListView.separated(
                    itemCount: _sales.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final s = _sales[i];
                      final voided = s.status == 'void';
                      return ListTile(
                        leading: Icon(
                          s.method == 'cash' ? Icons.payments : Icons.qr_code_2,
                          color: voided ? Colors.grey : null,
                        ),
                        title: Text(
                          'บิล #${s.receiptNo}  ${tf.format(s.createdAt)}',
                          style: TextStyle(
                            decoration: voided
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Text(voided ? 'ยกเลิกแล้ว' : s.methodLabel),
                        trailing: Text(
                          money(s.total, always2: true),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: voided ? Colors.grey : null,
                          ),
                        ),
                        onTap: () => _detail(s),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
