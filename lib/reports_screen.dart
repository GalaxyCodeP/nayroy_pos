import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'lan.dart';
import 'models.dart';

const _green = Color(0xFF22A06B);
const _greenDark = Color(0xFF16794E);
const _greenPale = Color(0xFFE6F6ED);
const _pageBg = Color(0xFFF6F8F7);
const _ink = Color(0xFF202923);
const _muted = Color(0xFF748078);
const _border = Color(0xFFE5EBE7);

const _monthsShort = [
  'ม.ค.',
  'ก.พ.',
  'มี.ค.',
  'เม.ย.',
  'พ.ค.',
  'มิ.ย.',
  'ก.ค.',
  'ส.ค.',
  'ก.ย.',
  'ต.ค.',
  'พ.ย.',
  'ธ.ค.',
];
const _monthsFull = [
  'มกราคม',
  'กุมภาพันธ์',
  'มีนาคม',
  'เมษายน',
  'พฤษภาคม',
  'มิถุนายน',
  'กรกฎาคม',
  'สิงหาคม',
  'กันยายน',
  'ตุลาคม',
  'พฤศจิกายน',
  'ธันวาคม',
];

/// ช่วงทางลัดทั้งหมด (ใช้ในหน้าต่างเลือกวันที่)
const _allPresets = [
  'วันนี้',
  'เมื่อวานนี้',
  'สัปดาห์นี้',
  'สัปดาห์ที่แล้ว',
  'เดือนนี้',
  'เดือนที่แล้ว',
  '7 วันที่แล้ว',
  '30 วันที่แล้ว',
  'ปีนี้',
];

/// ช่วงทางลัดที่แสดงเป็นปุ่มบนหน้าจอ
const _quickPresets = [
  'วันนี้',
  'เมื่อวานนี้',
  '7 วันที่แล้ว',
  'เดือนนี้',
  'ปีนี้',
];

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String _two(int n) => n.toString().padLeft(2, '0');
String _thDate(DateTime d) =>
    '${d.day} ${_monthsShort[d.month - 1]} ${d.year + 543}';

DateTimeRange _presetRange(String key, DateTime now) {
  final today = _dayOnly(now);
  switch (key) {
    case 'วันนี้':
      return DateTimeRange(start: today, end: today);
    case 'เมื่อวานนี้':
      final y = today.subtract(const Duration(days: 1));
      return DateTimeRange(start: y, end: y);
    case 'สัปดาห์นี้':
      return DateTimeRange(
        start: today.subtract(Duration(days: today.weekday - 1)),
        end: today,
      );
    case 'สัปดาห์ที่แล้ว':
      final e = today.subtract(Duration(days: today.weekday));
      return DateTimeRange(start: e.subtract(const Duration(days: 6)), end: e);
    case 'เดือนนี้':
      return DateTimeRange(
        start: DateTime(today.year, today.month),
        end: today,
      );
    case 'เดือนที่แล้ว':
      final e = DateTime(
        today.year,
        today.month,
        1,
      ).subtract(const Duration(days: 1));
      return DateTimeRange(start: DateTime(e.year, e.month, 1), end: e);
    case '7 วันที่แล้ว':
      return DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      );
    case 'ปีนี้':
      return DateTimeRange(start: DateTime(today.year), end: today);
    default: // 30 วันที่แล้ว
      return DateTimeRange(
        start: today.subtract(const Duration(days: 29)),
        end: today,
      );
  }
}

enum _Gran { hour, day, month }

_Gran _granFor(DateTimeRange r) {
  final days = _dayOnly(r.end).difference(_dayOnly(r.start)).inDays + 1;
  if (days <= 1) return _Gran.hour;
  if (days <= 62) return _Gran.day;
  return _Gran.month;
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTimeRange _range = _presetRange('วันนี้', DateTime.now());
  int terminal = 0;
  String _timeFilter = 'ตลอดทั้งวัน';
  String _chartMode = 'แท่ง';
  bool _loading = true;
  int _loadId = 0;

  int _sales = 0;
  int _refunds = 0;
  int _discounts = 0;
  int _net = 0;
  int _profit = 0;
  int _count = 0;
  int _cash = 0;
  int _transfer = 0;
  List<TopSeller> _top = [];
  List<_ChartPoint> _points = [];
  _Gran _gran = _Gran.hour;

  static const _timeOptions = [
    'ตลอดทั้งวัน',
    'ช่วงเช้า',
    'ช่วงบ่าย',
    'ช่วงเย็น',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------- โหลดข้อมูล ----------

  Future<void> _load() async {
    if (!mounted) return;
    final myId = ++_loadId;
    setState(() => _loading = true);
    try {
      final startDay = _dayOnly(_range.start);
      final endDay = _dayOnly(_range.end);
      final start = startDay.millisecondsSinceEpoch;
      final end = DateTime(
        endDay.year,
        endDay.month,
        endDay.day + 1,
      ).millisecondsSinceEpoch;
      final gran = _granFor(_range);

      final result =
          await lan.read({'op': 'report', 'start': start, 'end': end}) as List;
      final rows = (result[0] as List).cast<Map<String, Object?>>();
      final itemRows = (result[1] as List).cast<Map<String, Object?>>();
      final itemBySale = <int, List<Map<String, Object?>>>{};
      for (final item in itemRows) {
        itemBySale.putIfAbsent(item['sale_id'] as int, () => []).add(item);
      }

      bool matchesTime(DateTime dt) {
        switch (_timeFilter) {
          case 'ช่วงเช้า':
            return dt.hour >= 6 && dt.hour < 12;
          case 'ช่วงบ่าย':
            return dt.hour >= 12 && dt.hour < 17;
          case 'ช่วงเย็น':
            return dt.hour >= 17 && dt.hour < 24;
          default:
            return true;
        }
      }

      DateTime keyOf(DateTime dt) {
        switch (gran) {
          case _Gran.hour:
            return DateTime(dt.year, dt.month, dt.day, dt.hour);
          case _Gran.day:
            return DateTime(dt.year, dt.month, dt.day);
          case _Gran.month:
            return DateTime(dt.year, dt.month);
        }
      }

      var sales = 0, refunds = 0, discounts = 0, net = 0, profit = 0, count = 0;
      var cash = 0, transfer = 0;
      final buckets = <DateTime, int>{};
      final sellerTotals = <String, _SellerAccumulator>{};

      for (final row in rows) {
        if (terminal != 0 && row['secondary'] != terminal - 1) continue;
        final dt = DateTime.fromMillisecondsSinceEpoch(
          row['created_at'] as int,
        );
        if (!matchesTime(dt)) continue;
        final status = row['status'] as String? ?? 'paid';
        final total = row['total'] as int? ?? 0;
        if (status == 'void') {
          refunds += total;
          continue;
        }
        if (status != 'paid') continue;
        sales += row['subtotal'] as int? ?? total;
        discounts += row['discount'] as int? ?? 0;
        net += total;
        count++;
        if ((row['method'] as String? ?? 'cash') == 'cash') {
          cash += total;
        } else {
          transfer += total;
        }
        final k = keyOf(dt);
        buckets[k] = (buckets[k] ?? 0) + total;
        for (final item
            in itemBySale[row['id'] as int] ?? const <Map<String, Object?>>[]) {
          final qty = item['qty'] as int? ?? 0;
          final price = item['price'] as int? ?? 0;
          final cost = item['cost'] as int? ?? 0;
          profit += (price - cost) * qty;
          final name = item['name'] as String? ?? 'สินค้า';
          final seller = sellerTotals.putIfAbsent(name, _SellerAccumulator.new);
          seller.qty += qty;
          seller.revenue += price * qty;
        }
      }

      // เติมช่วงที่ไม่มียอดขายเป็น 0 เพื่อให้กราฟต่อเนื่อง
      final points = <_ChartPoint>[];
      switch (gran) {
        case _Gran.hour:
          for (var h = 0; h < 24; h++) {
            final k = DateTime(startDay.year, startDay.month, startDay.day, h);
            points.add(_ChartPoint(k, buckets[k] ?? 0));
          }
        case _Gran.day:
          for (
            var d = startDay;
            !d.isAfter(endDay);
            d = DateTime(d.year, d.month, d.day + 1)
          ) {
            points.add(_ChartPoint(d, buckets[d] ?? 0));
          }
        case _Gran.month:
          for (
            var m = DateTime(startDay.year, startDay.month);
            !m.isAfter(endDay);
            m = DateTime(m.year, m.month + 1)
          ) {
            points.add(_ChartPoint(m, buckets[m] ?? 0));
          }
      }

      final top =
          sellerTotals.entries
              .map((e) => TopSeller(e.key, e.value.qty, e.value.revenue))
              .toList()
            ..sort((a, b) => b.qty.compareTo(a.qty));

      if (!mounted || myId != _loadId) return;
      setState(() {
        _sales = sales;
        _refunds = refunds;
        _discounts = discounts;
        _net = net;
        _profit = profit;
        _count = count;
        _cash = cash;
        _transfer = transfer;
        _points = points;
        _gran = gran;
        _top = top.take(20).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && myId == _loadId) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'โหลดรายงานไม่ได้ • ข้อมูลที่แสดงอาจเป็นรายการก่อนหน้า',
            ),
          ),
        );
      }
    }
  }

  // ---------- เลือกช่วงเวลา ----------

  void _applyRange(DateTimeRange r) {
    setState(() => _range = r);
    _load();
  }

  String? _activeQuick() {
    final now = DateTime.now();
    for (final k in _quickPresets) {
      final r = _presetRange(k, now);
      if (_dayOnly(r.start) == _dayOnly(_range.start) &&
          _dayOnly(r.end) == _dayOnly(_range.end)) {
        return k;
      }
    }
    return null;
  }

  String _rangeLabel() {
    final s = _dayOnly(_range.start);
    final e = _dayOnly(_range.end);
    return s == e ? _thDate(s) : '${_thDate(s)} - ${_thDate(e)}';
  }

  /// เลื่อนช่วงเวลาไปก่อนหน้า (-1) หรือถัดไป (+1) — เดือน/ปีเต็มจะเลื่อนทีละเดือน/ปี
  void _shift(int dir) {
    final today = _dayOnly(DateTime.now());
    final s = _dayOnly(_range.start);
    final e = _dayOnly(_range.end);
    DateTime clamp(DateTime d) => d.isAfter(today) ? today : d;

    DateTimeRange next;
    final lastOfMonth = DateTime(s.year, s.month + 1, 0);
    final isMonth =
        s.day == 1 &&
        e.year == s.year &&
        e.month == s.month &&
        (e == lastOfMonth || e == today);
    final isYear =
        s.month == 1 &&
        s.day == 1 &&
        e.year == s.year &&
        (e == DateTime(s.year, 12, 31) || e == today);

    if (isMonth) {
      final ns = DateTime(s.year, s.month + dir);
      next = DateTimeRange(
        start: ns,
        end: clamp(DateTime(ns.year, ns.month + 1, 0)),
      );
    } else if (isYear) {
      final ns = DateTime(s.year + dir);
      next = DateTimeRange(start: ns, end: clamp(DateTime(ns.year, 12, 31)));
    } else {
      final span = e.difference(s).inDays + 1;
      final ns = s.add(Duration(days: span * dir));
      next = DateTimeRange(
        start: ns,
        end: clamp(ns.add(Duration(days: span - 1))),
      );
    }
    _applyRange(next);
  }

  Future<void> _showDateRangePicker() async {
    var start = _range.start;
    var end = _range.end;
    var choosingEnd = false;
    final result = await showDialog<DateTimeRange>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          void preset(String key) {
            final r = _presetRange(key, DateTime.now());
            setDialogState(() {
              start = r.start;
              end = r.end;
              choosingEnd = false;
            });
          }

          void pickDate(DateTime d) => setDialogState(() {
            if (!choosingEnd) {
              start = d;
              if (end.isBefore(start)) end = start;
              choosingEnd = true;
            } else {
              end = d.isBefore(start) ? start : d;
              choosingEnd = false;
            }
          });

          final wide = MediaQuery.of(context).size.width >= 680;
          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 780,
                maxHeight: MediaQuery.of(context).size.height * .88,
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'เลือกช่วงวันที่',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _calendarPanel(
                                    start: start,
                                    end: end,
                                    choosingEnd: choosingEnd,
                                    onDate: pickDate,
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(flex: 2, child: _presets(preset)),
                              ],
                            )
                          : SingleChildScrollView(
                              child: Column(
                                children: [
                                  _calendarPanel(
                                    start: start,
                                    end: end,
                                    choosingEnd: choosingEnd,
                                    onDate: pickDate,
                                  ),
                                  const SizedBox(height: 12),
                                  _presets(preset),
                                ],
                              ),
                            ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _greenPale,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: _greenDark, size: 18),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'เลือกช่วงวันที่ที่ต้องการดูข้อมูลการขาย ข้อมูลจะถูกกรองตามช่วงที่เลือก',
                              style: TextStyle(color: _greenDark, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('ยกเลิก'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(
                            dialogContext,
                            DateTimeRange(start: start, end: end),
                          ),
                          child: const Text('เสร็จแล้ว'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (result != null && mounted) _applyRange(result);
  }

  Widget _calendarPanel({
    required DateTime start,
    required DateTime end,
    required bool choosingEnd,
    required ValueChanged<DateTime> onDate,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        choosingEnd ? 'เลือกวันสิ้นสุด' : 'เลือกวันเริ่มต้น',
        style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(child: _dateField('วันเริ่มต้น', start)),
          const SizedBox(width: 8),
          Expanded(child: _dateField('วันสิ้นสุด', end)),
        ],
      ),
      const SizedBox(height: 4),
      CalendarDatePicker(
        initialDate: choosingEnd ? end : start,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        onDateChanged: onDate,
      ),
    ],
  );

  Widget _dateField(String label, DateTime value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFDDE5DF)),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
        const SizedBox(height: 3),
        Text(
          DateFormat('dd/MM/yyyy').format(value),
          style: const TextStyle(fontWeight: FontWeight.w600, color: _ink),
        ),
      ],
    ),
  );

  Widget _presets(ValueChanged<String> onSelect) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'ช่วงเวลาลัด',
        style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
      ),
      const SizedBox(height: 8),
      for (final item in _allPresets)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: SizedBox(
            width: double.infinity,
            child: TextButton(
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: _greenDark,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              onPressed: () => onSelect(item),
              child: Text(item),
            ),
          ),
        ),
    ],
  );

  // ---------- ส่วนแสดงผล ----------

  Widget _filterBar() {
    final today = _dayOnly(DateTime.now());
    final atEnd = !_dayOnly(_range.end).isBefore(today);
    final active = _activeQuick();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton.outlined(
              tooltip: 'ช่วงก่อนหน้า',
              onPressed: () => _shift(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _ink,
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFDCE4DE)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _showDateRangePicker,
                icon: const Icon(
                  Icons.calendar_month_outlined,
                  color: _greenDark,
                ),
                label: Text(
                  _rangeLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: 'ช่วงถัดไป',
              onPressed: atEnd ? null : () => _shift(1),
              icon: const Icon(Icons.chevron_right),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 160,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: 'เวลาของวัน',
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFDCE4DE)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _timeFilter,
                    isExpanded: true,
                    isDense: true,
                    items: _timeOptions
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(v, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _timeFilter = v);
                      _load();
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in _quickPresets)
              ChoiceChip(
                label: Text(k),
                selected: active == k,
                selectedColor: _greenPale,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: active == k ? _green : const Color(0xFFDCE4DE),
                ),
                labelStyle: TextStyle(
                  fontSize: 15,
                  color: active == k ? _greenDark : _ink,
                  fontWeight: active == k ? FontWeight.w700 : FontWeight.w500,
                ),
                onSelected: (_) => _applyRange(_presetRange(k, DateTime.now())),
              ),
            ActionChip(
              avatar: const Icon(
                Icons.edit_calendar_outlined,
                size: 18,
                color: _greenDark,
              ),
              label: const Text(
                'เลือกช่วงวันที่',
                style: TextStyle(fontSize: 15),
              ),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFDCE4DE)),
              onPressed: _showDateRangePicker,
            ),
          ],
        ),
      ],
    );
  }

  Widget _hero() => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [_green, _greenDark],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x2216794E),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: Colors.white70,
              size: 20,
            ),
            SizedBox(width: 8),
            Text(
              'ยอดขายสุทธิ',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '฿${money(_net, always2: true)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 42,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _count == 0
              ? 'ยังไม่มีบิลในช่วงนี้'
              : '$_count บิล  •  เฉลี่ยบิลละ ฿${money(_net ~/ _count, always2: true)}',
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        if (_cash + _transfer > 0) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  if (_cash > 0)
                    Expanded(
                      flex: _cash,
                      child: Container(color: Colors.white),
                    ),
                  if (_transfer > 0)
                    Expanded(
                      flex: _transfer,
                      child: Container(color: Colors.white38),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _legend(Colors.white, 'เงินสด ฿${money(_cash)}'),
              _legend(Colors.white38, 'โอน/พร้อมเพย์ ฿${money(_transfer)}'),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _legend(Color c, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: c),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(color: Colors.white, fontSize: 13)),
    ],
  );

  Widget _kpi(
    String label,
    int value,
    IconData icon, {
    Color? valueColor,
    String? note,
  }) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _border),
      boxShadow: const [
        BoxShadow(
          color: Color(0x08000000),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(icon, size: 18, color: _muted),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '฿${money(value, always2: true)}',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: valueColor ?? _ink,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(note ?? ' ', style: const TextStyle(fontSize: 11, color: _muted)),
      ],
    ),
  );

  Widget _summary(bool compact) {
    final sales = _kpi(
      'ยอดขายรวม',
      _sales,
      Icons.point_of_sale,
      note: 'ก่อนหักส่วนลด',
    );
    final discount = _kpi(
      'ส่วนลด',
      _discounts,
      Icons.sell_outlined,
      note: 'ที่ให้ลูกค้า',
    );
    final voided = _kpi(
      'บิลที่ยกเลิก',
      _refunds,
      Icons.assignment_return,
      valueColor: _refunds > 0 ? Colors.red.shade700 : null,
      note: 'ไม่นับรวมในยอดขาย',
    );
    final profit = _kpi(
      'กำไรโดยประมาณ',
      _profit,
      Icons.trending_up,
      valueColor: _greenDark,
      note: 'คิดจากต้นทุนที่ตั้งไว้',
    );

    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );

    if (compact) {
      return Column(
        children: [
          _hero(),
          const SizedBox(height: 12),
          IntrinsicHeight(child: pair(sales, discount)),
          const SizedBox(height: 12),
          IntrinsicHeight(child: pair(voided, profit)),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 5, child: _hero()),
          const SizedBox(width: 14),
          Expanded(
            flex: 6,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IntrinsicHeight(child: pair(sales, discount)),
                IntrinsicHeight(child: pair(voided, profit)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- กราฟ ----------

  String _axisLabel(_ChartPoint p) {
    switch (_gran) {
      case _Gran.hour:
        return '${p.date.hour}';
      case _Gran.day:
        return '${p.date.day}';
      case _Gran.month:
        return _monthsShort[p.date.month - 1];
    }
  }

  String _tipTitle(_ChartPoint p) {
    switch (_gran) {
      case _Gran.hour:
        return 'เวลา ${_two(p.date.hour)}:00 - ${_two(p.date.hour)}:59 น.';
      case _Gran.day:
        return _thDate(p.date);
      case _Gran.month:
        return '${_monthsFull[p.date.month - 1]} ${p.date.year + 543}';
    }
  }

  String get _chartSubtitle {
    switch (_gran) {
      case _Gran.hour:
        return 'แยกตามชั่วโมง • แตะแท่งกราฟเพื่อดูยอด';
      case _Gran.day:
        return 'แยกตามวัน • แตะแท่งกราฟเพื่อดูยอด';
      case _Gran.month:
        return 'แยกตามเดือน • แตะแท่งกราฟเพื่อดูยอด';
    }
  }

  double _niceMax(double v) {
    if (v <= 0) return 100;
    final e = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    final f = v * 1.05 / e;
    final nf = f <= 1
        ? 1
        : f <= 2
        ? 2
        : f <= 4
        ? 4
        : f <= 8
        ? 8
        : 10;
    return nf * e;
  }

  FlTitlesData _titles(double maxY) {
    final n = _points.length;
    final step = n <= 12
        ? 1
        : n <= 24
        ? (_gran == _Gran.hour ? 3 : 2)
        : (n / 10).ceil();
    final compactFmt = NumberFormat.compact(locale: 'en');
    const labelStyle = TextStyle(color: _muted, fontSize: 11);
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 48,
          interval: maxY / 4,
          getTitlesWidget: (v, meta) => SideTitleWidget(
            meta: meta,
            child: Text(compactFmt.format(v), style: labelStyle),
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: 30,
          interval: 1,
          getTitlesWidget: (v, meta) {
            final i = v.round();
            if ((v - i).abs() > 0.001 || i < 0 || i >= n || i % step != 0) {
              return const SizedBox.shrink();
            }
            return SideTitleWidget(
              meta: meta,
              child: Text(_axisLabel(_points[i]), style: labelStyle),
            );
          },
        ),
      ),
    );
  }

  Widget _chartBody() {
    final n = _points.length;
    final maxVal = _points.fold<int>(0, (m, p) => math.max(m, p.value));
    final maxY = _niceMax(maxVal / 100);
    const tipColor = Color(0xFF20352A);

    final grid = FlGridData(
      show: true,
      drawVerticalLine: false,
      horizontalInterval: maxY / 4,
      getDrawingHorizontalLine: (_) =>
          const FlLine(color: Color(0xFFEAF0EC), strokeWidth: 1),
    );

    List<TextSpan> tipValue(_ChartPoint p) => [
      TextSpan(
        text: '฿${money(p.value, always2: true)}',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    ];
    const tipTitleStyle = TextStyle(color: Colors.white70, fontSize: 11);

    if (_chartMode == 'เส้น') {
      return LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(n - 1, 1).toDouble(),
          minY: 0,
          maxY: maxY,
          gridData: grid,
          borderData: FlBorderData(show: false),
          titlesData: _titles(maxY),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => tipColor,
              tooltipBorderRadius: BorderRadius.circular(8),
              getTooltipItems: (spots) => spots.map((s) {
                final p = _points[s.x.round().clamp(0, n - 1)];
                return LineTooltipItem(
                  '${_tipTitle(p)}\n',
                  tipTitleStyle,
                  children: tipValue(p),
                );
              }).toList(),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [
                for (var i = 0; i < n; i++)
                  FlSpot(i.toDouble(), _points[i].value / 100),
              ],
              isCurved: false,
              color: _green,
              barWidth: 3,
              dotData: FlDotData(show: n <= 31),
              belowBarData: BarAreaData(
                show: true,
                color: _green.withValues(alpha: 0.15),
              ),
            ),
          ],
        ),
      );
    }

    final barWidth = n <= 12
        ? 26.0
        : n <= 24
        ? 14.0
        : n <= 31
        ? 10.0
        : 6.0;
    return BarChart(
      BarChartData(
        maxY: maxY,
        minY: 0,
        alignment: BarChartAlignment.spaceAround,
        gridData: grid,
        borderData: FlBorderData(show: false),
        titlesData: _titles(maxY),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => tipColor,
            tooltipBorderRadius: BorderRadius.circular(8),
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final p = _points[group.x];
              return BarTooltipItem(
                '${_tipTitle(p)}\n',
                tipTitleStyle,
                children: tipValue(p),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < n; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: _points[i].value / 100,
                  width: barWidth,
                  color: _points[i].value == maxVal ? _greenDark : _green,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _chart() {
    final hasData = _points.any((p) => p.value > 0);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'กราฟยอดขาย',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _chartSubtitle,
                      style: const TextStyle(fontSize: 12, color: _muted),
                    ),
                  ],
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'แท่ง',
                    label: Text('แท่ง'),
                    icon: Icon(Icons.bar_chart),
                  ),
                  ButtonSegment(
                    value: 'เส้น',
                    label: Text('เส้น'),
                    icon: Icon(Icons.show_chart),
                  ),
                ],
                selected: {_chartMode},
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                onSelectionChanged: (s) => setState(() => _chartMode = s.first),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (!hasData)
            const SizedBox(
              height: 220,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      size: 56,
                      color: Color(0xFFCBD8CF),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'ยังไม่มียอดขายในช่วงนี้',
                      style: TextStyle(color: _muted, fontSize: 15),
                    ),
                  ],
                ),
              ),
            )
          else
            SizedBox(height: 260, width: double.infinity, child: _chartBody()),
        ],
      ),
    );
  }

  // ---------- สินค้าขายดี ----------

  Widget _topList() {
    final shown = _top.take(10).toList();
    final maxQty = shown.isEmpty ? 1 : math.max(1, shown.first.qty);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: shown.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(28),
              child: Center(
                child: Text(
                  'ยังไม่มีข้อมูลการขายในช่วงนี้',
                  style: TextStyle(color: _muted),
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: _greenPale,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: _greenDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                shown[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: shown[i].qty / maxQty,
                                  minHeight: 6,
                                  color: _green,
                                  backgroundColor: _greenPale,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '฿${money(shown[i].revenue)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            Text(
                              '${shown[i].qty} ชิ้น',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 850;
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        title: const Text('ยอดขาย'),
        actions: [
          DropdownButton<int>(
            value: terminal,
            items: const [
              DropdownMenuItem(value: 0, child: Text('ทุกเครื่อง')),
              DropdownMenuItem(value: 1, child: Text('เครื่อง 1')),
              DropdownMenuItem(value: 2, child: Text('เครื่อง 2')),
            ],
            onChanged: (v) {
              terminal = v!;
              _load();
            },
          ),
          IconButton(
            tooltip: 'รีเฟรช',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.all(compact ? 12 : 22),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: _green,
                  backgroundColor: _greenPale,
                ),
              ),
            _filterBar(),
            const SizedBox(height: 18),
            _summary(compact),
            const SizedBox(height: 18),
            _chart(),
            const SizedBox(height: 22),
            const Text(
              'สินค้าขายดี 10 อันดับ',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 10),
            _topList(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _SellerAccumulator {
  int qty = 0;
  int revenue = 0;
}

class _ChartPoint {
  final DateTime date;
  final int value;
  const _ChartPoint(this.date, this.value);
}
