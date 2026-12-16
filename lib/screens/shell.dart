import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../session.dart';
import '../widgets.dart';
import 'cashbox_screen.dart';
import 'customers_screen.dart';
import 'invoices_screen.dart';
import 'products_screen.dart';
import 'reports_screen.dart';
import 'sales_screen.dart';
import 'settings_screen.dart';
import 'suppliers_screen.dart';
import 'users_screen.dart';

class _NavPage {
  final String id;
  final IconData icon;
  final String label;
  final Widget Function(Key key) build;
  const _NavPage(this.id, this.icon, this.label, this.build);
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  static final List<_NavPage> _all = [
    _NavPage('sales', Icons.point_of_sale, 'البيع', (k) => const SalesScreen()),
    _NavPage('products', Icons.inventory_2, 'الأصناف', (k) => ProductsScreen(key: k)),
    _NavPage('customers', Icons.people, 'الزبائن', (k) => CustomersScreen(key: k)),
    _NavPage('suppliers', Icons.local_shipping, 'الموردون', (k) => SuppliersScreen(key: k)),
    _NavPage('invoices', Icons.receipt_long, 'الفواتير', (k) => InvoicesScreen(key: k)),
    _NavPage('cashbox', Icons.account_balance_wallet, 'الصندوق', (k) => CashboxScreen(key: k)),
    _NavPage('reports', Icons.bar_chart, 'التقارير', (k) => ReportsScreen(key: k)),
    _NavPage('users', Icons.admin_panel_settings, 'المستخدمون', (k) => UsersScreen(key: k)),
    _NavPage('settings', Icons.settings, 'الإعدادات', (k) => const SettingsScreen()),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = _all.where((p) => Session.can(p.id)).toList();
    if (pages.isEmpty) {
      return const Scaffold(body: Center(child: Text('لا توجد صلاحيات لهذا الحساب')));
    }
    if (_index >= pages.length) _index = 0;
    final user = Session.user.value;

    return Scaffold(
      body: Row(
        children: [
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: (i) => setState(() => _index = i),
                    labelType: NavigationRailLabelType.all,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: _Brand(),
                    ),
                    trailing: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: SizedBox(
                        width: 90,
                        child: Column(
                          children: [
                            Text(user?.name ?? '',
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelMedium),
                            Text(Session.roleLabels[user?.role] ?? '',
                                style: Theme.of(context).textTheme.labelSmall),
                            IconButton(
                              tooltip: 'تسجيل الخروج',
                              icon: const Icon(Icons.logout),
                              onPressed: () => Session.user.value = null,
                            ),
                          ],
                        ),
                      ),
                    ),
                    destinations: [
                      for (final p in pages)
                        NavigationRailDestination(icon: Icon(p.icon), label: Text(p.label)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: pages[_index].build(ValueKey('${pages[_index].id}$_index'))),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppState.logoPath,
      builder: (context, logo, _) => ValueListenableBuilder<String>(
        valueListenable: AppState.storeName,
        builder: (context, name, _) {
          final hasLogo = logo.isNotEmpty && File(logo).existsSync();
          return SizedBox(
            width: 96,
            child: Column(
              children: [
                if (hasLogo)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(File(logo), width: 56, height: 56, fit: BoxFit.cover),
                  )
                else
                  const RafidMark(size: 56),
                const SizedBox(height: 6),
                Text(name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium),
              ],
            ),
          );
        },
      ),
    );
  }
}
