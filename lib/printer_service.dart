import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'models.dart';
import 'printer_connection.dart';
export 'printer_connection.dart' show PrinterException;

class _RLine {
  final String left;
  final String right;
  final bool bold;
  final double scale;
  final TextAlign align;
  final bool divider;
  const _RLine(
    this.left, {
    this.right = '',
    this.bold = false,
    this.scale = 1,
    this.align = TextAlign.left,
  }) : divider = false;
  const _RLine.divider()
    : left = '',
      right = '',
      bold = false,
      scale = 1,
      align = TextAlign.left,
      divider = true;
}

/// Thai glyphs rendered to raster; requires ESC/POS GS v 0 support.
class PrinterService extends PrinterConnection {
  PrinterService(super.settings, {super.transport});

  Future<void> printReceipt(
    Sale sale,
    List<SaleItem> items, {
    bool openDrawer = false,
  }) => exclusive(() async {
    final bytes = <int>[
      ..._init,
      if (openDrawer && settings.drawerSupported) ..._kick,
      ...await _rasterize(_receiptLines(sale, items), logoPath: settings.logoPath),
      ..._feedCut,
    ];
    await send(bytes);
  });

  Future<void> openDrawer() => exclusive(() async {
    if (!settings.drawerSupported) {
      throw PrinterException('ยังไม่ได้เปิดใช้ฮาร์ดแวร์ลิ้นชักในหน้าตั้งค่า');
    }
    await send([..._init, ..._kick]);
  });

  Future<void> testPrint() => exclusive(() async {
    final lines = [
      _RLine(
        settings.shopName,
        bold: true,
        scale: 1.3,
        align: TextAlign.center,
      ),
      const _RLine('ทดสอบเครื่องพิมพ์ / Printer test', align: TextAlign.center),
      const _RLine.divider(),
      const _RLine('สวัสดี ภาษาไทย น้ำ ปุ๋ย กุ้ง'),
      _RLine(DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now())),
      const _RLine('นมสด 1 ลิตร', right: '45.00'),
      const _RLine('ไข่ไก่ เบอร์ 2 (แผง)', right: '120.00'),
      const _RLine.divider(),
      const _RLine('รวม', right: '165.00', bold: true),
    ];
    final bytes = [..._init, ...await _rasterize(lines, logoPath: settings.logoPath), ..._feedCut];
    await send(bytes);
  });

  // ---------- ESC/POS ----------

  static const _init = [0x1B, 0x40];
  // ESC p: send only the configured drawer pin.
  List<int> get _kick => [0x1B, 0x70, settings.drawerPin5 ? 1 : 0, 0x19, 0xFA];
  // เลื่อนกระดาษ 4 บรรทัด แล้วตัด
  List<int> get _feedCut => [
    0x1B,
    0x64,
    0x04,
    if (settings.cutterSupported) ...[0x1D, 0x56, 0x42, 0x00],
  ];

  List<_RLine> _receiptLines(Sale sale, List<SaleItem> items) {
    final f = DateFormat('dd/MM/yyyy HH:mm');
    String m(int v) => money(v, always2: true);
    return [
      _RLine(
        settings.shopName,
        bold: true,
        scale: 1.35,
        align: TextAlign.center,
      ),
      if (settings.address.isNotEmpty)
        _RLine(settings.address, scale: 0.85, align: TextAlign.center),
      if (settings.phone.isNotEmpty)
        _RLine('โทร ${settings.phone}', scale: 0.85, align: TextAlign.center),
      // เว้น 2 บรรทัดใต้เบอร์โทร
      for (var i = 0; i < 2; i++) const _RLine(' '),
      const _RLine.divider(),
      _RLine('ใบเสร็จรับเงิน #${sale.receiptNo}', bold: true),
      _RLine(f.format(sale.createdAt), scale: 0.9),
      const _RLine.divider(),
      for (var i = 0; i < items.length; i++) ...[
        _RLine(items[i].name),
        _RLine('   ${items[i].qty} x ${m(items[i].price)}', right: m(items[i].total), scale: 0.9),
        if (i < items.length - 1) const _RLine(' '),
      ],
      // ท้ายรายการสินค้าเว้น 1 บรรทัด
      const _RLine(' '),
      const _RLine.divider(),
      if (sale.discount > 0) ...[
        _RLine('รวมเงิน', right: m(sale.subtotal)),
        _RLine('ส่วนลด', right: '-${m(sale.discount)}'),
      ],
      _RLine('รวมทั้งสิ้น', right: m(sale.total), bold: true, scale: 1.3),
      _RLine(sale.methodLabel, right: m(sale.received)),
      if (sale.method == 'cash') _RLine('เงินทอน', right: m(sale.change)),
      const _RLine.divider(),
      if (settings.footer.isNotEmpty)
        _RLine(settings.footer, align: TextAlign.center),
    ];
  }

  Future<List<int>> _rasterize(List<_RLine> lines, {String? logoPath}) async {
    final w = settings.paperDots;
    final base = w > 400 ? 26.0 : 22.0;
    final draws = <void Function(Canvas)>[];
    double y = 6;

    ui.Image? logoImage;
    if (logoPath != null && logoPath.isNotEmpty) {
      final f = File(logoPath);
      if (await f.exists()) {
        try {
          final bytes = await f.readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          logoImage = frame.image;
        } catch (_) {}
      }
    }

    if (logoImage != null) {
      final maxLogoW = w * 0.75;
      const maxLogoH = 240.0;
      final imgW = logoImage.width.toDouble();
      final imgH = logoImage.height.toDouble();
      final scale = math.min(maxLogoW / imgW, maxLogoH / imgH);
      final targetW = (imgW * scale).roundToDouble();
      final targetH = (imgH * scale).roundToDouble();
      final logoX = ((w - targetW) / 2.0).roundToDouble();
      final logoY = y.roundToDouble();
      // ตัดขอบรอบนอก 1.5 พิกเซลเพื่อกำจัดเส้นขอบที่ติดมาจากภาพต้นฉบับ (เช่น รูปแคปหน้าจอ หรือขอบ compression)
      const inset = 1.5;
      final srcRect = (imgW > 6 && imgH > 6)
          ? Rect.fromLTWH(inset, inset, imgW - inset * 2, imgH - inset * 2)
          : Rect.fromLTWH(0, 0, imgW, imgH);
      draws.add((c) {
        c.drawImageRect(
          logoImage!,
          srcRect,
          Rect.fromLTWH(logoX, logoY, targetW, targetH),
          Paint()
            ..isAntiAlias = true
            ..filterQuality = FilterQuality.medium,
        );
      });
      y += targetH + 12;
    }

    for (final l in lines) {
      if (l.divider) {
        final yy = y + 5;
        draws.add(
          (c) => c.drawLine(
            Offset(0, yy),
            Offset(w.toDouble(), yy),
            Paint()
              ..color = Colors.black
              ..strokeWidth = 2,
          ),
        );
        y += 12;
        continue;
      }
      final style = TextStyle(
        color: Colors.black,
        fontSize: base * l.scale,
        fontWeight: l.bold ? FontWeight.w800 : FontWeight.w500,
        height: 1.25,
      );
      final yy = y;
      if (l.right.isNotEmpty) {
        final rp = TextPainter(
          text: TextSpan(text: l.right, style: style),
          textDirection: ui.TextDirection.ltr,
        )..layout();
        final lp = TextPainter(
          text: TextSpan(text: l.left, style: style),
          textDirection: ui.TextDirection.ltr,
        )..layout(maxWidth: math.max(40, w - rp.width - 12));
        draws.add((c) {
          lp.paint(c, Offset(0, yy));
          rp.paint(c, Offset(w - rp.width, yy));
        });
        y += math.max(lp.height, rp.height);
      } else {
        final tp = TextPainter(
          text: TextSpan(text: l.left, style: style),
          textAlign: l.align,
          textDirection: ui.TextDirection.ltr,
        )..layout(minWidth: w.toDouble(), maxWidth: w.toDouble());
        draws.add((c) => tp.paint(c, Offset(0, yy)));
        y += tp.height;
      }
    }

    final h = (y + 12).ceil();
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = Colors.white,
    );
    for (final d in draws) {
      d(canvas);
    }
    final picture = rec.endRecording();
    final img = await picture.toImage(w, h);
    picture.dispose();
    logoImage?.dispose();
    final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    final px = bd!.buffer.asUint8List();
    img.dispose();

    final bpr = w ~/ 8;
    const band = 192;
    final out = <int>[];
    for (var y0 = 0; y0 < h; y0 += band) {
      final bh = math.min(band, h - y0);
      out.addAll([
        0x1D, 0x76, 0x30, 0x00, // GS v 0
        bpr & 0xFF, (bpr >> 8) & 0xFF,
        bh & 0xFF, (bh >> 8) & 0xFF,
      ]);
      for (var row = y0; row < y0 + bh; row++) {
        for (var xb = 0; xb < bpr; xb++) {
          var byte = 0;
          for (var bit = 0; bit < 8; bit++) {
            final i = (row * w + xb * 8 + bit) * 4;
            // ถ้าพิกเซลโปร่งแสง ให้เป็นสีขาวเสมอ
            final a = px[i + 3];
            if (a < 128) continue;
            final lum =
                (px[i] * 299 + px[i + 1] * 587 + px[i + 2] * 114) ~/ 1000;
            // ใช้ threshold 135 เพื่อป้องกันขอบเงาจางๆ / artifact ของภาพกลายเป็นเส้นดำ
            if (lum < 135) byte |= 0x80 >> bit;
          }
          out.add(byte);
        }
      }
    }
    return out;
  }

  // ---------- ส่งข้อมูลไปเครื่องพิมพ์ ----------
}
