/// สร้าง payload PromptPay QR (EMVCo) — เบอร์โทร / เลขบัตรประชาชน / e-Wallet
String? promptPayPayload(String target, {int? amountSatang}) {
  final digits = target.replaceAll(RegExp(r'[^0-9]'), '');
  String kind;
  String value;
  if (digits.length == 10 && digits.startsWith('0')) {
    kind = '01';
    value = '0066${digits.substring(1)}';
  } else if (digits.length == 13) {
    kind = '02';
    value = digits;
  } else if (digits.length == 15) {
    kind = '03';
    value = digits;
  } else {
    return null;
  }

  String tlv(String tag, String v) =>
      '$tag${v.length.toString().padLeft(2, '0')}$v';

  final merchant = tlv(
      '29', tlv('00', 'A000000677010111') + tlv(kind, value));
  final hasAmount = amountSatang != null && amountSatang > 0;
  final body = StringBuffer()
    ..write(tlv('00', '01'))
    ..write(tlv('01', hasAmount ? '12' : '11'))
    ..write(merchant)
    ..write(tlv('53', '764'))
    ..write(hasAmount ? tlv('54', (amountSatang / 100).toStringAsFixed(2)) : '')
    ..write(tlv('58', 'TH'))
    ..write('6304');
  final data = body.toString();
  return data + _crc16(data);
}

String _crc16(String s) {
  var crc = 0xFFFF;
  for (final c in s.codeUnits) {
    crc ^= c << 8;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}
