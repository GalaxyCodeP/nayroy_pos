import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';

/// ตะกร้าสินค้าปัจจุบัน
class PosState extends ChangeNotifier {
  final List<CartItem> items = [];
  int discount = 0; // สตางค์

  int get subtotal => items.fold(0, (s, e) => s + e.total);
  int get total => (subtotal - discount).clamp(0, 1 << 40);
  int get count => items.fold(0, (s, e) => s + e.qty);

  /// เพิ่มสินค้าลงตะกร้า โดยไม่จำกัดจำนวนสต็อก
  bool add(Product p, {int qty = 1}) {
    if (qty <= 0 || !p.availableForSale) return false;
    final i = p.id == null ? -1 : items.indexWhere((e) => e.product.id == p.id);
    if (i >= 0) { items[i].qty += qty; } else { items.add(CartItem(p, qty: qty)); }
    notifyListeners();
    return true;
  }

  bool setQty(int index, int qty) {
    if (index < 0 || index >= items.length) return false;
    final item = items[index];
    if (qty > 0 && !item.product.availableForSale) return false;
    if (qty <= 0) {
      items.removeAt(index);
    } else {
      item.qty = qty;
    }
    if (discount > subtotal) discount = subtotal;
    notifyListeners();
    return true;
  }

  void setDiscount(int satang) {
    discount = satang.clamp(0, subtotal);
    notifyListeners();
  }

  void clear() {
    items.clear();
    discount = 0;
    notifyListeners();
  }
}

final Map<PhysicalKeyboardKey, String> _physicalKeyToChar = {
  PhysicalKeyboardKey.digit0: '0',
  PhysicalKeyboardKey.digit1: '1',
  PhysicalKeyboardKey.digit2: '2',
  PhysicalKeyboardKey.digit3: '3',
  PhysicalKeyboardKey.digit4: '4',
  PhysicalKeyboardKey.digit5: '5',
  PhysicalKeyboardKey.digit6: '6',
  PhysicalKeyboardKey.digit7: '7',
  PhysicalKeyboardKey.digit8: '8',
  PhysicalKeyboardKey.digit9: '9',
  PhysicalKeyboardKey.numpad0: '0',
  PhysicalKeyboardKey.numpad1: '1',
  PhysicalKeyboardKey.numpad2: '2',
  PhysicalKeyboardKey.numpad3: '3',
  PhysicalKeyboardKey.numpad4: '4',
  PhysicalKeyboardKey.numpad5: '5',
  PhysicalKeyboardKey.numpad6: '6',
  PhysicalKeyboardKey.numpad7: '7',
  PhysicalKeyboardKey.numpad8: '8',
  PhysicalKeyboardKey.numpad9: '9',
  PhysicalKeyboardKey.keyA: 'A',
  PhysicalKeyboardKey.keyB: 'B',
  PhysicalKeyboardKey.keyC: 'C',
  PhysicalKeyboardKey.keyD: 'D',
  PhysicalKeyboardKey.keyE: 'E',
  PhysicalKeyboardKey.keyF: 'F',
  PhysicalKeyboardKey.keyG: 'G',
  PhysicalKeyboardKey.keyH: 'H',
  PhysicalKeyboardKey.keyI: 'I',
  PhysicalKeyboardKey.keyJ: 'J',
  PhysicalKeyboardKey.keyK: 'K',
  PhysicalKeyboardKey.keyL: 'L',
  PhysicalKeyboardKey.keyM: 'M',
  PhysicalKeyboardKey.keyN: 'N',
  PhysicalKeyboardKey.keyO: 'O',
  PhysicalKeyboardKey.keyP: 'P',
  PhysicalKeyboardKey.keyQ: 'Q',
  PhysicalKeyboardKey.keyR: 'R',
  PhysicalKeyboardKey.keyS: 'S',
  PhysicalKeyboardKey.keyT: 'T',
  PhysicalKeyboardKey.keyU: 'U',
  PhysicalKeyboardKey.keyV: 'V',
  PhysicalKeyboardKey.keyW: 'W',
  PhysicalKeyboardKey.keyX: 'X',
  PhysicalKeyboardKey.keyY: 'Y',
  PhysicalKeyboardKey.keyZ: 'Z',
  PhysicalKeyboardKey.minus: '-',
  PhysicalKeyboardKey.numpadSubtract: '-',
  PhysicalKeyboardKey.period: '.',
  PhysicalKeyboardKey.numpadDecimal: '.',
  PhysicalKeyboardKey.slash: '/',
  PhysicalKeyboardKey.numpadDivide: '/',
  PhysicalKeyboardKey.equal: '=',
  PhysicalKeyboardKey.numpadEqual: '=',
  PhysicalKeyboardKey.numpadAdd: '+',
  PhysicalKeyboardKey.space: ' ',
};

final Map<LogicalKeyboardKey, String> _logicalKeyToChar = {
  LogicalKeyboardKey.digit0: '0',
  LogicalKeyboardKey.digit1: '1',
  LogicalKeyboardKey.digit2: '2',
  LogicalKeyboardKey.digit3: '3',
  LogicalKeyboardKey.digit4: '4',
  LogicalKeyboardKey.digit5: '5',
  LogicalKeyboardKey.digit6: '6',
  LogicalKeyboardKey.digit7: '7',
  LogicalKeyboardKey.digit8: '8',
  LogicalKeyboardKey.digit9: '9',
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

/// ดักค่าจากเครื่องสแกนบาร์โค้ด (USB/Bluetooth แบบคีย์บอร์ด)
/// เครื่องสแกนพิมพ์เร็วมากแล้วจบด้วย Enter — ใช้ช่วงเวลาระหว่างตัวอักษรแยกจากการพิมพ์ด้วยมือ
class ScannerListener extends StatefulWidget {
  final void Function(String code) onScan;
  final Widget child;
  const ScannerListener({super.key, required this.onScan, required this.child});

  @override
  State<ScannerListener> createState() => _ScannerListenerState();
}

class _ScannerListenerState extends State<ScannerListener> {
  final _buf = StringBuffer();
  DateTime? _last;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool _handle(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final now = DateTime.now();
    if (_last != null && now.difference(_last!).inMilliseconds > 80) {
      _buf.clear();
    }
    _last = now;

    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      if (_buf.length >= 3) {
        final code = normalizeBarcode(_buf.toString());
        _buf.clear();
        widget.onScan(code);
        return true;
      }
      _buf.clear();
      return false;
    }

    // 1. ดักจาก Physical Key ก่อน เพื่อไม่ให้เพี้ยนตามภาษาแป้นพิมพ์ของระบบ (เช่น ภาษาไทยเกษมณี)
    final physical = _physicalKeyToChar[e.physicalKey];
    if (physical != null) {
      if (physical.length == 1 &&
          physical.codeUnitAt(0) >= 65 &&
          physical.codeUnitAt(0) <= 90) {
        final isShift = HardwareKeyboard.instance.isShiftPressed;
        _buf.write(isShift ? physical : physical.toLowerCase());
      } else {
        _buf.write(physical);
      }
      return false;
    }

    // 2. ดึงจาก Logical Key สำหรับตัวเลข
    final logical = _logicalKeyToChar[e.logicalKey];
    if (logical != null) {
      _buf.write(logical);
      return false;
    }

    // 3. Fallback อักษรทั่วไป แปลงตัวเลขไทย/เกษมณีกลับเป็นเลขอารบิก
    final c = e.character;
    if (c != null && c.length == 1 && c.codeUnitAt(0) >= 32) {
      _buf.write(normalizeBarcodeChar(c));
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

