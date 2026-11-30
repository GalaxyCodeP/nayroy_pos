import 'package:flutter_test/flutter_test.dart';
import 'package:nayroy_pos/models.dart';

void main() {
  group('Barcode Normalization Tests', () {
    test('converts Thai numerals to Arabic digits', () {
      expect(normalizeBarcode('๐๑๒๓๔๕๖๗๘๙'), '0123456789');
      expect(normalizeBarcode('๘๘๕๙๕๐๐'), '8859500');
    });

    test('converts Kedmanee number row without Shift to digits', () {
      // 1 2 4 5 6 7 8 9 0
      expect(normalizeBarcode('ๅ/ภถุึคตจ'), '124567890');
    });

    test('handles standard alphanumeric barcode unchanged', () {
      expect(normalizeBarcode('8851234567890'), '8851234567890');
      expect(normalizeBarcode('ITEM-001'), 'ITEM-001');
    });

    test('converts Thai numerals embedded in strings', () {
      expect(normalizeBarcode('๘๘๕123๔๕'), '88512345');
    });
  });
}
