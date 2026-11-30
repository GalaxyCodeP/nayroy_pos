/// CSV parser that supports quoted fields, commas inside quotes, and escaped quotes.
List<List<String>> parseCsv(String source) {
  source = source.replaceFirst('\uFEFF', '');
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '"') {
      if (quoted && i + 1 < source.length && source[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (ch == ',' && !quoted) {
      row.add(cell.toString().trim());
      cell.clear();
    } else if ((ch == '\n' || ch == '\r') && !quoted) {
      if (ch == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
      row.add(cell.toString().trim());
      cell.clear();
      if (row.any((v) => v.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  row.add(cell.toString().trim());
  if (row.any((v) => v.isNotEmpty)) rows.add(row);
  return rows;
}

/// Normalizes a CSV header: lowercase, no spaces, no "(...)" / "[...]" hints.
String normalizeCsvHeader(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
    .replaceAll(RegExp(r'\s*\[[^\]]*\]'), '')
    .replaceAll(RegExp(r'\s+'), '');

/// Encodes rows into an RFC 4180 CSV string.
String encodeCsv(List<List<String>> rows) {
  return rows.map((row) => row.map(_escapeCsvCell).join(',')).join('\r\n');
}

String _escapeCsvCell(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
