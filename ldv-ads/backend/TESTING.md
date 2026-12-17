# LDV Ads API — verification checklist

Run these checks only after a dedicated test D1 database and Cloudflare Access application exist. Never test against LDV Finance or WEB3 databases.

## Authentication gate
- Request each API route without a Cloudflare Access JWT: expect HTTP 401.
- Send a malformed JWT: expect HTTP 401.
- Send a correctly signed JWT with wrong issuer, wrong audience, or expired timestamp: expect HTTP 401.
- Confirm signing-key lookup works without relying on the Workers Cache API; simulate an unknown `kid` and verify one JWKS refresh is attempted.
- Send an authorized owner JWT: expect the route to proceed.

## CRUD
- Create a test client and verify its generated ID.
- Read the client collection and individual client.
- Update a client and verify updated_at changes.
- Delete a test client and verify it no longer appears.
- Repeat for leads and campaigns.
- Verify activity_log captures create/update/delete with the authenticated email.

## Validation and isolation
- Reject unknown status/platform/approval values.
- Reject negative or non-integer budgets and fees.
- Reject oversized strings and malformed dates.
- Confirm all API calls use the dedicated LDV Ads D1 binding only.
- Confirm a cross-origin browser request receives no permissive CORS headers.
- Confirm the Worker is inaccessible to non-authorized identities through Cloudflare Access.

## Release gate
Do not connect the production dashboard or enter real client information until every check passes and a backup/retention plan plus privacy notice are ready.
