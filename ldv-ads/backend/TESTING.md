# LDV Ads API — verification checklist

Run only after deploying to the dedicated LDV Ads test environment. Never test against LDV Finance or WEB3 databases.

## Hosting and authentication
- Open `/admin` on the Worker origin; expect the admin HTML, noindex metadata, and no-store response.
- Open `/api/clients`, `/api/leads`, and `/api/campaigns` without a session; expect HTTP 401.
- Submit first-admin setup with the correct bootstrap token and a password of at least 12 characters; expect HTTP 201.
- Repeat first-admin setup; expect HTTP 409.
- Submit invalid bootstrap token; expect HTTP 401.
- Login with the new admin; expect a session cookie with HttpOnly, Secure, SameSite=Lax and a 12-hour max age.
- Call `/api/auth/me`; expect authenticated true. Logout, then call it again; expect HTTP 401.
- Verify wrong Origin on setup/login/mutations is rejected with HTTP 403. Same-origin requests from `/admin` must work.
- Make more than the allowed failed login attempts; expect HTTP 429 until the 15-minute window resets.

## CRUD and validation
- Create, list, read, update, and delete a test client.
- Repeat create/list/read/update/delete for leads and campaigns.
- Confirm activity_log records create/update/delete with the authenticated admin email.
- Reject unknown lead/campaign statuses, invalid platform and approval values, negative/non-integer budgets or fees, oversized strings, malformed dates, and end dates before start dates.
- Confirm campaign client/lead foreign keys accept only existing IDs or null.
- Confirm all reads/writes use only the dedicated `ldv-ads-db` binding.
- Confirm a request with an expired or revoked session receives HTTP 401.
- Confirm no secret, password, session token, or client private data is written to logs.

## Release gate
Do not connect a public-facing dashboard or enter real customer data until every check passes and a backup/retention plan plus privacy notice are ready. No merge or production launch is implied by passing these tests.
