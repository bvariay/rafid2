import 'package:flutter/material.dart';

import '../db.dart';
import '../fmt.dart';
import '../widgets.dart';
import 'receipt.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  List<Map<String, Object?>> _rows = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.salesList();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final err = Theme.of(context).colorScheme.error;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('سجل الفواتير', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                      ? const Center(child: Text('لا توجد فواتير بعد'))
                      : ListView.separated(
                          itemCount: _rows.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final s = _rows[i];
                            final credit = s['method'] == 'credit';
                            final returned = (s['returned'] as num).toDouble();
                            return ListTile(
                              leading: CircleAvatar(
                                child: Text('${s['id']}', style: const TextStyle(fontSize: 12)),
                              ),
                              title: Text(money(s['total'] as num)),
                              subtitle: Text(
                                '${shortDate(s['created_at'])}'
                                '${s['customer_name'] != null ? '  |  ${s['customer_name']}' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (returned > 0)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 12),
                                      child: Text('مرتجع ${money(returned)}', style: TextStyle(color: err)),
                                    ),
                                  Chip(label: Text(credit ? 'آجل' : 'نقدي')),
                                ],
                              ),
                              onTap: () async {
                                await showReceipt(context, s['id'] as int);
                                _load();
                              },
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
