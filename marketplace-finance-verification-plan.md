# Marketplace Finance Verification Plan

This is a manual verification checklist for the finance migrations in this branch.
It is not an instruction to run writes against production. Run write-path tests only
in a disposable/staging Supabase project with test users and test data.

## Gate 0 — Read-only preflight

- [ ] Run `marketplace-finance-preflight.sql` in Supabase SQL Editor.
- [ ] Confirm all required tables and columns exist.
- [ ] Compare installed RPC signatures and SECURITY DEFINER flags with the proposed SQL.
- [ ] Review RLS state, policies, and anon/authenticated EXECUTE grants.
- [ ] Confirm the ledger unique constraint on `(order_id, entry_type)`.
- [ ] Confirm payout status constraints and payment-reference/snapshot columns.
- [ ] Review existing ledger balances by currency and historical payout requests before adopting IDR-only withdrawal rules.
- [ ] Reconcile any legacy payout already paid or pending against actual transfer records; do not assume old requests were IDR-funded.
- [ ] Stop if any required table, column, constraint, or function signature differs.
- [ ] Save the query results and take a database backup before any migration.

## Gate 1 — Existing data reconciliation

- [ ] Group existing finance ledger rows by currency and entry type.
- [ ] Sum pending, approved, paid, and rejected payout requests separately.
- [ ] Compare historical payout requests with the currency mix and actual transfer evidence.
- [ ] Investigate negative IDR available balance or legacy payout requests funded by non-IDR credits.
- [ ] Do not rewrite, delete, or reclassify ledger history without a separately reviewed reconciliation plan.

## Gate 2 — Identity and permission checks (staging)

- [ ] Authenticated admin identity matches the exact email guard used by the SQL functions.
- [ ] Non-admin authenticated user is rejected by every admin RPC.
- [ ] Anonymous role cannot execute admin or seller finance RPCs.
- [ ] Seller can read only their own payout requests and finance ledger rows.
- [ ] Seller cannot directly insert/update finance ledger or payout rows.

## Gate 3 — Payment state machine (staging only)

- [ ] A newly created order starts with `payment_status = 'not_enabled'`.
- [ ] Attempting admin confirmation for `not_enabled` is rejected.
- [ ] Confirmation for an order not yet `completed` is rejected.
- [ ] Confirmation for a completed `unpaid` test order succeeds with a valid reference.
- [ ] Confirmation stores `paid_at`, payment reference, and commission snapshot.
- [ ] A second confirmation attempt is rejected.
- [ ] An order with an invalid/empty/oversized reference is rejected.

## Gate 4 — Ledger integrity (staging only)

- [ ] Finance sync creates one commission row and one seller-credit row per eligible paid order.
- [ ] Running finance sync again inserts zero duplicate rows.
- [ ] Returned inserted-row count equals the rows actually inserted by both ledger inserts.
- [ ] Commission and seller credit use the order's saved commission snapshot, not a later setting.
- [ ] Unpaid, not-enabled, cancelled, or incomplete orders create no ledger rows.
- [ ] IDR totals are reported separately; foreign-currency credits do not inflate IDR payout balance.

## Gate 5 — Payout controls (staging only)

- [ ] Unapproved sellers cannot request payout.
- [ ] Zero, negative, fractional-Rupiah, or over-balance requests are rejected.
- [ ] Destination shorter than 4 or longer than 200 characters is rejected.
- [ ] A valid request reserves balance while pending/approved.
- [ ] Concurrent requests cannot reserve the same seller balance twice.
- [ ] Allowed transitions are pending -> approved/rejected and approved -> paid/rejected.
- [ ] Marking paid requires the admin to confirm a real manual transfer has already occurred.
- [ ] No function or UI claims to transfer money automatically.

## Gate 6 — UI and operational review

- [ ] Admin finance summary loads and matches direct read-only ledger aggregates.
- [ ] Seller balance/history displays only that seller's own IDR payout position.
- [ ] Admin payout list shows destination and status only to the admin.
- [ ] Multi-currency order totals remain grouped by currency.
- [ ] Payment confirmation and payout status errors are visible and recoverable.
- [ ] No live gateway, checkout, automated transfer, or payment enablement is introduced.

## Release decision

Do not merge or apply the proposed migrations until Gate 0 is reviewed and the schema
matches. Do not test real payments or payouts in production. Any mismatch requires
a migration adjustment and a fresh preflight review.
