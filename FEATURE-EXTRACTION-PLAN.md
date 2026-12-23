# Feature Extraction Plan — Nasser Soft

Status: research branch only. No production code changed, no deployment, no merge.

## Target outcomes
- Preserve current accounting behavior and local-first operation.
- Improve ledger correctness, inventory valuation, multi-currency, cashboxes and reports.
- Keep Android SQLite transactions consistent with the web implementation.
- Introduce migrations, backups and auditability before any sync feature.

## Public reference modules to study
- ERPNext: `erpnext/accounts/doctype/sales_invoice/sales_invoice.py` and tests; `journal_entry/journal_entry.py` and tests; `payment_entry`, `general_ledger.py`.
- ERPNext: `erpnext/stock/stock_ledger.py`, `valuation.py`, `doctype/stock_ledger_entry`, `doctype/item`, `doctype/warehouse`.
- Supabase: authenticated server-side functions and RLS patterns only if/when cloud sync is introduced.

## Existing project locations to compare
- `mobile/lib/database/app_database.dart` and `mobile/README.md` (SQLite, foreign keys, WAL and transaction-based sales/purchases).
- `components/`, `services/`, `lib/storage.ts`, and the current accounting/inventory reports.
- Compare selected feature candidates from `nasar-dhwrh-ai/src/components/{VaultsView,WarehousesView,BarcodeScannerModal,ReportsView,BackupSecuritySettingsView}.tsx` and `src/utils/` before porting.

## Implementation priorities
1. Define invariants for double-entry postings, stock quantities and valuation before changing code.
2. Add migration/version tests for SQLite and backup/restore round trips.
3. Add cashbox transfers, multi-currency and exchange-rate history without breaking existing balances.
4. Add barcode lookup, multi-warehouse transfers and stocktake audit trails.
5. Add margin/profit reports with transparent formulas and test fixtures.
6. Verify Android builds and test real-device backup/restore before release.

## Licensing
ERPNext is GPL-3.0. Do not copy its implementation into this project without a deliberate GPL compatibility review. Use domain behavior as a reference and implement independently. Supabase is Apache-2.0.
