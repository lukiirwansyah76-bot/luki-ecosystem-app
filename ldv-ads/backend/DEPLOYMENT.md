# LDV Ads API — zero-cost deployment runbook

Status: D1 base schema is installed and the Worker has been created in Cloudflare. The password-auth implementation is prepared in this branch but is not yet deployed.

## Security design

- No Cloudflare Zero Trust billing or payment card is required for this route.
- The API uses one initial admin account, PBKDF2-HMAC-SHA256 password hashing (310,000 iterations), random opaque sessions, SHA-256 session-token hashes in D1, HttpOnly/Secure cookies, 12-hour expiry, origin checks, and a basic per-IP/email login throttle.
- The first admin is created once using the Worker secret `ADMIN_BOOTSTRAP_TOKEN`. The secret must be set in Cloudflare Worker Settings as a secret, never committed to Git.
- `ADMIN_ORIGIN` must be the exact origin of the admin interface (for example, the GitHub Pages origin), not a URL path.
- Browser cookie support across different origins can vary. Before connecting the current admin page, test login/session in the target browser. Prefer hosting the admin interface on the same Worker origin if cross-site cookies are blocked.
- The setup endpoint is one-time: it refuses to create another admin after the first account exists.

## Required Cloudflare configuration

1. Keep the D1 binding named `DB` pointing to the dedicated `ldv-ads-db`.
2. Apply migration `migrations/0002_admin_auth.sql` to that same D1 database.
3. Add Worker variable `ADMIN_ORIGIN` with the exact admin page origin.
4. Add Worker secret `ADMIN_BOOTSTRAP_TOKEN` with a long random value; do not share it in chat or commit it.
5. Deploy the Worker only after reviewing the binding and variables.

## Routes

- `POST /api/auth/setup`: one-time admin creation; requires `X-Setup-Token` matching the Worker secret.
- `POST /api/auth/login`: email/password login; sets a 12-hour HttpOnly session cookie.
- `GET /api/auth/me`: session check.
- `POST /api/auth/logout`: revoke current session.
- Client, lead, and campaign CRUD routes require a valid admin session.

## Current limitations

- `admin.html` remains a localStorage prototype and is not connected to this API.
- This is an initial single-admin foundation, not a multi-role CRM.
- Login throttling is database-backed but should be monitored; add stronger abuse controls before public production.
- Use test records first. Do not enter real customer data until login, session, origin, CRUD, and logout tests pass.
- No card, paid plan, or paid Cloudflare feature is needed for this implementation. Cloudflare usage is still subject to the account's applicable free-tier limits.
