# External Feature Extraction Matrix — Nasser Soft

## Scope
Analysis branch only. Keep the product local-first and preserve the existing IndexedDB/SQLite paths. No data migration, production change or deployment is performed here. No ERPNext source code is copied.

## Current project surfaces inspected
- Web modules: `components/InvoiceModule.tsx`, `components/TransactionForm.tsx`, `components/TransactionList.tsx`, `components/InventoryReport.tsx`, `components/Warehouse.tsx`, `components/Reports.tsx`, `components/BackupRestore.tsx`, `lib/storage.ts`.
- Android/local database: `mobile/lib/database/app_database.dart`.
- Related richer NASSER reference project: `nasar-dhwrh-ai/src/components/ChartOfAccountsView.tsx`, `InvoiceFormView.tsx`, `ReportsView.tsx`, `VaultsView.tsx`, `WarehousesView.tsx`, `PrintCenterView.tsx`.

## Extraction matrix

| Public source | Exact upstream modules worth studying | NASSER destination | Decision |
|---|---|---|---|
| ERPNext (GPL-3.0) | `erpnext/accounts/doctype/journal_entry/{journal_entry.py,services/gl_composer.py,services/reference_validator.py,test_journal_entry.py}`; `erpnext/accounts/doctype/payment_entry/{payment_entry.py,services/gl_composer.py,test_payment_entry.py}`; `erpnext/accounts/doctype/purchase_invoice/purchase_invoice.py`; financial report engine and P&L dashboard chart modules | `components/TransactionForm.tsx`, `components/InvoiceModule.tsx`, `components/Reports.tsx`, and Android DB schema | Use as domain/behavior reference only. GPL compatibility review required before copying or adapting code. |
| ERPNext stock/selling/buying | Item, warehouse, stock-entry, sales-invoice and purchase-invoice DocTypes and their tests | `components/Warehouse.tsx`, `components/InventoryReport.tsx`, invoice flows | Extract validation rules and test scenarios, not framework code. |
| Supabase (Apache-2.0 project) | Offline sync is not a direct replacement for local persistence; inspect Auth, RLS, migrations and backup/storage patterns | Future optional sync/backup adapter only | Keep offline mode functional without network; cloud sync must be opt-in and conflict-aware. |
| LangGraph (MIT) | SQLite checkpoint/store modules and graph state model | Optional background reconciliation/import assistant | Do not put AI in the accounting write path; all ledger mutations remain deterministic and user-confirmed. |
| CrewAI (MIT) | Agent/task orchestration and tool boundary patterns | Optional report explanation and pricing-analysis worker | Read-only analytics first; no autonomous invoice, journal or stock mutation. |
| Mixpost (AGPL) | Not relevant to accounting | None | Exclude. |

## Priority feature candidates
1. Double-entry posting invariants: balanced debits/credits, immutable posted entries and reversal workflow.
2. Payment allocation, partial settlement and receivable/payable aging.
3. Stock movement ledger and invoice-to-stock consistency.
4. Profit and gross-margin reporting by item/category/period, with transparent calculation definitions.
5. Backup/restore validation, versioned schema migrations and export integrity.
6. Multi-currency handling with explicit exchange-rate source/date and rounding policy.

## Non-negotiable safeguards
- Preserve offline-first operation and current data; schema changes require forward migration plus tested backup/restore.
- No automatic destructive migration, bulk correction or silent journal posting.
- AI may explain reports and suggest review points; it must not invent accounting entries or silently change prices.
- Test decimal precision, rounding, partial payments, returns, voids, stock shortage and interrupted saves.

## Licensing
ERPNext is GPL-3.0. Do not copy/adapt its implementation into this project until compatibility and distribution obligations are reviewed. LangGraph/CrewAI are MIT; preserve notices if reused. This matrix contains paths and design observations only.
