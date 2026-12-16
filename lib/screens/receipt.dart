import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../app_state.dart';
import '../db.dart';
import '../fmt.dart';
import '../session.dart';
import '../widgets.dart';

/// Shows the invoice with print (PDF) and return actions.
Future<void> showReceipt(BuildContext context, int saleId) {
  return showDialog<void>(context: context, builder: (_) => _ReceiptDialog(saleId: saleId));
}

class _ReceiptDialog extends StatefulWidget {
  final int saleId;
  const _ReceiptDialog({required this.saleId});

  @override
  State<_ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<_ReceiptDialog> {
  final _boundaryKey = GlobalKey();
  Map<String, Object?>? _sale;
  List<Map<String, Object?>> _items = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sale = await Db.saleById(widget.saleId);
    final items = await Db.saleItems(widget.saleId);
    if (!mounted) return;
    setState(() {
      _sale = sale;
      _items = items;
    });
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _export({required bool a4}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final boundary = _boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final Uint8List bytes = data!.buffer.asUint8List();

      final doc = pw.Document();
      final img = pw.MemoryImage(bytes);
      if (a4) {
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => pw.Align(
            alignment: pw.Alignment.topCenter,
            child: pw.Image(img, width: 320),
          ),
        ));
      } else {
        final w = 80 * PdfPageFormat.mm;
        final h = w * image.height / image.width;
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat(w, h, marginAll: 0),
          build: (_) => pw.Image(img, fit: pw.BoxFit.fill),
        ));
      }

      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'Rafid', 'receipts'));
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, 'invoice_${widget.saleId}_${a4 ? 'A4' : '80mm'}.pdf'));
      await file.writeAsBytes(await doc.save());
      await _open(file.path);
      if (mounted) _snack('تم الحفظ: ${file.path}');
    } catch (e) {
      if (mounted) _snack('تعذر إنشاء الملف: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String path) async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [path]);
      }
    } catch (_) {
      // The file is saved anyway; its path is shown in the message.
    }
  }

  Future<void> _return() async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _ReturnDialog(saleId: widget.saleId),
    );
    if (done == true) {
      await _load();
      if (mounted) _snack('تم تسجيل المرتجع');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = _sale;
    return AlertDialog(
      title: Text('فاتورة #${widget.saleId}'),
      content: sale == null
          ? const SizedBox(width: 340, height: 120, child: Center(child: CircularProgressIndicator()))
          : SizedBox(
              width: 340,
              child: SingleChildScrollView(
                child: RepaintBoundary(
                  key: _boundaryKey,
                  child: _ReceiptView(sale: sale, items: _items),
                ),
              ),
            ),
      actionsOverflowButtonSpacing: 6,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
        if (sale != null && Session.canReturn)
          OutlinedButton.icon(
              onPressed: _busy ? null : _return,
              icon: const Icon(Icons.undo),
              label: const Text('مرتجع')),
        if (sale != null)
          OutlinedButton.icon(
              onPressed: _busy ? null : () => _export(a4: true),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('PDF A4')),
        if (sale != null)
          FilledButton.icon(
              onPressed: _busy ? null : () => _export(a4: false),
              icon: const Icon(Icons.print),
              label: Text(_busy ? 'جارٍ الإنشاء...' : 'PDF 80 ملم')),
      ],
    );
  }
}

class _ReceiptView extends StatelessWidget {
  final Map<String, Object?> sale;
  final List<Map<String, Object?>> items;
  const _ReceiptView({required this.sale, required this.items});

  @override
  Widget build(BuildContext context) {
    final discount = (sale['discount'] as num).toDouble();
    final total = (sale['total'] as num).toDouble();
    final returned = (sale['returned'] as num).toDouble();
    final subtotal = total + discount;
    final logo = AppState.logoPath.value;
    final hasLogo = logo.isNotEmpty && File(logo).existsSync();
    final credit = sale['method'] == 'credit';

    Widget row(String a, String b, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(a, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
              Text(b, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
            ],
          ),
        );

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(14),
      child: DefaultTextStyle(
        style: const TextStyle(color: Colors.black, fontSize: 13, height: 1.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasLogo)
              Center(child: Image.file(File(logo), width: 56, height: 56, fit: BoxFit.contain))
            else
              const Center(child: RafidMark(size: 44)),
            const SizedBox(height: 6),
            Center(
              child: Text(AppState.storeName.value,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 6),
            Center(child: Text('فاتورة رقم ${sale['id']}')),
            Center(child: Text(shortDate(sale['created_at']))),
            if (sale['customer_name'] != null) Center(child: Text('الزبون: ${sale['customer_name']}')),
            const Divider(color: Colors.black54, height: 18),
            for (final it in items) ...[
              Text('${it['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              row('${qtyText(it['qty'] as num)} × ${money(it['price'] as num)}',
                  money((it['qty'] as num) * (it['price'] as num))),
              const SizedBox(height: 4),
            ],
            const Divider(color: Colors.black54, height: 18),
            row('المجموع', money(subtotal)),
            if (discount > 0) row('الخصم', '-${money(discount)}'),
            row('الإجمالي', money(total), bold: true),
            row('الدفع', credit ? 'آجل' : 'نقدي'),
            if (returned > 0) row('مرتجعات', '-${money(returned)}'),
            const Divider(color: Colors.black54, height: 18),
            const Center(child: Text('شكراً لزيارتكم')),
          ],
        ),
      ),
    );
  }
}

class _ReturnDialog extends StatefulWidget {
  final int saleId;
  const _ReturnDialog({required this.saleId});

  @override
  State<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends State<_ReturnDialog> {
  List<Map<String, Object?>> _lines = [];
  final Map<int, double> _qty = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Db.saleReturnable(widget.saleId);
    if (!mounted) return;
    setState(() {
      _lines = rows.where((r) => (r['remaining'] as num) > 0).toList();
      _loaded = true;
    });
  }

  double get _refund {
    double total = 0;
    for (final l in _lines) {
      total += (_qty[l['product_id'] as int] ?? 0) * (l['price'] as num).toDouble();
    }
    return total;
  }

  Future<void> _save() async {
    if (_saving) return;
    final lines = <Map<String, Object?>>[];
    for (final l in _lines) {
      final q = _qty[l['product_id'] as int] ?? 0;
      if (q > 0) {
        lines.add({
          'product_id': l['product_id'],
          'name': l['name'],
          'qty': q,
          'price': l['price'],
          'cost': l['cost'],
        });
      }
    }
    if (lines.isEmpty) return;
    setState(() => _saving = true);
    await Db.saveReturn(widget.saleId, lines);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('مرتجع من فاتورة #${widget.saleId}'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : _lines.isEmpty
                ? const Center(child: Text('لا توجد كميات متاحة للإرجاع'))
                : Column(
                    children: [
                      Expanded(
                        child: ListView(
                          children: [
                            for (final l in _lines)
                              ListTile(
                                title: Text('${l['name']}'),
                                subtitle: Text(
                                    'المتاح: ${qtyText(l['remaining'] as num)}  |  ${money(l['price'] as num)}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove_circle_outline),
                                      onPressed: () => setState(() {
                                        final id = l['product_id'] as int;
                                        final cur = _qty[id] ?? 0;
                                        if (cur > 0) _qty[id] = cur - 1;
                                      }),
                                    ),
                                    SizedBox(
                                        width: 32,
                                        child: Center(
                                            child: Text(qtyText(_qty[l['product_id'] as int] ?? 0)))),
                                    IconButton(
                                      icon: const Icon(Icons.add_circle_outline),
                                      onPressed: () => setState(() {
                                        final id = l['product_id'] as int;
                                        final cur = _qty[id] ?? 0;
                                        if (cur + 1 <= (l['remaining'] as num).toDouble()) {
                                          _qty[id] = cur + 1;
                                        }
                                      }),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Text('مبلغ المرتجع: ${money(_refund)}',
                          style: Theme.of(context).textTheme.titleMedium),
                    ],
                  ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(
          onPressed: (_saving || _refund <= 0) ? null : _save,
          child: Text(_saving ? 'جارٍ الحفظ...' : 'تأكيد المرتجع'),
        ),
      ],
    );
  }
}
