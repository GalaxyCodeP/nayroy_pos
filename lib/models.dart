import 'package:intl/intl.dart';

/// เงินทั้งหมดเก็บเป็น "สตางค์" (int) เพื่อกันปัญหาทศนิยม
String money(int satang, {bool always2 = false}) {
  if (!always2 && satang % 100 == 0) {
    return NumberFormat('#,##0').format(satang ~/ 100);
  }
  return NumberFormat('#,##0.00').format(satang / 100);
}

/// แปลงข้อความที่พิมพ์ (เช่น "12.5") เป็นสตางค์
int parseMoney(String s) {
  final v = double.tryParse(s.replaceAll(',', '').trim()) ?? 0;
  return (v * 100).round();
}

/// แปลงตัวเลขไทย / อักษรแป้นพิมพ์ไทยเกษมณี ให้เป็นตัวเลขอารบิกมาตรฐานสำหรับบาร์โค้ด
String normalizeBarcode(String raw) {
  if (raw.isEmpty) return raw;
  final sb = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    sb.write(normalizeBarcodeChar(raw[i]));
  }
  return sb.toString().trim();
}

String normalizeBarcodeChar(String c) {
  switch (c) {
    // 1. เลขไทยเป็นเลขอารบิก
    case '๐': return '0';
    case '๑': return '1';
    case '๒': return '2';
    case '๓': return '3';
    case '๔': return '4';
    case '๕': return '5';
    case '๖': return '6';
    case '๗': return '7';
    case '๘': return '8';
    case '๙': return '9';
    // 2. แป้นพิมพ์เกษมณีแถวตัวเลข (กรณีเครื่องสแกนพิมพ์ผ่านคีย์บอร์ดภาษาไทยแบบไม่กด Shift)
    case 'ๅ': return '1';
    case '/': return '2';
    case 'ภ': return '4';
    case 'ถ': return '5';
    case 'ุ': return '6';
    case 'ึ': return '7';
    case 'ค': return '8';
    case 'ต': return '9';
    case 'จ': return '0';
    case 'ข': return '-';
    case 'ช': return '=';
    // 3. แป้นพิมพ์เกษมณีแถวตัวเลขแบบกด Shift
    case '+': return '1';
    case 'ู': return '6';
    case '฿': return '7';
    // 4. กรณีพิมพ์ตัว o / O แทนเลข 0 ในสตรีมตัวเลข
    default: return c;
  }
}

class ProductCategory {
  final int? id;
  final String name;
  const ProductCategory({this.id, required this.name});

  Map<String, Object?> toMap() => {if (id != null) 'id': id, 'name': name};

  factory ProductCategory.fromMap(Map<String, Object?> m) =>
      ProductCategory(id: m['id'] as int?, name: m['name'] as String);
}

class Product {
  final int? id;
  final String barcode;
  final String name;
  final int price;
  final int cost;
  final int? categoryId;
  final bool availableForSale;

  const Product({
    this.id,
    this.barcode = '',
    required this.name,
    required this.price,
    this.cost = 0,
    this.categoryId,
    this.availableForSale = true,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'barcode': barcode,
        'name': name,
        'price': price,
        'cost': cost,
        'category_id': categoryId,
        'available_for_sale': availableForSale ? 1 : 0,
      };

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        barcode: (m['barcode'] as String?) ?? '',
        name: m['name'] as String,
        price: m['price'] as int,
        cost: (m['cost'] as int?) ?? 0,
        categoryId: m['category_id'] as int?,
        availableForSale: ((m['available_for_sale'] as int?) ?? 1) == 1,
      );
}

class CartItem {
  final Product product;
  int qty;
  CartItem(this.product, {this.qty = 1});
  int get total => product.price * qty;
}

class SaleItem {
  final int? productId;
  final String barcode;
  final String name;
  final int price;
  final int cost;
  final int qty;

  const SaleItem({
    this.productId,
    this.barcode = '',
    required this.name,
    required this.price,
    this.cost = 0,
    required this.qty,
  });

  int get total => price * qty;

  Map<String, Object?> toMap(int saleId) => {
        'sale_id': saleId,
        'product_id': productId,
        'barcode': barcode,
        'name': name,
        'price': price,
        'cost': cost,
        'qty': qty,
      };

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        productId: m['product_id'] as int?,
        barcode: (m['barcode'] as String?) ?? '',
        name: m['name'] as String,
        price: m['price'] as int,
        cost: (m['cost'] as int?) ?? 0,
        qty: m['qty'] as int,
      );
}

class Sale {
  final int? id;
  final DateTime createdAt;
  final int subtotal;
  final int discount;
  final int total;
  final int received;
  final int change;
  final String method; // cash | promptpay
  final String status; // paid | void

  const Sale({
    this.id,
    required this.createdAt,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.received,
    required this.change,
    required this.method,
    this.status = 'paid',
  });

  String get receiptNo => (id ?? 0).toString().padLeft(6, '0');
  String get methodLabel => method == 'cash' ? 'เงินสด' : 'โอน/พร้อมเพย์';

  factory Sale.fromMap(Map<String, Object?> m) => Sale(
        id: m['id'] as int,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        subtotal: m['subtotal'] as int,
        discount: m['discount'] as int,
        total: m['total'] as int,
        received: m['received'] as int,
        change: m['change_amt'] as int,
        method: m['method'] as String,
        status: m['status'] as String,
      );
}

class DaySummary {
  final int count;
  final int total;
  final int profit;
  final int cash;
  final int transfer;
  const DaySummary(this.count, this.total, this.profit, this.cash, this.transfer);
}

/// สินค้าขายดี (ใช้ในหน้ายอดขาย)
class TopSeller {
  final String name;
  final int qty;
  final int revenue;
  const TopSeller(this.name, this.qty, this.revenue);
}
