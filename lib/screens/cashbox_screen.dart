import 'package:flutter/material.dart';

import '../db.dart';
import '../fmt.dart';
import '../session.dart';
import '../widgets.dart';

/// Cash drawer reconciliation: expected cash since the last closing vs counted cash.
class CashboxScreen extends StatefulWidget {
  const CashboxScreen({super.key});

  @override
  State<CashboxScreen> createState() => _CashboxScreenState();
}

class _CashboxScreenState extends State<CashboxScreen> {
  final _opening = TextEditingController(text: '0');
  final _counted = TextEditingController();
  final _note = TextEditingController();
  Map<String, double> _sum = {};
  List<Map<String, Object?>> _history = [];
  String _since = DateTime(2000).toIso8601String();
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _opening.dispose();
    _counted.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final last = await Db.lastShift();
    final since = last == null ? DateTime(2000).toIso8601String() : last['closed_at'] as String;
    final sum = await Db.shiftSummary(since);
    final history = await Db.shifts();
    if (!mounted) return;
    setState(() {
      _since = since;
      _sum = sum;
      _history = history;
      _opening.text = last == null ? '0' : '${last['counted_cash']}';
      _counted.clear();
      _note.clear();
      _loaded = true;
    });
  }

  double get _openingValue => double.tryParse(_opening.text.trim()) ?? 0;
  double get _expected =>
      _openingValue +
      (_sum['cashSales'] ?? 0) -
      (_sum['cashReturns'] ?? 0) +
      (_sum['customerPayments'] ?? 0) -
      (_sum['purchasesPaid'] ?? 0) -
      (_sum['supplierPayments'] ?? 0);

  Future<void> _close() async {
    if (_saving) return;
    final counted = double.tryParse(_counted.text.trim());
    if (counted == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل المبلغ الفعلي في الصندوق')));
      return;
    }
    final diff = counted - _expected;
    final ok = await confirmDialog(context, 'إقفال الصندوق؟',
        'المتوقع: ${money(_expected)}\nالفعلي: ${money(counted)}\nالفرق: ${money(diff)}');
    if (!ok) return;
    setState(() => _saving = true);
    await Db.saveShift(
      userName: Session.user.value?.name ?? '-',
      openedAt: _since,
      opening: _openingValue,
      expected: _expected,
      counted: counted,
      note: _note.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    await _load();
  }

  Widget _line(String label, double v, {bool minus = false, bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            Text('${minus ? '-' : ''}${money(v)}',
                style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    final scheme = Theme.of(context).colorScheme;
    final counted = double.tryParse(_counted.text.trim());
    final diff = counted == null ? null : counted - _expected;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 380,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ListView(
                  children: [
                    Text('إقفال الصندوق', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text('منذ: ${_since.startsWith('2000') ? 'البداية' : shortDate(_since)}'),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _opening,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'رصيد بداية الفترة', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 12),
                    _line('مبيعات نقدية (${(_sum['invoices'] ?? 0).toInt()} فاتورة)', _sum['cashSales'] ?? 0),
                    _line('مرتجعات نقدية', _sum['cashReturns'] ?? 0, minus: true),
                    _line('دفعات الزبائن', _sum['customerPayments'] ?? 0),
                    _line('مشتريات مدفوعة', _sum['purchasesPaid'] ?? 0, minus: true),
                    _line('دفعات للموردين', _sum['supplierPayments'] ?? 0, minus: true),
                    const Divider(),
                    _line('المتوقع في الصندوق', _expected, bold: true),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _counted,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'المبلغ الفعلي بعد العدّ', border: OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (diff != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        diff == 0
                            ? 'الصندوق مطابق'
                            : (diff > 0 ? 'زيادة ${money(diff)}' : 'عجز ${money(-diff)}'),
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: diff == 0 ? Colors.green : scheme.error),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: _note,
                      decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _saving ? null : _close,
                      icon: const Icon(Icons.lock_clock),
                      label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('إقفال الصندوق')),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Card(
              child: _history.isEmpty
                  ? const Center(child: Text('لا توجد إقفالات سابقة'))
                  : ListView.separated(
                      itemCount: _history.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final h = _history[i];
                        final d = (h['counted_cash'] as num) - (h['expected_cash'] as num);
                        return ListTile(
                          title: Text('${h['user_name']}  —  ${shortDate(h['closed_at'])}'),
                          subtitle: Text(
                              'المتوقع ${money(h['expected_cash'] as num)}  |  الفعلي ${money(h['counted_cash'] as num)}'
                              '${h['note'] != null ? '\n${h['note']}' : ''}'),
                          trailing: Text(
                            d == 0 ? 'مطابق' : (d > 0 ? '+${money(d)}' : '-${money(-d)}'),
                            style: TextStyle(color: d == 0 ? Colors.green : scheme.error),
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
