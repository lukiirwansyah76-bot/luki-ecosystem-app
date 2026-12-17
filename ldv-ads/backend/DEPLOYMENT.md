# LDV Ads API — deployment runbook

Status: dedicated D1 database `ldv-ads-db` and Worker `ldv-ads-api` are created. The authentication/API and admin interface changes in this branch are **not yet deployed**.

## Security and hosting

- No Cloudflare Zero Trust, Access application, payment card, or paid feature is required for this custom-auth path.
- Admin interface is served at the same Worker origin: `/admin`. The Worker fetches one fixed HTML file from the public GitHub branch; it does not accept an arbitrary proxy URL.
- Browser API requests are relative same-origin requests. Session cookie is HttpOnly, Secure, SameSite=Lax, Path=/, with a 12-hour expiry.
- The API uses PBKDF2-HMAC-SHA256 password hashing (310,000 iterations), random opaque sessions, SHA-256 session-token hashes in D1, origin checks, and a database-backed per-IP/email login throttle.
- First admin is created once using the Worker secret `ADMIN_BOOTSTRAP_TOKEN`. Enter it only in the setup form at the private admin page. Never send it in chat, commit it to Git, or place it in page source.
- `ADMIN_ORIGIN` may remain set to the GitHub Pages origin for explicitly permitted cross-origin access, but the admin page should use the Worker URL and same-origin API.

## Required Cloudflare configuration

1. Worker name: `ldv-ads-api`.
2. D1 binding `DB` must point only to `ldv-ads-db`.
3. Apply `migrations/0002_admin_auth.sql` to that same D1 database (the admin tables should already exist if the setup step was completed).
4. Keep the secret `ADMIN_BOOTSTRAP_TOKEN` configured as an encrypted Worker secret.
5. Keep `ADMIN_ORIGIN` as the exact GitHub Pages origin already configured.
6. Deploy Worker code only after reviewing the exact D1 binding and configuration. This repository branch has not been deployed by this change.

## First-time setup after deployment

1. Open `https://ldv-ads-api.lukiirwansyah76.workers.dev/admin`.
2. Select **Setup admin pertama**.
3. Enter a valid admin email, a unique password of at least 12 characters, and the bootstrap token from the Cloudflare secret. The token is sent only in the request header and cleared from the form after success.
4. Return to login and sign in. The setup endpoint permanently refuses another initial admin once one exists.
5. Verify logout and login again before entering any real client data.

## Routes

- `GET /admin`: private noindex admin interface.
- `POST /api/auth/setup`: one-time admin creation; requires `X-Setup-Token`.
- `POST /api/auth/login`: email/password login; sets a 12-hour HttpOnly session cookie.
- `GET /api/auth/me`: session check.
- `POST /api/auth/logout`: revoke current session.
- `GET/POST/PATCH/DELETE /api/clients`, `/api/leads`, `/api/campaigns`: CRUD; every route requires a valid admin session, and mutations require an allowed Origin.

## Important limitations and release gate

- This is a single-admin foundation, not a multi-role CRM.
- The admin UI currently supports create, list, and delete for clients, leads, and campaigns. No edit workflow yet.
- Campaign budget/fee fields are stored as integer amounts in the selected currency; agree the exact unit convention before using for accounting.
- Login throttling and free-tier usage should be monitored. Cloudflare usage remains subject to the account's applicable limits.
- Use test records first. Do not enter real customer data until login, cookie/session, origin, CRUD, and logout tests pass and a privacy notice plus retention/backup plan are ready.
- No Worker deploy, branch merge, or public launch is performed by this code update.
