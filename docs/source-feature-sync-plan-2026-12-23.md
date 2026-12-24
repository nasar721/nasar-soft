# Nasser Soft source-feature integration plan

Date: 2026-12-23

## Scope and safety boundary

Target repository: `nasar721/nasar-soft`
Target baseline: `main` at `f379250b2311aeb1f860396ae2ff369d1ff4fdf9`
Source repository: `nasar721/nasardhwrh-ai`
Source baseline reviewed: `main` at `cace8d22288ba94d83649819f20de4a0d7044470`

This branch intentionally contains an integration plan only. No accounting code, database migration, secrets, tokens, or user data are copied by this commit.

## Existing pull-request dependency review

- PR #13 (`fix/accounting-reports-and-balances-2026-12-22`) targets `main`. Keep it as the first review layer for journal validation and balance/report corrections. It is not approved for merge by this plan.
- PR #14 (`feat/import-advanced-reports-2026-12-22`) targets PR #13's branch. Keep it stacked on PR #13 until PR #13 is reviewed; do not retarget it to `main` because that would bypass its dependency.
- PR #15 (`feat/android-cashboxes-reports-learning-v1`) targets `fix/flutter-material-ui-migration`. Its head contains 78 commits ahead of current `main` in the direct compare, with 6 changed files and substantial database/application changes. It must not be retargeted to `main` without reconstructing/rebasing the intended commit range and reviewing every migration. The observed Actions run failed; a prior successful build report is not sufficient to claim current CI is green.

## Feature disposition from source review

| Feature | Disposition | Safe implementation boundary |
|---|---|---|
| Dashboard and visual refresh | Adapt | Rebuild using native Flutter widgets; no React component copy |
| Cost centers | Adapt | Add explicit dimensions and reports; no duplicate ledgers or balances |
| Delivery notifications | Adapt | Link to existing invoices; notifications do not post financial entries |
| Installments and collections | Adapt | Each collection must be an atomic, balanced journal posting linked to receivables/payables |
| Multi-warehouse inventory | Adapt / high risk | Versioned SQLite migration, per-warehouse stock ledger, idempotent opening-stock migration and rollback tests |
| Profit margin analytics | Adapt | Calculate from persisted invoice cost and returns; label estimates and handle currency consistently |
| AI pricing recommendations | Restricted | Advisory only, opt-in, no automatic price changes or journal postings |
| Online AI/server proxy | Do not copy | Requires separate secret management, consent, data minimization and security review |

## Mandatory accounting invariants

1. Every posted journal entry balances by currency; do not net different currencies together.
2. A financial write and its journal lines commit or roll back in one SQLite transaction.
3. No parallel balance store: balances are derived from the authoritative journal/party ledger.
4. Inventory changes require a corresponding stock movement record; returns use linked reversal workflows, not arbitrary negative quantities.
5. Migrations preserve existing records, are idempotent, and are covered by upgrade and backup/restore tests.
6. AI output is advisory only and never creates or edits accounting entries.
7. No secrets, API keys, access tokens, or user records are imported.

## Proposed implementation order

1. Review PR #13's balance, opening-equity and journal validation logic; add regression tests for opening balances, receivables/payables, and the accounting equation.
2. Review PR #14's reports and cashbox calculations against the authoritative journal and multi-currency rules; keep it dependent on PR #13.
3. Reconstruct PR #15 as small, independently reviewable commits from the current `main` baseline; do not merge its 78-commit branch wholesale.
4. Implement warehouse schema and migration tests before exposing multi-warehouse UI.
5. Implement installment collection and returns through a single atomic posting service.
6. Add PDF/thermal printing, barcode lookup and POS as independent UI/workflow changes.
7. Add optional AI analytics only after offline-first and data-protection review.

## Verification status

- Repository access and branch creation: verified.
- Current source and target baseline SHAs: verified.
- PR #13/#14/#15 dependency and direct-compare findings: verified from GitHub metadata/diffs.
- This plan file: added on an isolated branch.
- Accounting implementation, Flutter analysis, automated tests, emulator verification and release build for this new branch: not run; this branch changes documentation only.
- No PR merged, no production deployment, and neither `main` nor the source repository was modified.
