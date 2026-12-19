# LDV Marketplace — Cloudflare D1 foundation

This folder is intentionally isolated from the existing LDV Finance D1 database and from WEB3 VISION.

## Current scope

- A dedicated D1 schema for Marketplace users, seller applications, seller profiles, products, orders, order items, finance ledger, IDR-only payout requests, settings, and audit logs.
- A read-only Worker API foundation:
  - `GET /health`
  - `GET /api/products`
  - `GET /api/products/:id`
- CORS is restricted to the configured GitHub Pages origin.
- No login, account creation, seller writes, admin writes, order creation, payment processing, payout execution, or automatic transfers are implemented.
- The existing Marketplace HTML pages still use their previous Supabase client. They are not switched to this Worker by this foundation.

## Required Cloudflare values

1. In Cloudflare D1, open the dedicated database named `ldv-marketplace` and copy its Database ID.
2. Replace the placeholder `database_id` in `wrangler.toml`.
3. Confirm the Worker name and allowed website origin before deploying.
4. Keep Worker secrets out of Git. No secret is required for the read-only endpoints in this first stage.

## Migration safety

The initial migration is in `migrations/0001_initial_schema.sql`. It has **not** been applied to Cloudflare.

Before applying it:
- Confirm the selected D1 database is exactly `ldv-marketplace`.
- Review the SQL and take care not to select LDV Finance or any WEB3-related database.
- Run a local dry run / SQL syntax check first.
- Apply only this migration to the dedicated Marketplace D1 database.
- Verify the resulting table count and run read-only smoke tests.

Do not run any production migration against the old Supabase project. The existing Supabase URL in the legacy Marketplace pages belongs to a separate project and must not be reused as Marketplace authentication or storage.

## Authentication and write operations are a separate security gate

Before enabling seller/admin actions or order creation, choose and implement a dedicated authentication strategy. The Worker must validate identity server-side and enforce roles; browser-supplied user IDs or role labels must never be trusted. Admin authorization must be checked on every privileged request. Payout and payment state transitions need idempotency, audit records, concurrency controls, and verified manual-transfer evidence.

Do not enable online payment, automatic payout, or any real-money transaction until the relevant provider and operational controls are separately reviewed.
