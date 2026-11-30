import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'csv_utils.dart';
import 'database.dart';
import 'models.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});
  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  List<ProductCategory> _categories = [];
  bool _importing = false;
  bool _exporting = false;
  bool get _busy => _importing || _exporting;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final rows = await AppDatabase.instance.categories();
    if (mounted) setState(() => _categories = rows);
  }

  Future<void> _edit([ProductCategory? category]) async {
    final controller = TextEditingController(text: category?.name ?? '');
    String? error;
    final name = await showDialog<String>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, setS) => AlertDialog(
        title: Text(category == null ? 'สร้างหมวดหมู่' : 'แก้ไขหมวดหมู่'),
        content: SizedBox(width: 360, child: TextField(
          controller: controller, autofocus: true, maxLength: 50,
          decoration: InputDecoration(labelText: 'ชื่อหมวดหมู่', errorText: error),
          onSubmitted: (v) { if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim()); },
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
          FilledButton(onPressed: () {
            if (controller.text.trim().isEmpty) { setS(() => error = 'กรุณาระบุชื่อหมวดหมู่'); return; }
            Navigator.pop(ctx, controller.text.trim());
          }, child: const Text('บันทึก')),
        ],
      )));
    if (name == null || name.trim().isEmpty) return;
    try {
      await AppDatabase.instance.saveCategory(ProductCategory(id: category?.id, name: name.trim()));
      await _load();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ชื่อหมวดหมู่นี้มีอยู่แล้ว')));
    }
  }

  Future<void> _delete(ProductCategory category) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('ลบหมวดหมู่?'),
      content: Text('ต้องการลบ “${category.name}” ใช่ไหม? สินค้าเดิมจะไม่ถูกลบ แต่จะไม่มีหมวดหมู่'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ลบ')),
      ],
    ));
    if (ok == true) { await AppDatabase.instance.deleteCategory(category.id!); await _load(); }
  }

  Future<void> _importCsv() async {
    if (_importing) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
        dialogTitle: 'เลือกไฟล์ CSV หมวดหมู่',
      );
      if (!mounted || files.isEmpty) return;
      final file = files.single;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final rows = parseCsv(utf8.decode(bytes, allowMalformed: true));
      if (rows.isEmpty) {
        messenger.showSnackBar(SnackBar(content: const Text('ไฟล์ว่างเปล่า'), backgroundColor: Colors.red.shade700));
        return;
      }

      // หาคอลัมน์ชื่อหมวดหมู่จากหัวตาราง; ถ้าไม่มีหัวตาราง ใช้คอลัมน์แรกทุกแถว
      const headerNames = ['category', 'categories', 'name', 'categoryname', 'หมวดหมู่', 'ชื่อหมวดหมู่', 'ประเภท', 'ประเภทสินค้า'];
      final headers = rows.first.map(normalizeCsvHeader).toList();
      var column = headers.indexWhere(headerNames.contains);
      var dataRows = rows;
      if (column >= 0) {
        dataRows = rows.skip(1).toList();
      } else {
        column = 0;
      }

      final seen = <String>{};
      final names = <String>[];
      var tooLong = 0;
      for (final r in dataRows) {
        final name = column < r.length ? r[column].trim() : '';
        if (name.isEmpty) continue;
        if (name.length > 50) { tooLong++; continue; }
        if (seen.add(name.toLowerCase())) names.add(name);
      }
      if (names.isEmpty) {
        messenger.showSnackBar(SnackBar(content: const Text('ไม่พบชื่อหมวดหมู่ในไฟล์'), backgroundColor: Colors.red.shade700));
        return;
      }

      final existing = {for (final c in _categories) c.name.trim().toLowerCase()};
      final newCount = names.where((n) => !existing.contains(n.toLowerCase())).length;
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('นำเข้าหมวดหมู่จาก CSV'),
          content: Text('ไฟล์: ${file.name}\nพบหมวดหมู่ ${names.length} รายการ\n'
              'เพิ่มใหม่ได้ $newCount รายการ (ชื่อที่มีอยู่แล้วจะถูกข้าม)\n\n'
              'รูปแบบไฟล์: คอลัมน์ Category / Name / หมวดหมู่ หรือใส่ชื่อหมวดหมู่ในคอลัมน์แรก บรรทัดละ 1 รายการ'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('ยกเลิก')),
            FilledButton(onPressed: newCount == 0 ? null : () => Navigator.pop(ctx, true), child: const Text('นำเข้า')),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;

      setState(() => _importing = true);
      final added = await AppDatabase.instance.insertCategories(names);
      await _load();
      messenger.showSnackBar(SnackBar(content: Text(
        'นำเข้าหมวดหมู่แล้ว: เพิ่มใหม่ $added รายการ, ข้าม ${names.length - added} รายการ'
        '${tooLong > 0 ? ', ชื่อยาวเกิน 50 ตัวอักษร $tooLong รายการ' : ''}',
      )));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('นำเข้าไม่สำเร็จ: $e'), backgroundColor: Colors.red.shade700));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _exportCsv() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final categories = await AppDatabase.instance.categories();
      if (!mounted) return;
      if (categories.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('ยังไม่มีหมวดหมู่ให้ส่งออก')));
        return;
      }
      final rows = <List<String>>[
        ['Category'],
        for (final c in categories) [c.name],
      ];
      final csv = '\uFEFF${encodeCsv(rows)}';
      final bytes = Uint8List.fromList(utf8.encode(csv));
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'ส่งออกไฟล์ CSV หมวดหมู่',
        fileName: 'nayroy_categories.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: bytes,
      );
      if (!mounted || savedPath == null) return;
      messenger.showSnackBar(SnackBar(content: Text('ส่งออกหมวดหมู่ ${categories.length} รายการเรียบร้อย')));
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('ส่งออกไม่สำเร็จ: $e'), backgroundColor: Colors.red.shade700));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('หมวดหมู่สินค้า'), actions: [
      TextButton.icon(
        onPressed: _busy ? null : _exportCsv,
        icon: _exporting
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.file_download_outlined),
        label: Text(_exporting ? 'กำลังส่งออก...' : 'ส่งออก CSV'),
      ),
      TextButton.icon(
        onPressed: _busy ? null : _importCsv,
        icon: _importing
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.file_upload_outlined),
        label: Text(_importing ? 'กำลังนำเข้า...' : 'นำเข้า CSV'),
      ),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Center(child: Text('${_categories.length} หมวดหมู่'))),
    ]),
    floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('สร้างหมวดหมู่')),
    body: _categories.isEmpty ? const Center(child: Text('ยังไม่มีหมวดหมู่ กด “สร้างหมวดหมู่” เพื่อเริ่มต้น')) :
      ListView.separated(
        itemCount: _categories.length, separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) { final c = _categories[i]; return ListTile(
          leading: const CircleAvatar(child: Icon(Icons.category)),
          title: Text(c.name),
          trailing: Wrap(spacing: 4, children: [
            IconButton(tooltip: 'แก้ไข', onPressed: () => _edit(c), icon: const Icon(Icons.edit_outlined)),
            IconButton(tooltip: 'ลบ', onPressed: () => _delete(c), icon: const Icon(Icons.delete_outline, color: Colors.red)),
          ]),
        ); },
      ),
  );
}
