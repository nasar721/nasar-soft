import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;
  Future<Database> get database async {
    if (_db != null) return _db!;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'nasser_soft.db'),
      version: 6,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA journal_mode = WAL');
      },
      onCreate: _create,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createAdvancedTables(db);
        if (oldVersion < 3) await db.execute("ALTER TABLE journal_lines ADD COLUMN currency_code TEXT NOT NULL DEFAULT 'YER'");
        if (oldVersion < 4) await _createVoucherTables(db);
        if (oldVersion < 5) await db.execute('ALTER TABLE invoice_items ADD COLUMN unit_cost REAL');
        if (oldVersion < 6) await _createWarehouseTables(db, migrateLegacyStock: true);
      },
    );
    return _db!;
  }

  Future<void> _create(Database db, int version) async {
    await db.execute('''CREATE TABLE accounts(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE parties(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '', address TEXT NOT NULL DEFAULT '',
      initial_balance REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE products(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, sku TEXT NOT NULL DEFAULT '',
      category TEXT NOT NULL DEFAULT '', price REAL NOT NULL DEFAULT 0,
      cost REAL NOT NULL DEFAULT 0, quantity REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE employees(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, position TEXT NOT NULL DEFAULT '',
      salary REAL NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'active'
    )''');
    await db.execute('''CREATE TABLE invoices(
      id TEXT PRIMARY KEY, number TEXT NOT NULL, type TEXT NOT NULL,
      date TEXT NOT NULL, party_id TEXT, party_name TEXT NOT NULL,
      subtotal REAL NOT NULL, tax REAL NOT NULL, total_discount REAL NOT NULL,
      total REAL NOT NULL, paid_amount REAL NOT NULL, balance_amount REAL NOT NULL,
      payment_method TEXT NOT NULL DEFAULT 'cash', notes TEXT NOT NULL DEFAULT ''
    )''');
    await db.execute('''CREATE TABLE invoice_items(
      id TEXT PRIMARY KEY, invoice_id TEXT NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
      product_id TEXT NOT NULL, name TEXT NOT NULL, quantity REAL NOT NULL,
      price REAL NOT NULL, tax_rate REAL NOT NULL DEFAULT 0,
      tax_amount REAL NOT NULL DEFAULT 0, discount REAL NOT NULL DEFAULT 0,
      unit_cost REAL, total REAL NOT NULL
    )''');
    await db.execute('''CREATE TABLE journal_headers(
      id TEXT PRIMARY KEY, date TEXT NOT NULL, description TEXT NOT NULL,
      tx_type TEXT NOT NULL, party_id TEXT, invoice_id TEXT
    )''');
    await db.execute('''CREATE TABLE journal_lines(
      id TEXT PRIMARY KEY, header_id TEXT NOT NULL REFERENCES journal_headers(id) ON DELETE CASCADE,
      account_id TEXT NOT NULL, debit REAL NOT NULL DEFAULT 0,
      credit REAL NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT '',
      currency_code TEXT NOT NULL DEFAULT 'YER'
    )''');
    await db.execute('''CREATE TABLE settings(
      key TEXT PRIMARY KEY, value TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE currencies(
      code TEXT PRIMARY KEY, name TEXT NOT NULL, rate REAL NOT NULL DEFAULT 1
    )''');
    final accounts = [
      ['acc_cash','الخزينة','ASSET'], ['acc_bank','البنك والتحويلات','ASSET'],
      ['acc_inventory','المخزون','ASSET'], ['acc_receivable','العملاء - ذمم مدينة','ASSET'],
      ['acc_payable','الموردون - ذمم دائنة','LIABILITY'], ['acc_sales','المبيعات','INCOME'],
      ['acc_cost_sales','تكلفة المبيعات','EXPENSE'], ['acc_vat_out','ضريبة المخرجات','LIABILITY'],
      ['acc_vat_in','ضريبة المدخلات','ASSET'], ['acc_purchases','المشتريات','EXPENSE'],
      ['acc_other_exp','مصروفات أخرى','EXPENSE'], ['acc_equity','رأس المال','EQUITY']
    ];
    final batch = db.batch();
    for (final a in accounts) {
      batch.insert('accounts', {'id':a[0], 'name':a[1], 'type':a[2]});
    }
    batch.insert('currencies', {'code':'YER','name':'ريال يمني','rate':1});
    batch.insert('currencies', {'code':'SAR','name':'ريال سعودي','rate':1});
    batch.insert('currencies', {'code':'USD','name':'دولار أمريكي','rate':1});
    batch.insert('settings', {'key':'company_name','value':'ناصر سوفت'});
    batch.insert('settings', {'key':'currency','value':'YER'});
    await batch.commit(noResult: true);
    await _createAdvancedTables(db);
    await _createVoucherTables(db);
    await _createWarehouseTables(db, migrateLegacyStock: true);
  }

  Future<void> _createWarehouseTables(DatabaseExecutor db, {required bool migrateLegacyStock}) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS warehouses(id TEXT PRIMARY KEY,name TEXT NOT NULL UNIQUE,location TEXT NOT NULL DEFAULT '',is_active INTEGER NOT NULL DEFAULT 1,created_at TEXT NOT NULL)''');
    await db.execute('''CREATE TABLE IF NOT EXISTS warehouse_stock(warehouse_id TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,product_id TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,quantity REAL NOT NULL DEFAULT 0 CHECK(quantity >= 0),updated_at TEXT NOT NULL,PRIMARY KEY(warehouse_id,product_id))''');
    await db.execute('''CREATE TABLE IF NOT EXISTS stock_movements(id TEXT PRIMARY KEY,product_id TEXT NOT NULL REFERENCES products(id) ON DELETE RESTRICT,warehouse_id TEXT NOT NULL REFERENCES warehouses(id) ON DELETE RESTRICT,movement_type TEXT NOT NULL CHECK(movement_type IN ('OPENING','PURCHASE','SALE','TRANSFER_IN','TRANSFER_OUT','ADJUSTMENT')),quantity REAL NOT NULL CHECK(quantity > 0),date TEXT NOT NULL,reference_id TEXT,notes TEXT NOT NULL DEFAULT '')''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_warehouse_stock_product ON warehouse_stock(product_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_movements_warehouse_date ON stock_movements(warehouse_id,date)');
    await db.insert('warehouses',{'id':'warehouse_main','name':'المستودع الرئيسي','location':'','is_active':1,'created_at':DateTime.now().toIso8601String()},conflictAlgorithm:ConflictAlgorithm.ignore);
    if(migrateLegacyStock){
      final products=await db.query('products');
      for(final product in products){
        final productId=product['id'] as String;
        final found=await db.query('warehouse_stock',where:'warehouse_id=? AND product_id=?',whereArgs:['warehouse_main',productId],limit:1);
        if(found.isEmpty){
          final quantity=(product['quantity'] as num?)?.toDouble() ?? 0;
          await db.insert('warehouse_stock',{'warehouse_id':'warehouse_main','product_id':productId,'quantity':quantity,'updated_at':DateTime.now().toIso8601String()});
          if(quantity>0) await db.insert('stock_movements',{'id':'opening_${productId}_main','product_id':productId,'warehouse_id':'warehouse_main','movement_type':'OPENING','quantity':quantity,'date':DateTime.now().toIso8601String(),'notes':'ترحيل الرصيد السابق إلى المستودع الرئيسي'},conflictAlgorithm:ConflictAlgorithm.ignore);
        }
      }
    }
  }

  Future<void> _createVoucherTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS vouchers(
      id TEXT PRIMARY KEY, number TEXT NOT NULL UNIQUE,
      type TEXT NOT NULL CHECK(type IN ('RECEIPT','PAYMENT')),
      date TEXT NOT NULL, party_id TEXT, party_name TEXT NOT NULL, invoice_id TEXT,
      cashbox_id TEXT NOT NULL, amount REAL NOT NULL CHECK(amount > 0),
      currency_code TEXT NOT NULL, payment_method TEXT NOT NULL DEFAULT 'cash',
      reference TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '',
      journal_header_id TEXT NOT NULL
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vouchers_date ON vouchers(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_vouchers_party ON vouchers(party_id, date)');
  }

  Future<void> _createAdvancedTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS cashboxes(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, currency_code TEXT NOT NULL,
      account_id TEXT NOT NULL, created_at TEXT NOT NULL, is_active INTEGER NOT NULL DEFAULT 1
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS cashbox_transactions(
      id TEXT PRIMARY KEY, cashbox_id TEXT NOT NULL REFERENCES cashboxes(id),
      direction TEXT NOT NULL CHECK(direction IN ('IN','OUT')), amount REAL NOT NULL CHECK(amount > 0),
      currency_code TEXT NOT NULL, date TEXT NOT NULL, description TEXT NOT NULL,
      account_id TEXT NOT NULL, journal_header_id TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS learning_rules(
      id TEXT PRIMARY KEY, keyword TEXT NOT NULL, account_id TEXT NOT NULL,
      use_count INTEGER NOT NULL DEFAULT 1, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_cashbox_transactions_box_date ON cashbox_transactions(cashbox_id, date)');
    final existing = await db.query('cashboxes', where: 'id = ?', whereArgs: ['box_main'], limit: 1);
    if (existing.isEmpty) {
      await db.insert('cashboxes', {'id':'box_main','name':'الصندوق الرئيسي','currency_code':'YER','account_id':'acc_cash','created_at':DateTime.now().toIso8601String()});
    }
  }

  String id() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<String> _nextDocumentNumber(DatabaseExecutor txn, String prefix) async {
    final key = 'sequence_$prefix';
    final rows = await txn.query('settings', where: 'key = ?', whereArgs: [key], limit: 1);
    final current = rows.isEmpty ? 0 : int.tryParse(rows.first['value']?.toString() ?? '') ?? 0;
    final next = current + 1;
    if (rows.isEmpty) {
      await txn.insert('settings', {'key': key, 'value': next.toString()});
    } else {
      await txn.update('settings', {'value': next.toString()}, where: 'key = ?', whereArgs: [key]);
    }
    return '$prefix-${next.toString().padLeft(6, '0')}';
  }

  Future<List<Map<String,Object?>>> rows(String table, {String? orderBy}) async =>
      (await database).query(table, orderBy: orderBy);
  Future<int> addProduct(Map<String,Object?> row) async {
    final name = row['name'];
    final quantity = (row['quantity'] as num?)?.toDouble() ?? 0;
    final cost = (row['cost'] as num?)?.toDouble() ?? 0;
    final price = (row['price'] as num?)?.toDouble() ?? 0;
    final openingValue = quantity * cost;
    if (name is! String || name.trim().isEmpty ||
        !quantity.isFinite || !cost.isFinite || !price.isFinite ||
        quantity < 0 || cost < 0 || price < 0 || !openingValue.isFinite) {
      throw Exception('تحقق من اسم الصنف والكمية والتكلفة وسعر البيع');
    }
    final db = await database;
    return db.transaction((txn) async {
      final result = await txn.insert('products', row);
      await txn.insert('warehouse_stock',{'warehouse_id':'warehouse_main','product_id':row['id'],'quantity':quantity,'updated_at':DateTime.now().toIso8601String()});
      if(quantity>0) await txn.insert('stock_movements',{'id':'opening_${row['id']}_main','product_id':row['id'],'warehouse_id':'warehouse_main','movement_type':'OPENING','quantity':quantity,'date':DateTime.now().toIso8601String(),'notes':'رصيد افتتاحي'});
      if (openingValue > 0) {
        final header = 'h_open_${row['id']}';
        await txn.insert('journal_headers', {'id':header,'date':DateTime.now().toIso8601String(),'description':'رصيد مخزون افتتاحي: ${row['name']}','tx_type':'INITIAL'});
        await txn.insert('journal_lines', {'id':'${header}_1','header_id':header,'account_id':'acc_inventory','debit':openingValue,'credit':0,'note':'إثبات قيمة المخزون الافتتاحي'});
        await txn.insert('journal_lines', {'id':'${header}_2','header_id':header,'account_id':'acc_equity','debit':0,'credit':openingValue,'note':'مقابل رصيد المخزون الافتتاحي'});
      }
      return result;
    });
  }
  Future<int> createWarehouse({required String name,String location=''}) async {
    final value=name.trim(); if(value.isEmpty) throw Exception('اسم المستودع مطلوب');
    return (await database).insert('warehouses',{'id':id(),'name':value,'location':location.trim(),'is_active':1,'created_at':DateTime.now().toIso8601String()});
  }
  Future<List<Map<String,Object?>>> warehouseBalances(String warehouseId) async => (await database).rawQuery('''SELECT p.id AS product_id,p.name,p.sku,p.cost,p.price,COALESCE(ws.quantity,0) AS quantity FROM products p LEFT JOIN warehouse_stock ws ON ws.product_id=p.id AND ws.warehouse_id=? ORDER BY p.name''',[warehouseId]);
  /// ملخص كميات وقيمة المخزون لكل مستودع نشط وفق تكلفة الصنف الحالية.
  Future<List<Map<String,Object?>>> warehouseStockSummary() async =>
      (await database).rawQuery('''
        SELECT w.id AS warehouse_id, w.name AS warehouse_name,
               COUNT(CASE WHEN COALESCE(ws.quantity, 0) > 0 THEN 1 END) AS item_count,
               COALESCE(SUM(COALESCE(ws.quantity, 0)), 0) AS total_quantity,
               COALESCE(SUM(COALESCE(ws.quantity, 0) * COALESCE(p.cost, 0)), 0) AS stock_value
        FROM warehouses w
        LEFT JOIN warehouse_stock ws ON ws.warehouse_id = w.id
        LEFT JOIN products p ON p.id = ws.product_id
        WHERE w.is_active = 1
        GROUP BY w.id, w.name
        ORDER BY w.name
      ''');

  Future<List<Map<String,Object?>>> stockMovementReport(String warehouseId,{int limit=100}) async {
    final safeLimit=limit.clamp(1,500);
    return (await database).rawQuery('''
      SELECT sm.id,sm.movement_type,sm.quantity,sm.date,sm.reference_id,sm.notes,
             p.name AS product_name,p.sku,w.name AS warehouse_name
      FROM stock_movements sm
      JOIN products p ON p.id=sm.product_id
      JOIN warehouses w ON w.id=sm.warehouse_id
      WHERE sm.warehouse_id=?
      ORDER BY sm.date DESC,sm.id DESC
      LIMIT ?
    ''',[warehouseId,safeLimit]);
  }

  Future<void> transferWarehouseStock({required String productId,required String fromWarehouseId,required String toWarehouseId,required double quantity,String notes=''}) async {
    if(fromWarehouseId==toWarehouseId || !quantity.isFinite || quantity<=0) throw Exception('تحقق من المستودعين والكمية');
    final db=await database; await db.transaction((txn) async {
      final wh=await txn.query('warehouses',where:'id IN (?,?) AND is_active=1',whereArgs:[fromWarehouseId,toWarehouseId]);
      if(wh.length!=2) throw Exception('يجب اختيار مستودعين نشطين');
      final product=await txn.query('products',where:'id=?',whereArgs:[productId],limit:1); if(product.isEmpty) throw Exception('الصنف غير موجود');
      final src=await txn.query('warehouse_stock',where:'warehouse_id=? AND product_id=?',whereArgs:[fromWarehouseId,productId],limit:1);
      final available=src.isEmpty?0.0:(src.first['quantity'] as num).toDouble(); if(available+0.000001<quantity) throw Exception('الكمية المتاحة في المستودع المصدر غير كافية');
      final dst=await txn.query('warehouse_stock',where:'warehouse_id=? AND product_id=?',whereArgs:[toWarehouseId,productId],limit:1); final destination=dst.isEmpty?0.0:(dst.first['quantity'] as num).toDouble();
      final now=DateTime.now().toIso8601String(); final ref=id();
      await txn.update('warehouse_stock',{'quantity':available-quantity,'updated_at':now},where:'warehouse_id=? AND product_id=?',whereArgs:[fromWarehouseId,productId]);
      await txn.insert('warehouse_stock',{'warehouse_id':toWarehouseId,'product_id':productId,'quantity':destination+quantity,'updated_at':now},conflictAlgorithm:ConflictAlgorithm.replace);
      await txn.insert('stock_movements',{'id':'${ref}_out','product_id':productId,'warehouse_id':fromWarehouseId,'movement_type':'TRANSFER_OUT','quantity':quantity,'date':now,'reference_id':ref,'notes':notes.trim()});
      await txn.insert('stock_movements',{'id':'${ref}_in','product_id':productId,'warehouse_id':toWarehouseId,'movement_type':'TRANSFER_IN','quantity':quantity,'date':now,'reference_id':ref,'notes':notes.trim()});
    });
  }
  Future<int> addParty(Map<String,Object?> row) async {
    final name = row['name'];
    final type = row['type'];
    final opening = (row['initial_balance'] as num?)?.toDouble() ?? 0;
    if (name is! String || name.trim().isEmpty ||
        (type != 'CUSTOMER' && type != 'SUPPLIER') ||
        !opening.isFinite || opening < 0) {
      throw Exception('تحقق من اسم الطرف ونوعه ورصيده الافتتاحي');
    }
    final db = await database;
    return db.transaction((txn) async {
      final result = await txn.insert('parties', row);
      if (opening > 0) {
        final customer = row['type'] == 'CUSTOMER';
        final header = 'h_party_${row['id']}';
        await txn.insert('journal_headers', {'id':header,'date':DateTime.now().toIso8601String(),'description':'رصيد افتتاحي طرف: ${row['name']}','tx_type':'INITIAL','party_id':row['id']});
        await txn.insert('journal_lines', {'id':'${header}_1','header_id':header,'account_id':customer?'acc_receivable':'acc_equity','debit':opening,'credit':0,'note':'إثبات الرصيد الافتتاحي'});
        await txn.insert('journal_lines', {'id':'${header}_2','header_id':header,'account_id':customer?'acc_equity':'acc_payable','debit':0,'credit':opening,'note':'مقابل الرصيد الافتتاحي'});
      }
      return result;
    });
  }
  Future<int> addEmployee(Map<String,Object?> row) async => (await database).insert('employees', row);

  Future<void> createInvoice({
    required String type, required String partyName, String? partyId,
    required List<Map<String,dynamic>> items, required double paid,
    String warehouseId = 'warehouse_main', double taxRate = 0, String paymentMethod = 'cash', String notes = '',
  }) async {
    if (items.isEmpty) throw Exception('أضف صنفاً واحداً على الأقل');
    if (type != 'SALE' && type != 'SUPPLY') throw Exception('نوع الفاتورة غير مدعوم');
    if (!paid.isFinite || paid < 0 || !taxRate.isFinite || taxRate < 0 || taxRate > 100) {
      throw Exception('تحقق من المبلغ المدفوع ونسبة الضريبة');
    }
    final db = await database;
    await db.transaction((txn) async {
      final warehouse = await txn.query('warehouses', where:'id = ? AND is_active = 1', whereArgs:[warehouseId], limit:1);
      if (warehouse.isEmpty) throw Exception('المستودع المحدد غير موجود أو غير نشط');
      double subtotal = 0, discount = 0, tax = 0;
      final normalized = <Map<String,dynamic>>[];
      for (final item in items) {
        final matches = await txn.query('products', where:'id = ?', whereArgs:[item['product_id']], limit:1);
        final product = matches.isEmpty ? null : matches.first;
        if (product == null) throw Exception('أحد الأصناف غير موجود');
        final qtyValue = item['quantity'];
        final priceValue = item['price'];
        if (qtyValue is! num || priceValue is! num) throw Exception('الكمية والسعر مطلوبان');
        final qty = qtyValue.toDouble();
        final price = priceValue.toDouble();
        final discountValue = item['discount'] ?? 0;
        if (discountValue is! num) throw Exception('قيمة الخصم غير صحيحة');
        final lineDiscount = discountValue.toDouble();
        if (!qty.isFinite || !price.isFinite || !lineDiscount.isFinite ||
            qty <= 0 || price < 0 || lineDiscount < 0 || lineDiscount > qty * price) {
          throw Exception('تحقق من الكمية والسعر والخصم');
        }
        final base = qty * price;
        final lineTax = ((base - lineDiscount) * taxRate / 100);
        final lineTotal = base - lineDiscount + lineTax;
        if (!base.isFinite || !lineTax.isFinite || !lineTotal.isFinite) {
          throw Exception('قيمة الصنف أكبر من النطاق المسموح');
        }
        subtotal += base; discount += lineDiscount; tax += lineTax;
        if (!subtotal.isFinite || !discount.isFinite || !tax.isFinite) {
          throw Exception('إجمالي الفاتورة أكبر من النطاق المسموح');
        }
        normalized.add({'product':product,'qty':qty,'price':price,'discount':lineDiscount,'tax':lineTax,'total':lineTotal});
      }
      final total = subtotal - discount + tax;
      if (!total.isFinite || !paid.isFinite || paid < 0 || paid > total) {
        throw Exception('المبلغ المدفوع أو إجمالي الفاتورة غير صحيح');
      }
      final balance = total - paid;
      final invoiceId = id(), headerId = 'h_$invoiceId';
      final number = await _nextDocumentNumber(txn, 'INV');
      await txn.insert('invoices', {
        'id':invoiceId,'number':number,'type':type,'date':DateTime.now().toIso8601String(),
        'party_id':partyId,'party_name':partyName,'subtotal':subtotal,'tax':tax,
        'total_discount':discount,'total':total,'paid_amount':paid,'balance_amount':balance,
        'payment_method':paymentMethod,'notes':notes
      });
      final journal = <Map<String,Object?>>[];
      var lineNo = 0;
      void line(String account,double debit,double credit,String note) {
        journal.add({'id':'${headerId}_${lineNo++}','header_id':headerId,'account_id':account,'debit':debit,'credit':credit,'note':note});
      }
      final stockByProduct = <String, Map<String, dynamic>>{};
      for (final n in normalized) {
        final product = n['product'] as Map<String,Object?>;
        final productId = product['id'] as String;
        final aggregate = stockByProduct.putIfAbsent(productId, () => {
          'product': product, 'quantity': 0.0, 'net_cost': 0.0,
        });
        aggregate['quantity'] = (aggregate['quantity'] as double) + (n['qty'] as double);
        aggregate['net_cost'] = (aggregate['net_cost'] as double) +
            ((n['qty'] as double) * (n['price'] as double)) - (n['discount'] as double);
      }
      if (type == 'SALE') {
        if (paid > 0) line('acc_cash',paid,0,'المقبوض من الفاتورة');
        if (balance > 0) line('acc_receivable',balance,0,'المتبقي على العميل');
        line('acc_sales',0,subtotal-discount,'صافي المبيعات');
        if (tax > 0) line('acc_vat_out',0,tax,'ضريبة المخرجات');
        double cogs = 0;
        for (final aggregate in stockByProduct.values) {
          final product = aggregate['product'] as Map<String,Object?>;
          final qty = aggregate['quantity'] as double;
          final stockRows = await txn.query('warehouse_stock',
            where:'warehouse_id = ? AND product_id = ?', whereArgs:[warehouseId, product['id']], limit:1);
          final warehouseQuantity = stockRows.isEmpty ? 0.0 : (stockRows.first['quantity'] as num).toDouble();
          if (warehouseQuantity + 0.000001 < qty) {
            throw Exception('الكمية المطلوبة من ${product['name']} غير متاحة في المستودع المحدد');
          }
          cogs += (product['cost'] as num).toDouble() * qty;
          await txn.update('products', {
            'quantity': (product['quantity'] as num).toDouble() - qty,
          }, where:'id = ?', whereArgs:[product['id']]);
          await txn.update('warehouse_stock', {
            'quantity':warehouseQuantity-qty, 'updated_at':DateTime.now().toIso8601String(),
          }, where:'warehouse_id = ? AND product_id = ?', whereArgs:[warehouseId, product['id']]);
          await txn.insert('stock_movements', {
            'id':id(), 'product_id':product['id'], 'warehouse_id':warehouseId,
            'movement_type':'SALE', 'quantity':qty, 'date':DateTime.now().toIso8601String(),
            'reference_id':invoiceId, 'notes':'صرف فاتورة مبيعات $number',
          });
        }
        if (cogs > 0) {
          line('acc_cost_sales',cogs,0,'تكلفة البضاعة المباعة');
          line('acc_inventory',0,cogs,'صرف من المخزون');
        }
      } else {
        line('acc_inventory',subtotal-discount,0,'إضافة للمخزون');
        if (tax > 0) line('acc_vat_in',tax,0,'ضريبة المدخلات');
        if (paid > 0) line('acc_cash',0,paid,'المدفوع للمورد');
        if (balance > 0) line('acc_payable',0,balance,'المتبقي للمورد');
        for (final aggregate in stockByProduct.values) {
          final product = aggregate['product'] as Map<String,Object?>;
          final oldQty = (product['quantity'] as num).toDouble();
          final oldCost = (product['cost'] as num).toDouble();
          final qty = aggregate['quantity'] as double;
          final newQty = oldQty + qty;
          final netCost = aggregate['net_cost'] as double;
          final avg = newQty == 0 ? oldCost : ((oldQty*oldCost)+netCost)/newQty;
          await txn.update('products', {'quantity':newQty,'cost':avg}, where:'id = ?', whereArgs:[product['id']]);
          final stockRows = await txn.query('warehouse_stock',
            where:'warehouse_id = ? AND product_id = ?', whereArgs:[warehouseId, product['id']], limit:1);
          final warehouseQuantity = stockRows.isEmpty ? 0.0 : (stockRows.first['quantity'] as num).toDouble();
          await txn.insert('warehouse_stock', {
            'warehouse_id':warehouseId, 'product_id':product['id'],
            'quantity':warehouseQuantity+qty, 'updated_at':DateTime.now().toIso8601String(),
          }, conflictAlgorithm:ConflictAlgorithm.replace);
          await txn.insert('stock_movements', {
            'id':id(), 'product_id':product['id'], 'warehouse_id':warehouseId,
            'movement_type':'PURCHASE', 'quantity':qty, 'date':DateTime.now().toIso8601String(),
            'reference_id':invoiceId, 'notes':'إضافة من فاتورة مشتريات $number',
          });
        }
      }
      await txn.insert('journal_headers', {'id':headerId,'date':DateTime.now().toIso8601String(),'description':'فاتورة ${type == 'SALE' ? 'مبيعات' : 'مشتريات'} $number','tx_type':type,'party_id':partyId,'invoice_id':invoiceId});
      for (final l in journal) { await txn.insert('journal_lines',l); }
      for (var i=0;i<normalized.length;i++) {
        final n=normalized[i];
        await txn.insert('invoice_items', {'id':'${invoiceId}_$i','invoice_id':invoiceId,'product_id':(n['product'] as Map)['id'],'name':(n['product'] as Map)['name'],'quantity':n['qty'],'price':n['price'],'tax_rate':taxRate,'tax_amount':n['tax'],'discount':n['discount'],'unit_cost':type == 'SALE' ? (n['product'] as Map)['cost'] : null,'total':n['total']});
      }
    });
  }

  Future<void> recordPartyVoucher({
    required String type, required String partyName, String? partyId,
    String? invoiceId, required String cashboxId, required double amount,
    String paymentMethod = 'cash', String reference = '', String notes = '',
  }) async {
    if ((type != 'RECEIPT' && type != 'PAYMENT') || !amount.isFinite || amount <= 0) throw Exception('نوع السند أو المبلغ غير صحيح');
    final db = await database;
    await db.transaction((txn) async {
      final boxes = await txn.query('cashboxes', where: 'id = ? AND is_active = 1', whereArgs: [cashboxId], limit: 1);
      if (boxes.isEmpty) throw Exception('الصندوق غير موجود أو غير نشط');
      final box = boxes.first;
      final currency = box['currency_code'] as String;
      Map<String, Object?>? invoice;
      if (invoiceId != null) {
        final found = await txn.query('invoices', where: 'id = ?', whereArgs: [invoiceId], limit: 1);
        if (found.isEmpty) throw Exception('الفاتورة المرتبطة غير موجودة');
        invoice = found.first;
        if (invoice['type'] != (type == 'RECEIPT' ? 'SALE' : 'SUPPLY')) throw Exception('نوع السند لا يتوافق مع الفاتورة');
        if (currency != 'YER') throw Exception('الفواتير الحالية مسجلة بالريال اليمني؛ اختر صندوقًا بالريال اليمني لربط السند بها');
        final remaining = (invoice['balance_amount'] as num).toDouble();
        if (amount > remaining + 0.000001) throw Exception('المبلغ أكبر من الرصيد المتبقي للفاتورة');
        if (partyId != null && invoice['party_id'] != null && partyId != invoice['party_id']) throw Exception('الطرف لا يطابق طرف الفاتورة');
      }
      final now = DateTime.now().toIso8601String();
      final voucherId = id();
      final headerId = 'h_voucher_$voucherId';
      final number = await _nextDocumentNumber(txn, type == 'RECEIPT' ? 'REC' : 'PAY');
      final party = invoice?['party_name']?.toString() ?? partyName.trim();
      if (party.isEmpty) throw Exception('اسم العميل أو المورد مطلوب');
      final partyAccount = type == 'RECEIPT' ? 'acc_receivable' : 'acc_payable';
      final cashAccount = box['account_id'] as String;
      final description = '${type == 'RECEIPT' ? 'سند قبض ' : 'سند صرف '}$number - $party';
      await txn.insert('journal_headers', {'id':headerId,'date':now,'description':description,'tx_type':type,'party_id':partyId ?? invoice?['party_id'],'invoice_id':invoiceId});
      if (type == 'RECEIPT') {
        await txn.insert('journal_lines', {'id':'${headerId}_1','header_id':headerId,'account_id':cashAccount,'debit':amount,'credit':0,'note':'قبض من $party','currency_code':currency});
        await txn.insert('journal_lines', {'id':'${headerId}_2','header_id':headerId,'account_id':partyAccount,'debit':0,'credit':amount,'note':'تخفيض ذمة العميل','currency_code':currency});
      } else {
        await txn.insert('journal_lines', {'id':'${headerId}_1','header_id':headerId,'account_id':partyAccount,'debit':amount,'credit':0,'note':'تخفيض ذمة المورد','currency_code':currency});
        await txn.insert('journal_lines', {'id':'${headerId}_2','header_id':headerId,'account_id':cashAccount,'debit':0,'credit':amount,'note':'صرف للمورد $party','currency_code':currency});
      }
      await txn.insert('vouchers', {'id':voucherId,'number':number,'type':type,'date':now,'party_id':partyId ?? invoice?['party_id'],'party_name':party,'invoice_id':invoiceId,'cashbox_id':cashboxId,'amount':amount,'currency_code':currency,'payment_method':paymentMethod,'reference':reference,'notes':notes,'journal_header_id':headerId});
      await txn.insert('cashbox_transactions', {'id':voucherId,'cashbox_id':cashboxId,'direction':type == 'RECEIPT' ? 'IN' : 'OUT','amount':amount,'currency_code':currency,'date':now,'description':description,'account_id':partyAccount,'journal_header_id':headerId});
      if (invoice != null) {
        final paid = (invoice['paid_amount'] as num).toDouble() + amount;
        final balance = (invoice['balance_amount'] as num).toDouble() - amount;
        await txn.update('invoices', {'paid_amount':paid,'balance_amount':balance < 0 ? 0 : balance}, where:'id = ?', whereArgs:[invoiceId]);
      } else {
        if (partyId == null) throw Exception('اختر طرفًا أو اربط السند بفاتورة');
        final partyRows = await txn.query('parties', where:'id = ?', whereArgs:[partyId], limit:1);
        if (partyRows.isEmpty) throw Exception('العميل أو المورد غير موجود');
        final partyRow = partyRows.first;
        if (partyRow['type'] != (type == 'RECEIPT' ? 'CUSTOMER' : 'SUPPLIER')) throw Exception('نوع الطرف لا يتوافق مع السند');
        final opening = (partyRow['initial_balance'] as num).toDouble();
        if (amount > opening + 0.000001) throw Exception('المبلغ يتجاوز الرصيد الافتتاحي المتبقي؛ اربط السند بفاتورة مستحقة');
        await txn.update('parties', {'initial_balance': opening - amount}, where:'id = ?', whereArgs:[partyId]);
      }
    });
  }

  Future<void> recordJournalEntry({required String description, required String debitAccountId, required String creditAccountId, required double amount, required String currencyCode}) async {
    if (description.trim().isEmpty || debitAccountId == creditAccountId || !amount.isFinite || amount <= 0) throw Exception('تحقق من البيان والحسابين والمبلغ');
    final db = await database;
    await db.transaction((txn) async {
      final accounts = await txn.query('accounts', where:'id IN (?,?)', whereArgs:[debitAccountId,creditAccountId]);
      if (accounts.length != 2) throw Exception('أحد الحسابات غير موجود');
      final currencies = await txn.query('currencies', where:'code = ?', whereArgs:[currencyCode], limit:1);
      if (currencies.isEmpty) throw Exception('العملة غير معرفة في النظام');
      final header = 'h_manual_${id()}';
      await txn.insert('journal_headers', {'id':header,'date':DateTime.now().toIso8601String(),'description':description.trim(),'tx_type':'MANUAL'});
      await txn.insert('journal_lines', {'id':'${header}_1','header_id':header,'account_id':debitAccountId,'debit':amount,'credit':0,'note':'مدين','currency_code':currencyCode});
      await txn.insert('journal_lines', {'id':'${header}_2','header_id':header,'account_id':creditAccountId,'debit':0,'credit':amount,'note':'دائن','currency_code':currencyCode});
    });
  }
  Future<Map<String, Object?>> invoiceDetails(String invoiceId) async {
    final db = await database;
    final headers = await db.query('invoices', where: 'id = ?', whereArgs: [invoiceId], limit: 1);
    if (headers.isEmpty) throw Exception('الفاتورة غير موجودة');
    final items = await db.query('invoice_items', where: 'invoice_id = ?', whereArgs: [invoiceId], orderBy: 'rowid ASC');
    return {'invoice': headers.first, 'items': items};
  }

  Future<List<Map<String,Object?>>> vouchers({int limit = 200}) async =>
      (await database).rawQuery('''SELECT v.*, c.name AS cashbox_name FROM vouchers v
        LEFT JOIN cashboxes c ON c.id=v.cashbox_id ORDER BY v.date DESC LIMIT ?''', [limit]);

  Future<Map<String,dynamic>> dashboard() async {
    final db = await database;
    final income = await db.rawQuery("SELECT COALESCE(SUM(credit-debit),0) v FROM journal_lines WHERE account_id='acc_sales' AND currency_code='YER'");
    final expenses = await db.rawQuery("SELECT COALESCE(SUM(debit-credit),0) v FROM journal_lines WHERE account_id IN ('acc_cost_sales','acc_other_exp','acc_purchases') AND currency_code='YER'");
    final stock = await db.rawQuery('SELECT COALESCE(SUM(quantity*cost),0) v FROM products');
    final receivable = await db.rawQuery("SELECT COALESCE((SELECT SUM(balance_amount) FROM invoices WHERE type='SALE'),0) + COALESCE((SELECT SUM(initial_balance) FROM parties WHERE type='CUSTOMER'),0) v");
    final payable = await db.rawQuery("SELECT COALESCE((SELECT SUM(balance_amount) FROM invoices WHERE type='SUPPLY'),0) + COALESCE((SELECT SUM(initial_balance) FROM parties WHERE type='SUPPLIER'),0) v");
    final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM invoices')) ?? 0;
    double v(List<Map<String,Object?>> x) => (x.first['v'] as num).toDouble();
    return {'income':v(income),'expenses':v(expenses),'profit':v(income)-v(expenses),'stock':v(stock),'receivable':v(receivable),'payable':v(payable),'invoices':count};
  }

  Future<int> createCashbox({required String name, required String currencyCode, double openingBalance = 0}) async {
    if (name.trim().isEmpty || !openingBalance.isFinite || openingBalance < 0) {
      throw Exception('تحقق من اسم الصندوق ورصيده الافتتاحي');
    }
    final db = await database;
    return db.transaction((txn) async {
      final currency = await txn.query('currencies', where: 'code = ?', whereArgs: [currencyCode], limit: 1);
      if (currency.isEmpty) throw Exception('العملة المحددة غير معرفة في إعدادات العملات');
      final boxId = id();
      final accountId = 'acc_box_$boxId';
      await txn.insert('accounts', {'id':accountId,'name':'صندوق: ${name.trim()}','type':'ASSET'});
      await txn.insert('cashboxes', {'id':boxId,'name':name.trim(),'currency_code':currencyCode,'account_id':accountId,'created_at':DateTime.now().toIso8601String()});
      if (openingBalance > 0) {
        final headerId = 'h_open_box_$boxId';
        await txn.insert('journal_headers', {'id':headerId,'date':DateTime.now().toIso8601String(),'description':'رصيد افتتاحي لصندوق ${name.trim()}','tx_type':'INITIAL'});
        await txn.insert('journal_lines', {'id':'${headerId}_1','header_id':headerId,'account_id':accountId,'debit':openingBalance,'credit':0,'note':'رصيد الصندوق الافتتاحي','currency_code':currencyCode});
        await txn.insert('journal_lines', {'id':'${headerId}_2','header_id':headerId,'account_id':'acc_equity','debit':0,'credit':openingBalance,'note':'مقابل الرصيد الافتتاحي','currency_code':currencyCode});
      }
      return 1;
    });
  }

  Future<void> transferCashboxFunds({
    required String fromCashboxId,
    required String toCashboxId,
    required double amount,
    String description = '',
  }) async {
    if (!amount.isFinite || amount <= 0 || fromCashboxId == toCashboxId) {
      throw Exception('تحقق من الصندوقين وقيمة التحويل');
    }
    final db = await database;
    await db.transaction((txn) async {
      final source = await txn.query('cashboxes',
          where: 'id = ? AND is_active = 1', whereArgs: [fromCashboxId], limit: 1);
      final destination = await txn.query('cashboxes',
          where: 'id = ? AND is_active = 1', whereArgs: [toCashboxId], limit: 1);
      if (source.isEmpty || destination.isEmpty) {
        throw Exception('يجب اختيار صندوقين نشطين');
      }
      final from = source.first;
      final to = destination.first;
      if (from['currency_code'] != to['currency_code']) {
        throw Exception('التحويل المباشر يتطلب تطابق العملة؛ استخدم عملية صرف عملة منفصلة عند اختلاف العملتين');
      }
      final currency = from['currency_code'] as String;
      final sourceAccount = from['account_id'] as String;
      final destinationAccount = to['account_id'] as String;
      final balanceRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(debit-credit),0) AS balance FROM journal_lines WHERE account_id = ? AND currency_code = ?',
        [sourceAccount, currency],
      );
      final available = (balanceRows.first['balance'] as num).toDouble();
      if (available + 0.000001 < amount) {
        throw Exception('رصيد الصندوق المصدر غير كافٍ لإتمام التحويل');
      }
      final now = DateTime.now().toIso8601String();
      final transactionId = id();
      final headerId = 'h_transfer_$transactionId';
      final memo = description.trim().isEmpty
          ? 'تحويل من ${from['name']} إلى ${to['name']}'
          : description.trim();
      await txn.insert('journal_headers', {
        'id': headerId, 'date': now, 'description': memo, 'tx_type': 'TRANSFER',
      });
      await txn.insert('journal_lines', {
        'id': '${headerId}_1', 'header_id': headerId,
        'account_id': sourceAccount, 'debit': 0, 'credit': amount,
        'note': 'تحويل إلى ${to['name']}', 'currency_code': currency,
      });
      await txn.insert('journal_lines', {
        'id': '${headerId}_2', 'header_id': headerId,
        'account_id': destinationAccount, 'debit': amount, 'credit': 0,
        'note': 'تحويل من ${from['name']}', 'currency_code': currency,
      });
      await txn.insert('cashbox_transactions', {
        'id': '${transactionId}_out', 'cashbox_id': fromCashboxId,
        'direction': 'OUT', 'amount': amount, 'currency_code': currency,
        'date': now, 'description': memo, 'account_id': destinationAccount,
        'journal_header_id': headerId,
      });
      await txn.insert('cashbox_transactions', {
        'id': '${transactionId}_in', 'cashbox_id': toCashboxId,
        'direction': 'IN', 'amount': amount, 'currency_code': currency,
        'date': now, 'description': memo, 'account_id': sourceAccount,
        'journal_header_id': headerId,
      });
    });
  }

  Future<List<Map<String,Object?>>> cashboxBalances() async {
    final db = await database;
    return db.rawQuery('''SELECT c.*, COALESCE(SUM(j.debit-j.credit),0) AS balance
      FROM cashboxes c LEFT JOIN journal_lines j ON j.account_id=c.account_id AND j.currency_code=c.currency_code
      WHERE c.is_active=1 GROUP BY c.id ORDER BY c.created_at''');
  }

  Future<List<Map<String,Object?>>> cashboxTransactions(String cashboxId, {int limit = 20}) async =>
      (await database).rawQuery('''SELECT t.*, a.name AS account_name
        FROM cashbox_transactions t
        LEFT JOIN accounts a ON a.id=t.account_id
        WHERE t.cashbox_id=?
        ORDER BY t.date DESC LIMIT ?''', [cashboxId, limit]);

  Future<List<Map<String,Object?>>> accountsForCashbox() async =>
      (await database).rawQuery("""SELECT a.* FROM accounts a
        WHERE a.id NOT IN ('acc_cash','acc_bank')
        AND a.id NOT IN (SELECT account_id FROM cashboxes)
        ORDER BY a.name""");

  Future<void> recordCashboxMovement({required String cashboxId, required String direction,
    required double amount, required String description, required String contraAccountId,
    bool rememberClassification = false}) async {
    if (!amount.isFinite || amount <= 0 || (direction != 'IN' && direction != 'OUT')) {
      throw Exception('قيمة الحركة أو نوعها غير صحيح');
    }
    final db = await database;
    await db.transaction((txn) async {
      final boxes = await txn.query('cashboxes', where:'id = ? AND is_active = 1', whereArgs:[cashboxId], limit:1);
      if (boxes.isEmpty) throw Exception('الصندوق غير موجود أو غير نشط');
      final accounts = await txn.query('accounts', where:'id = ?', whereArgs:[contraAccountId], limit:1);
      final otherCashboxes = await txn.query('cashboxes', where:'account_id = ?', whereArgs:[contraAccountId], limit:1);
      if (accounts.isEmpty || contraAccountId == boxes.first['account_id'] || otherCashboxes.isNotEmpty) {
        throw Exception('الحساب المقابل غير صالح؛ تحويل الأموال بين الصناديق يحتاج عملية تحويل مخصصة');
      }
      final headerId = 'h_${id()}';
      final now = DateTime.now().toIso8601String();
      final cashAccount = boxes.first['account_id'] as String;
      await txn.insert('journal_headers', {'id':headerId,'date':now,'description':description.trim().isEmpty?'حركة صندوق':description.trim(),'tx_type':direction == 'IN'?'CASH_IN':'CASH_OUT'});
      if (direction == 'IN') {
        await txn.insert('journal_lines', {'id':'${headerId}_1','header_id':headerId,'account_id':cashAccount,'debit':amount,'credit':0,'note':'إيداع في الصندوق','currency_code':boxes.first['currency_code']});
        await txn.insert('journal_lines', {'id':'${headerId}_2','header_id':headerId,'account_id':contraAccountId,'debit':0,'credit':amount,'note':'الحساب المقابل','currency_code':boxes.first['currency_code']});
      } else {
        await txn.insert('journal_lines', {'id':'${headerId}_1','header_id':headerId,'account_id':contraAccountId,'debit':amount,'credit':0,'note':'الحساب المقابل','currency_code':boxes.first['currency_code']});
        await txn.insert('journal_lines', {'id':'${headerId}_2','header_id':headerId,'account_id':cashAccount,'debit':0,'credit':amount,'note':'صرف من الصندوق','currency_code':boxes.first['currency_code']});
      }
      await txn.insert('cashbox_transactions', {'id':id(),'cashbox_id':cashboxId,'direction':direction,'amount':amount,'currency_code':boxes.first['currency_code'],'date':now,'description':description.trim(),'account_id':contraAccountId,'journal_header_id':headerId});
      final keyword = description.trim().toLowerCase();
      if (rememberClassification && keyword.length >= 3) {
        final found = await txn.query('learning_rules', where:'keyword = ? AND account_id = ?', whereArgs:[keyword,contraAccountId], limit:1);
        if (found.isEmpty) {
          await txn.insert('learning_rules', {'id':id(),'keyword':keyword,'account_id':contraAccountId,'use_count':1,'created_at':now,'updated_at':now});
        } else {
          await txn.update('learning_rules', {'use_count':(found.first['use_count'] as int)+1,'updated_at':now}, where:'id = ?', whereArgs:[found.first['id']]);
        }
      }
    });
  }

  Future<String?> suggestAccountForDescription(String description) async {
    final value = description.trim().toLowerCase();
    if (value.length < 3) return null;
    final rows = await (await database).rawQuery('''SELECT account_id FROM learning_rules
      WHERE ? LIKE '%' || keyword || '%' ORDER BY use_count DESC, updated_at DESC LIMIT 1''',[value]);
    return rows.isEmpty ? null : rows.first['account_id'] as String?;
  }

  Future<List<Map<String,Object?>>> learningRules() async =>
      (await database).rawQuery('''SELECT l.*, a.name AS account_name FROM learning_rules l
        LEFT JOIN accounts a ON a.id=l.account_id ORDER BY l.use_count DESC, l.updated_at DESC''');

  /// ملخص التقارير الشهرية وحركات الصناديق، مع فصل حركات النقد حسب العملة.
  Future<Map<String, dynamic>> advancedReport() async {
    final db = await database;
    final monthly = await db.rawQuery("""
      SELECT strftime('%Y-%m', date) AS month,
        COUNT(*) AS invoice_count,
        COALESCE(SUM(CASE WHEN type = 'SALE' THEN total ELSE 0 END), 0) AS sales,
        COALESCE(SUM(CASE WHEN type = 'SUPPLY' THEN total ELSE 0 END), 0) AS purchases
      FROM invoices
      WHERE date >= date('now', 'start of month', '-11 months')
      GROUP BY strftime('%Y-%m', date)
      ORDER BY month
    """);
    final cashMovements = await db.rawQuery("""
      SELECT currency_code,
        COALESCE(SUM(CASE WHEN direction = 'IN' THEN amount ELSE 0 END), 0) AS cash_in,
        COALESCE(SUM(CASE WHEN direction = 'OUT' THEN amount ELSE 0 END), 0) AS cash_out
      FROM cashbox_transactions
      GROUP BY currency_code
      ORDER BY currency_code
    """);
    return {'monthly': monthly, 'cash_movements': cashMovements};
  }

  /// تحليل الربحية بتكلفة الوحدة المحفوظة وقت البيع، مع تمييز السجلات القديمة.
  Future<List<Map<String,Object?>>> profitMarginAnalysis({int limit = 8}) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT ii.product_id, ii.name,
        SUM(ii.quantity) AS sold_quantity,
        SUM(ii.total - COALESCE(ii.tax_amount, 0)) AS net_sales,
        CASE WHEN SUM(ii.quantity) > 0
          THEN SUM(ii.total - COALESCE(ii.tax_amount, 0)) / SUM(ii.quantity) ELSE 0 END AS average_sale_price,
        SUM(ii.quantity * COALESCE(ii.unit_cost, p.cost, 0)) AS estimated_cost,
        SUM(CASE WHEN ii.unit_cost IS NULL THEN ii.quantity ELSE 0 END) AS legacy_quantity,
        SUM(ii.quantity) AS total_quantity
      FROM invoice_items ii
      INNER JOIN invoices i ON i.id = ii.invoice_id
      LEFT JOIN products p ON p.id = ii.product_id
      WHERE i.type = 'SALE'
      GROUP BY ii.product_id, ii.name
      HAVING SUM(ii.quantity) > 0
      ORDER BY SUM(ii.total - COALESCE(ii.tax_amount, 0)) DESC
    ''');
    final result = <Map<String,Object?>>[];
    for (final row in rows) {
      final quantity = (row['sold_quantity'] as num?)?.toDouble() ?? 0;
      final sales = (row['net_sales'] as num?)?.toDouble() ?? 0;
      final averagePrice = (row['average_sale_price'] as num?)?.toDouble() ?? 0;
      final estimatedCost = (row['estimated_cost'] as num?)?.toDouble() ?? 0;
      final legacyQuantity = (row['legacy_quantity'] as num?)?.toDouble() ?? 0;
      final grossProfit = sales - estimatedCost;
      final margin = sales > 0 ? (grossProfit / sales) * 100 : 0.0;
      final averageCost = quantity > 0 ? estimatedCost / quantity : 0.0;
      final targetPrice = averageCost > 0 ? averageCost / 0.70 : null;
      final recommendation = averageCost <= 0
          ? 'أدخل تكلفة الصنف لتوليد توصية سعرية موثوقة.'
          : margin < 10
              ? 'هامش منخفض: راجع تكلفة الشراء والخصومات قبل تعديل السعر.'
              : margin < 25
                  ? 'هامش متوسط: اختبر زيادة تدريجية وراقب تغير حجم المبيعات.'
                  : 'هامش جيد: حافظ على السعر وراقب ثبات الطلب.';
      result.add({
        'product_id': row['product_id'],
        'name': row['name'],
        'sold_quantity': quantity,
        'net_sales': sales,
        'average_sale_price': averagePrice,
        'average_unit_cost': averageCost,
        'estimated_cost': estimatedCost,
        'gross_profit': grossProfit,
        'margin_percent': margin,
        'suggested_price': targetPrice,
        'is_historical_cost': legacyQuantity <= 0.000001,
        'legacy_quantity': legacyQuantity,
        'recommendation': recommendation,
      });
    }
    result.sort((a,b) => ((b['gross_profit'] as num).toDouble())
        .compareTo((a['gross_profit'] as num).toDouble()));
    return result.take(limit).toList();
  }

  Future<List<Map<String,Object?>>> journalIntegrityIssues() async {
    final db = await database;
    return db.rawQuery('''SELECT h.id, h.date, h.description,
      COALESCE(l.currency_code, 'YER') AS currency_code,
      COALESCE(SUM(l.debit),0) AS debit_total,
      COALESCE(SUM(l.credit),0) AS credit_total,
      COUNT(l.id) AS line_count
      FROM journal_headers h
      LEFT JOIN journal_lines l ON l.header_id=h.id
      GROUP BY h.id, l.currency_code
      HAVING COUNT(l.id) < 2
        OR ABS(COALESCE(SUM(l.debit),0)-COALESCE(SUM(l.credit),0)) > 0.005
      ORDER BY h.date DESC''');
  }

  Future<Map<String,dynamic>> exportAll() async {
    final db = await database;
    return db.transaction((txn) async {
      final result = <String,dynamic>{'format':'nasser-soft-sqlite-backup','version':5,'createdAt':DateTime.now().toIso8601String()};
      for (final table in ['accounts','parties','products','employees','invoices','invoice_items','journal_headers','journal_lines','settings','currencies','cashboxes','cashbox_transactions','learning_rules','vouchers','warehouses','warehouse_stock','stock_movements']) {
        result[table] = await txn.query(table);
      }
      return result;
    });
  }

  Future<void> importAll(Map<String,dynamic> data) async {
    if (data['format'] != 'nasser-soft-sqlite-backup' || (data['version'] != 1 && data['version'] != 2 && data['version'] != 3 && data['version'] != 4 && data['version'] != 5)) throw Exception('ملف النسخة الاحتياطية غير مدعوم');
    final db = await database;
    final tables = ['journal_lines','journal_headers','invoice_items','invoices','employees','vouchers','cashbox_transactions','cashboxes','stock_movements','warehouse_stock','products','parties','warehouses','accounts','currencies','settings','learning_rules'];
    await db.transaction((txn) async {
      for (final table in tables) { await txn.delete(table); }
      for (final table in tables.reversed) {
        final list = data[table];
        if (list is List) {
          for (final row in list) { await txn.insert(table, Map<String,Object?>.from(row as Map)); }
        }
      }
      await _createAdvancedTables(txn);
      await _createWarehouseTables(txn,migrateLegacyStock:true);
    });
  }

  Future<List<Map<String,Object?>>> invoiceItems(String id) async =>
      (await database).query('invoice_items', where:'invoice_id = ?', whereArgs:[id]);
}
