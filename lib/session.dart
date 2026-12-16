import 'package:flutter/foundation.dart';

class AppUser {
  final int id;
  final String name;
  final String role;
  const AppUser(this.id, this.name, this.role);
}

/// Who is logged in and what they may open.
class Session {
  static final user = ValueNotifier<AppUser?>(null);

  static const roleLabels = {
    'owner': 'مالك',
    'cashier': 'كاشير',
    'storekeeper': 'أمين مخزن',
  };

  static const _permissions = <String, Set<String>>{
    'owner': {'sales', 'products', 'customers', 'suppliers', 'invoices', 'cashbox', 'reports', 'users', 'settings'},
    'cashier': {'sales', 'customers', 'invoices', 'cashbox'},
    'storekeeper': {'products', 'suppliers'},
  };

  static bool can(String page) {
    final role = user.value?.role;
    if (role == null) return false;
    return _permissions[role]?.contains(page) ?? false;
  }

  /// Returns are limited to the owner.
  static bool get canReturn => user.value?.role == 'owner';
}
