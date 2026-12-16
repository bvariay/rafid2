import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class CartLine {
  final Map<String, Object?> product;
  double qty;
  CartLine(this.product, this.qty);

  int get productId => product['id'] as int;
  String get name => product['name'] as String;
  double get price => (product['price'] as num).toDouble();
  double get cost => (product['cost'] as num).toDouble();
  double get total => price * qty;
}

class PurchaseLine {
  final Map<String, Object?> product;
  double qty;
  double cost;
  PurchaseLine(this.product, this.qty, this.cost);

  int get productId => product['id'] as int;
  String get name => product['name'] as String;
  double get total => qty * cost;
}

class DayStats {
  final int count;
  final double total;
  final double profit;
  const DayStats(this.count, this.total, this.profit);
}

class Db {
  static Database? _db;
  static String? dbPath;

  static Future<Database> get instance async {
    final existing = _db;
    if (existing != null) return existing;
    sqfliteFfiInit();
    final dir = await getApplicationSupportDirectory();
    final path = p.join(dir.path, 'saed_pos.db');
    dbPath = path;
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(version: 4, onCreate: _create, onUpgrade: _upgrade),
    );
    _db = db;
    return db;
  }

  static Future<void> _create(Database db, int version) async {
    await db.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
    await db.execute("""
      CREATE TABLE products(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT,
        name TEXT NOT NULL,
        price REAL NOT NULL,
        cost REAL NOT NULL DEFAULT 0,
        stock REAL NOT NULL DEFAULT 0,
        unit TEXT NOT NULL DEFAULT 'قطعة',
        min_stock REAL NOT NULL DEFAULT 0
      )""");
    await db.execute("""
      CREATE TABLE sales(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        created_at TEXT NOT NULL,
        total REAL NOT NULL,
        discount REAL NOT NULL DEFAULT 0,
        method TEXT NOT NULL DEFAULT 'cash',
        customer_id INTEGER
      )""");
    await db.execute("""
      CREATE TABLE sale_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        qty REAL NOT NULL,
        price REAL NOT NULL,
        cost REAL NOT NULL
      )""");
    await _createPhase2(db);
    await _createPhase3(db);
    await _createPhase4(db);
  }

  static Future<void> _upgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE sales ADD COLUMN customer_id INTEGER');
      await _createPhase2(db);
    }
    if (oldVersion < 3) {
      await _createPhase3(db);
    }
    if (oldVersion < 4) {
      await _createPhase4(db);
    }
  }

  static Future<void> _createPhase4(Database db) async {
    await db.execute("""
      CREATE TABLE users(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        role TEXT NOT NULL,
        pin_hash TEXT NOT NULL,
        created_at TEXT NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE shifts(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        user_name TEXT NOT NULL,
        opened_at TEXT NOT NULL,
        closed_at TEXT NOT NULL,
        opening_cash REAL NOT NULL,
        expected_cash REAL NOT NULL,
        counted_cash REAL NOT NULL,
        note TEXT
      )""");
  }

  static Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static Future<void> _createPhase3(Database db) async {
    await db.execute("""
      CREATE TABLE sale_returns(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        total REAL NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE sale_return_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        qty REAL NOT NULL,
        price REAL NOT NULL,
        cost REAL NOT NULL
      )""");
  }

  static Future<void> _createPhase2(Database db) async {
    await db.execute("""
      CREATE TABLE customers(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        created_at TEXT NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE customer_payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE suppliers(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        created_at TEXT NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE purchases(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_id INTEGER,
        created_at TEXT NOT NULL,
        total REAL NOT NULL,
        paid REAL NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE purchase_items(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        purchase_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        qty REAL NOT NULL,
        cost REAL NOT NULL
      )""");
    await db.execute("""
      CREATE TABLE supplier_payments(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL
      )""");
  }

  // ---- settings ---------------------------------------------------------------
  static Future<String> getSetting(String key, String fallback) async {
    final db = await instance;
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return fallback;
    return (rows.first['value'] as String?) ?? fallback;
  }

  static Future<void> setSetting(String key, String value) async {
    final db = await instance;
    await db.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---- products ---------------------------------------------------------------
  static Future<List<Map<String, Object?>>> products({String query = '', int? limit}) async {
    final db = await instance;
    if (query.trim().isEmpty) {
      return db.query('products', orderBy: 'name', limit: limit);
    }
    final q = '%${query.trim()}%';
    return db.query('products',
        where: 'name LIKE ? OR barcode LIKE ?',
        whereArgs: [q, q],
        orderBy: 'name',
        limit: limit);
  }

  static Future<Map<String, Object?>?> byBarcode(String barcode) async {
    final db = await instance;
    final rows = await db.query('products', where: 'barcode = ?', whereArgs: [barcode.trim()], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  static Future<void> saveProduct(Map<String, Object?> values, {int? id}) async {
    final db = await instance;
    if (id == null) {
      await db.insert('products', values);
    } else {
      await db.update('products', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<bool> nameExists(String name, {int? exceptId}) async {
    final db = await instance;
    final rows = await db.query('products',
        where: exceptId == null ? 'name = ?' : 'name = ? AND id != ?',
        whereArgs: exceptId == null ? [name] : [name, exceptId],
        limit: 1);
    return rows.isNotEmpty;
  }

  static Future<void> deleteProduct(int id) async {
    final db = await instance;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> lowStock() async {
    final db = await instance;
    return db.rawQuery('SELECT * FROM products WHERE stock <= min_stock ORDER BY stock');
  }

  // ---- sales ------------------------------------------------------------------
  static Future<int> saveSale(List<CartLine> lines, double discount, String method,
      {int? customerId}) async {
    final db = await instance;
    final subtotal = lines.fold<double>(0, (s, l) => s + l.total);
    final total = (subtotal - discount).clamp(0, double.infinity).toDouble();
    return db.transaction<int>((txn) async {
      final saleId = await txn.insert('sales', {
        'created_at': DateTime.now().toIso8601String(),
        'total': total,
        'discount': discount,
        'method': method,
        'customer_id': customerId,
      });
      for (final l in lines) {
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': l.productId,
          'name': l.name,
          'qty': l.qty,
          'price': l.price,
          'cost': l.cost,
        });
        await txn.rawUpdate(
            'UPDATE products SET stock = stock - ? WHERE id = ?', [l.qty, l.productId]);
      }
      return saleId;
    });
  }

  static Future<DayStats> todayStats() async {
    final db = await instance;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toIso8601String();
    final sales = await db.rawQuery(
        'SELECT COUNT(*) AS c, COALESCE(SUM(total),0) AS t FROM sales WHERE created_at >= ?', [start]);
    final profit = await db.rawQuery(
        """SELECT COALESCE(SUM((i.price - i.cost) * i.qty),0) AS p
           FROM sale_items i JOIN sales s ON s.id = i.sale_id
           WHERE s.created_at >= ?""",
        [start]);
    final discounts = await db.rawQuery(
        'SELECT COALESCE(SUM(discount),0) AS d FROM sales WHERE created_at >= ?', [start]);
    final retTotal = await db.rawQuery(
        'SELECT COALESCE(SUM(total),0) AS v FROM sale_returns WHERE created_at >= ?', [start]);
    final retProfit = await db.rawQuery(
        """SELECT COALESCE(SUM((i.price - i.cost) * i.qty),0) AS v
           FROM sale_return_items i JOIN sale_returns r ON r.id = i.return_id
           WHERE r.created_at >= ?""",
        [start]);
    final c = (sales.first['c'] as num).toInt();
    final t = (sales.first['t'] as num).toDouble() - (retTotal.first['v'] as num).toDouble();
    final pr = (profit.first['p'] as num).toDouble() -
        (discounts.first['d'] as num).toDouble() -
        (retProfit.first['v'] as num).toDouble();
    return DayStats(c, t, pr);
  }
  // ---- customers --------------------------------------------------------------
  static Future<List<Map<String, Object?>>> customers({String query = ''}) async {
    final db = await instance;
    final q = '%${query.trim()}%';
    return db.rawQuery("""
      SELECT c.*,
        COALESCE((SELECT SUM(total) FROM sales WHERE customer_id = c.id AND method = 'credit'), 0)
        - COALESCE((SELECT SUM(amount) FROM customer_payments WHERE customer_id = c.id), 0)
        - COALESCE((SELECT SUM(r.total) FROM sale_returns r JOIN sales s ON s.id = r.sale_id
                    WHERE s.customer_id = c.id AND s.method = 'credit'), 0) AS balance
      FROM customers c
      WHERE c.name LIKE ? OR COALESCE(c.phone, '') LIKE ?
      ORDER BY c.name""", [q, q]);
  }

  static Future<void> saveCustomer(String name, String phone, {int? id}) async {
    final db = await instance;
    final values = {'name': name, 'phone': phone.isEmpty ? null : phone};
    if (id == null) {
      await db.insert('customers', {...values, 'created_at': DateTime.now().toIso8601String()});
    } else {
      await db.update('customers', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteCustomer(int id) async {
    final db = await instance;
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> addCustomerPayment(int customerId, double amount, String note) async {
    final db = await instance;
    await db.insert('customer_payments', {
      'customer_id': customerId,
      'amount': amount,
      'note': note.isEmpty ? null : note,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, Object?>>> customerStatement(int customerId) async {
    final db = await instance;
    return db.rawQuery("""
      SELECT created_at AS d, 'sale' AS kind, total AS amount, id AS ref
        FROM sales WHERE customer_id = ? AND method = 'credit'
      UNION ALL
      SELECT created_at AS d, 'payment' AS kind, amount AS amount, id AS ref
        FROM customer_payments WHERE customer_id = ?
      UNION ALL
      SELECT r.created_at AS d, 'return' AS kind, r.total AS amount, r.sale_id AS ref
        FROM sale_returns r JOIN sales s ON s.id = r.sale_id
        WHERE s.customer_id = ? AND s.method = 'credit'
      ORDER BY d DESC""", [customerId, customerId, customerId]);
  }

  // ---- suppliers & purchases --------------------------------------------------
  static Future<List<Map<String, Object?>>> suppliers({String query = ''}) async {
    final db = await instance;
    final q = '%${query.trim()}%';
    return db.rawQuery("""
      SELECT s.*,
        COALESCE((SELECT SUM(total - paid) FROM purchases WHERE supplier_id = s.id), 0)
        - COALESCE((SELECT SUM(amount) FROM supplier_payments WHERE supplier_id = s.id), 0) AS balance
      FROM suppliers s
      WHERE s.name LIKE ? OR COALESCE(s.phone, '') LIKE ?
      ORDER BY s.name""", [q, q]);
  }

  static Future<void> saveSupplier(String name, String phone, {int? id}) async {
    final db = await instance;
    final values = {'name': name, 'phone': phone.isEmpty ? null : phone};
    if (id == null) {
      await db.insert('suppliers', {...values, 'created_at': DateTime.now().toIso8601String()});
    } else {
      await db.update('suppliers', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  static Future<void> deleteSupplier(int id) async {
    final db = await instance;
    await db.delete('suppliers', where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> addSupplierPayment(int supplierId, double amount, String note) async {
    final db = await instance;
    await db.insert('supplier_payments', {
      'supplier_id': supplierId,
      'amount': amount,
      'note': note.isEmpty ? null : note,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, Object?>>> supplierStatement(int supplierId) async {
    final db = await instance;
    return db.rawQuery("""
      SELECT created_at AS d, 'purchase' AS kind, total AS amount, id AS ref
        FROM purchases WHERE supplier_id = ?
      UNION ALL
      SELECT created_at AS d, 'paid_now' AS kind, paid AS amount, id AS ref
        FROM purchases WHERE supplier_id = ? AND paid > 0
      UNION ALL
      SELECT created_at AS d, 'payment' AS kind, amount AS amount, id AS ref
        FROM supplier_payments WHERE supplier_id = ?
      ORDER BY d DESC""", [supplierId, supplierId, supplierId]);
  }

  static Future<int> savePurchase(int? supplierId, List<PurchaseLine> lines, double paid) async {
    final db = await instance;
    final total = lines.fold<double>(0, (s, l) => s + l.total);
    return db.transaction<int>((txn) async {
      final id = await txn.insert('purchases', {
        'supplier_id': supplierId,
        'created_at': DateTime.now().toIso8601String(),
        'total': total,
        'paid': paid,
      });
      for (final l in lines) {
        await txn.insert('purchase_items', {
          'purchase_id': id,
          'product_id': l.productId,
          'name': l.name,
          'qty': l.qty,
          'cost': l.cost,
        });
        await txn.rawUpdate(
            'UPDATE products SET stock = stock + ?, cost = ? WHERE id = ?', [l.qty, l.cost, l.productId]);
      }
      return id;
    });
  }

  // ---- totals for the dashboard ----------------------------------------------
  static Future<double> totalCustomerDebt() async {
    final db = await instance;
    final r = await db.rawQuery("""
      SELECT COALESCE((SELECT SUM(total) FROM sales WHERE method = 'credit' AND customer_id IS NOT NULL), 0)
           - COALESCE((SELECT SUM(amount) FROM customer_payments), 0)
           - COALESCE((SELECT SUM(r.total) FROM sale_returns r JOIN sales s ON s.id = r.sale_id
                       WHERE s.method = 'credit' AND s.customer_id IS NOT NULL), 0) AS v""");
    return (r.first['v'] as num).toDouble();
  }

  static Future<double> totalSupplierDebt() async {
    final db = await instance;
    final r = await db.rawQuery("""
      SELECT COALESCE((SELECT SUM(total - paid) FROM purchases WHERE supplier_id IS NOT NULL), 0)
           - COALESCE((SELECT SUM(amount) FROM supplier_payments), 0) AS v""");
    return (r.first['v'] as num).toDouble();
  }

  // ---- invoices & returns -----------------------------------------------------
  static Future<List<Map<String, Object?>>> salesList({int limit = 300}) async {
    final db = await instance;
    return db.rawQuery("""
      SELECT s.*, c.name AS customer_name,
        COALESCE((SELECT SUM(total) FROM sale_returns WHERE sale_id = s.id), 0) AS returned
      FROM sales s LEFT JOIN customers c ON c.id = s.customer_id
      ORDER BY s.id DESC LIMIT ?""", [limit]);
  }

  static Future<Map<String, Object?>?> saleById(int id) async {
    final db = await instance;
    final rows = await db.rawQuery("""
      SELECT s.*, c.name AS customer_name,
        COALESCE((SELECT SUM(total) FROM sale_returns WHERE sale_id = s.id), 0) AS returned
      FROM sales s LEFT JOIN customers c ON c.id = s.customer_id
      WHERE s.id = ?""", [id]);
    return rows.isEmpty ? null : rows.first;
  }

  static Future<List<Map<String, Object?>>> saleItems(int saleId) async {
    final db = await instance;
    return db.query('sale_items', where: 'sale_id = ?', whereArgs: [saleId], orderBy: 'id');
  }

  /// Items of a sale with the quantity still available for return.
  static Future<List<Map<String, Object?>>> saleReturnable(int saleId) async {
    final db = await instance;
    return db.rawQuery("""
      SELECT i.product_id AS product_id, i.name AS name, i.price AS price, i.cost AS cost,
        SUM(i.qty) - COALESCE((
          SELECT SUM(ri.qty) FROM sale_return_items ri
          JOIN sale_returns r ON r.id = ri.return_id
          WHERE r.sale_id = ? AND ri.product_id = i.product_id), 0) AS remaining
      FROM sale_items i WHERE i.sale_id = ?
      GROUP BY i.product_id, i.name, i.price, i.cost""", [saleId, saleId]);
  }

  /// Each line: product_id, name, qty, price, cost.
  static Future<int> saveReturn(int saleId, List<Map<String, Object?>> lines) async {
    final db = await instance;
    final total = lines.fold<double>(
        0, (s, l) => s + (l['qty'] as num).toDouble() * (l['price'] as num).toDouble());
    return db.transaction<int>((txn) async {
      final id = await txn.insert('sale_returns', {
        'sale_id': saleId,
        'created_at': DateTime.now().toIso8601String(),
        'total': total,
      });
      for (final l in lines) {
        await txn.insert('sale_return_items', {
          'return_id': id,
          'product_id': l['product_id'],
          'name': l['name'],
          'qty': l['qty'],
          'price': l['price'],
          'cost': l['cost'],
        });
        await txn.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?',
            [l['qty'], l['product_id']]);
      }
      return id;
    });
  }

  // ---- users --------------------------------------------------------------------
  static Future<List<Map<String, Object?>>> users() async {
    final db = await instance;
    return db.query('users', orderBy: 'name');
  }

  static Future<int> addUser(String name, String role, String pinHash) async {
    final db = await instance;
    return db.insert('users', {
      'name': name,
      'role': role,
      'pin_hash': pinHash,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> setUserPin(int id, String pinHash) async {
    final db = await instance;
    await db.update('users', {'pin_hash': pinHash}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteUser(int id) async {
    final db = await instance;
    await db.delete('users', where: 'id = ?', whereArgs: [id]);
  }

  static Future<int> ownerCount() async {
    final db = await instance;
    final r = await db.rawQuery("SELECT COUNT(*) AS c FROM users WHERE role = 'owner'");
    return (r.first['c'] as num).toInt();
  }

  // ---- cash drawer / shifts -----------------------------------------------------
  static Future<Map<String, Object?>?> lastShift() async {
    final db = await instance;
    final rows = await db.query('shifts', orderBy: 'id DESC', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  static Future<List<Map<String, Object?>>> shifts({int limit = 50}) async {
    final db = await instance;
    return db.query('shifts', orderBy: 'id DESC', limit: limit);
  }

  static Future<Map<String, double>> shiftSummary(String since) async {
    final db = await instance;
    Future<double> one(String sql) async {
      final r = await db.rawQuery(sql, [since]);
      return (r.first['v'] as num).toDouble();
    }

    return {
      'cashSales': await one("SELECT COALESCE(SUM(total),0) AS v FROM sales WHERE method = 'cash' AND created_at > ?"),
      'cashReturns': await one(
          "SELECT COALESCE(SUM(r.total),0) AS v FROM sale_returns r JOIN sales s ON s.id = r.sale_id WHERE s.method = 'cash' AND r.created_at > ?"),
      'customerPayments': await one("SELECT COALESCE(SUM(amount),0) AS v FROM customer_payments WHERE created_at > ?"),
      'purchasesPaid': await one("SELECT COALESCE(SUM(paid),0) AS v FROM purchases WHERE created_at > ?"),
      'supplierPayments': await one("SELECT COALESCE(SUM(amount),0) AS v FROM supplier_payments WHERE created_at > ?"),
      'invoices': await one("SELECT COUNT(*) AS v FROM sales WHERE created_at > ?"),
    };
  }

  static Future<void> saveShift({
    required String userName,
    required String openedAt,
    required double opening,
    required double expected,
    required double counted,
    required String note,
  }) async {
    final db = await instance;
    await db.insert('shifts', {
      'user_name': userName,
      'opened_at': openedAt,
      'closed_at': DateTime.now().toIso8601String(),
      'opening_cash': opening,
      'expected_cash': expected,
      'counted_cash': counted,
      'note': note.isEmpty ? null : note,
    });
  }
}
