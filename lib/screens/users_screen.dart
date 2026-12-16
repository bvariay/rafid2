import 'package:flutter/material.dart';

import '../db.dart';
import '../security.dart';
import '../session.dart';
import '../widgets.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Map<String, Object?>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.users();
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _add() async {
    final name = TextEditingController();
    final pin = TextEditingController();
    String role = 'cashier';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('مستخدم جديد'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'الاسم', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: role,
                  decoration: const InputDecoration(labelText: 'الدور', border: OutlineInputBorder()),
                  items: [
                    for (final e in Session.roleLabels.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setLocal(() => role = v ?? 'cashier'),
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: pin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'PIN (4 أرقام على الأقل)', border: OutlineInputBorder())),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isEmpty || pin.text.trim().length < 4) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await Db.addUser(name.text.trim(), role, PinHash.create(pin.text.trim()));
      _load();
    }
  }

  Future<void> _changePin(Map<String, Object?> u) async {
    final pin = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('تغيير PIN: ${u['name']}'),
        content: TextField(
          controller: pin,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'PIN جديد', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (pin.text.trim().length < 4) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await Db.setUserPin(u['id'] as int, PinHash.create(pin.text.trim()));
      _snack('تم تغيير PIN');
    }
  }

  Future<void> _delete(Map<String, Object?> u) async {
    if (u['id'] == Session.user.value?.id) {
      _snack('لا يمكنك حذف حسابك الحالي');
      return;
    }
    if (u['role'] == 'owner' && await Db.ownerCount() <= 1) {
      _snack('يجب أن يبقى مالك واحد على الأقل');
      return;
    }
    if (await confirmDialog(context, 'حذف المستخدم؟', u['name'] as String)) {
      await Db.deleteUser(u['id'] as int);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('المستخدمون والصلاحيات', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              FilledButton.icon(
                  onPressed: _add, icon: const Icon(Icons.person_add), label: const Text('مستخدم جديد')),
            ],
          ),
          const SizedBox(height: 8),
          const Text('المالك: كل الصلاحيات. الكاشير: البيع والزبائن والفواتير والصندوق. أمين المخزن: الأصناف والموردون.'),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              child: ListView.separated(
                itemCount: _rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final u = _rows[i];
                  return ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(u['name'] as String),
                    subtitle: Text(Session.roleLabels[u['role']] ?? '${u['role']}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(onPressed: () => _changePin(u), child: const Text('تغيير PIN')),
                        IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(u)),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
