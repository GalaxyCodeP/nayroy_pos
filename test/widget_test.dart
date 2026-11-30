import 'package:flutter_test/flutter_test.dart';
import 'package:nayroy_pos/models.dart';
import 'package:nayroy_pos/pos_state.dart';
import 'package:nayroy_pos/promptpay.dart';

void main() {
  test('money parse/format', () {
    expect(parseMoney('12.5'), 1250);
    expect(parseMoney('1,000'), 100000);
    expect(money(1250), '12.50');
    expect(money(1200), '12');
    expect(money(1200, always2: true), '12.00');
  });

  test('promptpay payload', () {
    final p = promptPayPayload('0812345678', amountSatang: 10000)!;
    expect(p.startsWith('000201010212'), isTrue);
    expect(p.contains('5406100.00'), isTrue);
    expect(p.length, greaterThan(60));
    expect(promptPayPayload('123'), isNull);
  });

  test('products are available for sale by default and can be disabled', () {
    final pos = PosState();
    const product = Product(id: 7, name: 'น้ำดื่ม', price: 1000);
    expect(product.availableForSale, isTrue);
    expect(pos.add(product), isTrue);
    expect(pos.add(product), isTrue);
    expect(pos.items.single.qty, 2);
    expect(pos.setQty(0, 10), isTrue);
    expect(pos.setQty(0, 0), isTrue);
    expect(pos.items, isEmpty);
    const disabled = Product(id: 8, name: 'สินค้าปิดขาย', price: 500, availableForSale: false);
    expect(pos.add(disabled), isFalse);
  });

  test('custom price items can have arbitrary quantities', () {
    final pos = PosState();
    const custom = Product(name: 'รายการพิเศษ', price: 1000);
    expect(pos.add(custom, qty: 100), isTrue);
    expect(pos.items.single.qty, 100);
  });
}
