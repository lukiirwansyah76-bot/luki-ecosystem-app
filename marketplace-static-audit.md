# LDV Marketplace Static Audit Notes

Scope: static review of the Marketplace buyer, seller, and admin pages plus the SQL
migration files in this branch. This is a source-code review, not a live database,
browser, penetration, or payment test.

## Findings confirmed from source

- Buyer cart data is stored in browser localStorage. Malformed JSON is caught and
  replaced with an empty cart.
- Cart totals are grouped by currency. Order creation sends only product IDs and
  quantities; the database RPC reads current product title, price, currency, seller,
  and approval/active state from database rows.
- Order creation rejects self-purchases and quantity values outside 1–100. It creates
  orders with payment_status = 'not_enabled'. No checkout gateway is connected.
- Buyer and seller order views query rows filtered to the current user's buyer_id or
  seller_id. Database RLS and RPC security must still be verified against the live
  Supabase project.
- Seller product creation currently records IDR currency. Product/order amounts in
  admin views are formatted using each record's currency.
- Seller payout requests call a SECURITY DEFINER RPC. The proposed hardened version
  checks approved seller status, validates whole-Rupiah amounts and destination
  length, locks the seller profile row, and counts only IDR seller credits.
- Admin payout UI requires a confirmation prompt before the 'paid' transition and
  explicitly asks the admin to confirm a real manual transfer.
- Buyer, seller, and admin dynamic database text is rendered with textContent or
  DOM node creation in the inspected sections. No innerHTML or
  insertAdjacentHTML usage was found in the three inspected page files.
- Admin payment verification is shown only for completed + unpaid orders. The
  current buyer order-creation flow always sets not_enabled, so there is no supported
  normal UI path to unpaid. This is intentional while payment is disabled.

## Items still requiring live verification

- Supabase schema, existing function definitions, grants, RLS policies, constraints,
  triggers, and historical data have not been queried from the user's project.
- Existing payout requests have no currency column and are treated as IDR by the
  current design. Historical transfers and ledger credits must be reconciled before
  enabling the IDR-only payout migration.
- The localStorage cart is browser-local and is not a durable order record. Only the
  database order RPC creates the server-side order.
- No GitHub Actions workflow run or commit status check was attached to the audited
  head commit at the time of review.
- No automated browser test, SQL parser/database execution, staging transaction test,
  or real payment/payout test has been performed.

## Release decision

Keep PR in Draft. Do not merge, run write migrations on production, enable checkout,
or mark any payout paid until the read-only Supabase preflight, historical
reconciliation, backup, and staging verification are complete.
