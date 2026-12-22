# Nasser Soft source import audit

Date: 2026-12-23

## Inputs reviewed
- `nasser-soft-nov-17-2026-5-16-57-am.zip`: React/Vite application with accounting, sales, purchases, warehouses, POS, installments, metering, reports, account chart, messaging, print center, backup/security settings, AI assistant, and barcode scanning modules.
- `copy-of-nasser-soft---ناصر-سوفت (2).zip`: React/Vite accounting prototype with dashboard, transactions, cashier, warehouse, HR, parties, invoices, reports, inventory report, and settings.

These are reference implementations, not production-ready Android modules. The Flutter/SQLite app remains the target and its accounting database is authoritative.

## Feature parity against current Flutter Android app

| Capability | Source archives | Flutter branch status | Decision |
|---|---|---|---|
| Dashboard, products, parties, invoices | Both | Implemented | Keep native implementation; compare edge cases only |
| Double-entry journal and account balances | Source 2 | Implemented in SQLite | Keep SQLite posting logic; add reconciliation tests |
| Cashboxes and guided classification learning | Neither as a complete equivalent | Implemented | Preserve existing implementation |
| Vouchers and invoice settlement | Source 2 concepts | Implemented | Preserve existing implementation |
| Profit/margin reports | Source 1 and 2 | Implemented locally | Preserve; do not label deterministic calculations as generative AI |
| Multiple warehouses and stock transfers | Source 1 and 2 | Not implemented as independent warehouse stock | High priority; requires warehouse-aware inventory schema |
| Barcode scanning and product lookup | Source 1 | Not implemented | High priority after inventory schema |
| Installment schedules and collections | Source 1 | Not implemented | High priority; collections must post balanced entries |
| POS / quick cashier | Source 1 and 2 | Not implemented as a dedicated fast-sale screen | Medium priority; reuse invoice posting service |
| Metering / dimensions calculator | Source 1 | Not implemented | Medium priority; standalone calculator first |
| Print center, thermal paper templates, PDF | Source 1 | Basic text sharing only | High priority; implement local PDF and print formats |
| Chart of accounts management | Source 1 | Basic seeded accounts and journal UI | Medium priority; controlled account CRUD with integrity checks |
| Employee management / HR | Source 2 | Employee table only; no full workflow | Lower priority until payroll accounting is specified |
| Messaging / WhatsApp / SMS | Source 1 | Share-sheet support only | Medium priority; user-initiated sharing only |
| Backup/security settings | Source 1 | Local JSON backup/restore exists | Improve validation, encryption and restore tests |
| AI assistant / invoice parsing | Both | Not implemented as online assistant | Optional; never embed API keys in the APK; offline core must work without it |
| Returns (sales/purchase) | Source 1 | Not implemented as explicit return workflows | High priority; implement as reverse journal + stock movements, not negative invoices |

## Import rules
1. Do not copy React components into Flutter. Rebuild workflows with native Flutter widgets and repository/database services.
2. Do not import `.env.local`, API keys, tokens, credentials, or generated secrets. The second archive contains a `.env.local`; its values are intentionally excluded from this project.
3. Keep the app usable offline. Any online AI or sync feature must be optional and isolated behind an interface.
4. All financial writes must use a single SQLite transaction and produce balanced journal entries.
5. Never mutate inventory, invoice totals, or account balances from a UI-only calculation.
6. Preserve existing database migrations and backup compatibility. New schema changes require a versioned migration and restore tests.
7. Do not merge into `main` as part of source import work.

## Recommended implementation sequence
1. Add warehouse master data, warehouse-product balances, stock movement ledger, and safe migration from the current single-stock quantity.
2. Add sales/purchase returns with linked original documents and reversal postings.
3. Add installment plans and collection transactions linked to receivables/payables.
4. Add barcode field/index and camera scanning UI.
5. Add invoice PDF generation and configurable A4/A5/80mm/58mm print templates.
6. Add quick POS using the same validated invoice service.
7. Add metering calculator, account management, messaging shortcuts, and employee workflows.
8. Consider optional AI features only after secret handling, consent, and offline fallback are designed.

## Validation gates
- `flutter analyze` passes.
- Unit/integration tests cover migration from the existing schema, posting balance, stock movement, backup/restore, and rollback on invalid transactions.
- Release APK builds from the feature branch.
- Emulator launch and screenshot capture succeed before calling the build visually verified.
