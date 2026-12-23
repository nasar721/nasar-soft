import 'package:flutter_test/flutter_test.dart';
import 'package:nasser_soft/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final databasePath = p.join(await databaseFactory.getDatabasesPath(), 'nasser_soft.db');
    await databaseFactory.deleteDatabase(databasePath);
  });

  test('warehouse, invoice rollback, voucher settlement and backup workflows stay consistent', () async {
    final appDb = AppDatabase.instance;
    final sql = await appDb.database;

    await appDb.addProduct({
      'id': 'test_product_warehouse',
      'name': 'صنف اختبار المستودعات',
      'sku': 'TEST-WH-01',
      'category': 'اختبار',
      'price': 15.0,
      'cost': 8.0,
      'quantity': 10.0,
      'created_at': DateTime.now().toIso8601String(),
    });
    await appDb.createWarehouse(name: 'مستودع الاختبار');

    final warehouses = await appDb.rows('warehouses', orderBy: 'name');
    final destination = warehouses.singleWhere(
      (row) => row['name'] == 'مستودع الاختبار',
    );
    final destinationId = destination['id'] as String;

    await appDb.transferWarehouseStock(
      productId: 'test_product_warehouse',
      fromWarehouseId: 'warehouse_main',
      toWarehouseId: destinationId,
      quantity: 4,
      notes: 'اختبار تحويل',
    );

    final sourceRows = await appDb.warehouseBalances('warehouse_main');
    final destinationRows = await appDb.warehouseBalances(destinationId);
    final source = sourceRows.singleWhere(
      (row) => row['product_id'] == 'test_product_warehouse',
    );
    final target = destinationRows.singleWhere(
      (row) => row['product_id'] == 'test_product_warehouse',
    );
    expect((source['quantity'] as num).toDouble(), 6);
    expect((target['quantity'] as num).toDouble(), 4);

    final movements = await appDb.stockMovementReport(destinationId);
    expect(movements.where((row) => row['movement_type'] == 'TRANSFER_IN'), hasLength(1));

    final summary = await appDb.warehouseStockSummary();
    final summaryRow = summary.singleWhere(
      (row) => row['warehouse_id'] == destinationId,
    );
    expect((summaryRow['stock_value'] as num).toDouble(), 32);

    await expectLater(
      appDb.transferWarehouseStock(
        productId: 'test_product_warehouse',
        fromWarehouseId: 'warehouse_main',
        toWarehouseId: destinationId,
        quantity: 100,
      ),
      throwsException,
    );
    final afterRejectedTransfer = await appDb.warehouseBalances('warehouse_main');
    expect(
      (afterRejectedTransfer.singleWhere(
        (row) => row['product_id'] == 'test_product_warehouse',
      )['quantity'] as num).toDouble(),
      6,
    );

    await appDb.createInvoice(
      type: 'SALE',
      partyName: 'عميل اختبار',
      items: [
        {'product_id': 'test_product_warehouse', 'quantity': 2.0, 'price': 15.0, 'discount': 0.0},
      ],
      paid: 0,
      warehouseId: destinationId,
    );
    await appDb.createInvoice(
      type: 'SUPPLY',
      partyName: 'مورد اختبار',
      items: [
        {'product_id': 'test_product_warehouse', 'quantity': 3.0, 'price': 10.0, 'discount': 0.0},
      ],
      paid: 0,
      warehouseId: destinationId,
    );
    final afterInvoices = await appDb.warehouseBalances(destinationId);
    expect(
      (afterInvoices.singleWhere(
        (row) => row['product_id'] == 'test_product_warehouse',
      )['quantity'] as num).toDouble(),
      5,
    );
    final productRows = await appDb.rows('products');
    expect(
      (productRows.singleWhere(
        (row) => row['id'] == 'test_product_warehouse',
      )['quantity'] as num).toDouble(),
      11,
    );

    // A failed sale must roll back the invoice, journal and inventory writes together.
    final invoicesBeforeFailure = await sql.query('invoices');
    final journalsBeforeFailure = await sql.query('journal_headers');
    await expectLater(
      appDb.createInvoice(
        type: 'SALE',
        partyName: 'فاتورة يجب أن تتراجع',
        items: [
          {'product_id': 'test_product_warehouse', 'quantity': 999.0, 'price': 15.0, 'discount': 0.0},
        ],
        paid: 0,
        warehouseId: destinationId,
      ),
      throwsException,
    );
    expect(await sql.query('invoices'), hasLength(invoicesBeforeFailure.length));
    expect(await sql.query('journal_headers'), hasLength(journalsBeforeFailure.length));
    final stockAfterFailure = await appDb.warehouseBalances(destinationId);
    expect(
      (stockAfterFailure.singleWhere(
        (row) => row['product_id'] == 'test_product_warehouse',
      )['quantity'] as num).toDouble(),
      5,
    );

    // A linked receipt must reduce the invoice balance and create balanced journal lines.
    final saleInvoices = await sql.query(
      'invoices',
      where: 'party_name = ? AND type = ?',
      whereArgs: ['عميل اختبار', 'SALE'],
    );
    expect(saleInvoices, hasLength(1));
    final saleInvoiceId = saleInvoices.single['id'] as String;
    await appDb.recordPartyVoucher(
      type: 'RECEIPT',
      partyName: 'عميل اختبار',
      invoiceId: saleInvoiceId,
      cashboxId: 'box_main',
      amount: 10,
    );
    final settledInvoice = (await sql.query(
      'invoices',
      where: 'id = ?',
      whereArgs: [saleInvoiceId],
    )).single;
    expect((settledInvoice['paid_amount'] as num).toDouble(), 10);
    expect((settledInvoice['balance_amount'] as num).toDouble(), 20);
    expect(await appDb.journalIntegrityIssues(), isEmpty);

    final backup = await appDb.exportAll();
    expect(backup['warehouses'], isA<List>());
    expect(backup['warehouse_stock'], isA<List>());
    expect(backup['stock_movements'], isA<List>());
    expect(backup['vouchers'], isA<List>());

    await appDb.importAll(backup);
    final restored = await appDb.warehouseBalances(destinationId);
    final restoredRow = restored.singleWhere(
      (row) => row['product_id'] == 'test_product_warehouse',
    );
    // The restored balance includes the sale (−2) and supply (+3) after the transfer.
    expect((restoredRow['quantity'] as num).toDouble(), 5);
    final restoredInvoice = (await sql.query(
      'invoices',
      where: 'id = ?',
      whereArgs: [saleInvoiceId],
    )).single;
    expect((restoredInvoice['balance_amount'] as num).toDouble(), 20);
    expect(await appDb.journalIntegrityIssues(), isEmpty);

    await sql.close();
  });
}
