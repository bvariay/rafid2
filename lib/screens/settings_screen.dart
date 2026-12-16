import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../widgets.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _currency;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: AppState.storeName.value);
    _currency = TextEditingController(text: AppState.currency.value);
  }

  @override
  void dispose() {
    _name.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = result?.files.single.path;
    if (path != null) await AppState.save(logo: path);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _backup() async {
    final path = Db.dbPath;
    if (path == null) return;
    final d = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name = 'rafid-backup-${d.year}${two(d.month)}${two(d.day)}-${two(d.hour)}${two(d.minute)}.db';
    try {
      final target = await FilePicker.platform.saveFile(dialogTitle: 'حفظ النسخة الاحتياطية', fileName: name);
      if (target == null) return;
      await File(path).copy(target);
      if (mounted) _snack('تم حفظ النسخة الاحتياطية');
    } catch (e) {
      if (mounted) _snack('تعذر النسخ الاحتياطي: $e');
    }
  }

  Future<void> _restore() async {
    final path = Db.dbPath;
    if (path == null) return;
    try {
      final result = await FilePicker.platform.pickFiles(dialogTitle: 'اختر ملف النسخة الاحتياطية');
      final src = result?.files.single.path;
      if (src == null) return;
      final header = await File(src).openRead(0, 16).first;
      final magic = 'SQLite format 3\u0000'.codeUnits;
      var valid = header.length == 16;
      for (var i = 0; valid && i < 16; i++) {
        if (header[i] != magic[i]) valid = false;
      }
      if (!valid) {
        if (mounted) _snack('الملف ليس نسخة احتياطية صالحة');
        return;
      }
      if (!mounted) return;
      final ok = await confirmDialog(context, 'استعادة النسخة؟',
          'سيتم استبدال كل البيانات الحالية بمحتوى النسخة، ثم يُغلق البرنامج لتفتحه من جديد.');
      if (!ok) return;
      await Db.close();
      await File(src).copy(path);
      exit(0);
    } catch (e) {
      if (mounted) _snack('تعذرت الاستعادة: $e');
    }
  }

  Future<void> _save() async {
    await AppState.save(name: _name.text.trim(), cur: _currency.text.trim());
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الحفظ')));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            children: [
              Text('إعدادات المتجر', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'اسم المتجر', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _currency,
                decoration: const InputDecoration(labelText: 'رمز العملة', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickLogo,
                icon: const Icon(Icons.image),
                label: const Text('اختيار الشعار'),
              ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _save, child: const Text('حفظ')),
              const SizedBox(height: 28),
              Text('النسخ الاحتياطي', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text('يحوي الملف كل بيانات المتجر بدون تشفير، احفظه في مكان آمن.'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                        onPressed: _backup, icon: const Icon(Icons.download), label: const Text('نسخ احتياطي')),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _restore, icon: const Icon(Icons.upload), label: const Text('استعادة')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
