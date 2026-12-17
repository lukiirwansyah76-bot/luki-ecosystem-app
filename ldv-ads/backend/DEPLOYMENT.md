# LDV Ads API — deployment runbook

Status: implementation foundation only. Nothing here has been deployed or connected to a live database.

## Isolation and prerequisites

- Create a **new, dedicated Cloudflare D1 database for LDV Ads**. Do not reuse LDV Finance D1 or any WEB3/Supabase database.
- Create a Cloudflare Worker named `ldv-ads-api` from this folder.
- Apply `schema.sql` to the new database before enabling traffic.
- Configure the Worker D1 binding as `DB`.
- Protect the Worker hostname/path with a Cloudflare Access self-hosted application. Restrict the policy to the owner's approved email identities.
- Set `ACCESS_TEAM_DOMAIN` and the Access application's exact audience tag (`ACCESS_AUD`) from Cloudflare. Do not guess either value.
- The Worker independently verifies the Access JWT signature, issuer, audience, and expiry before allowing API operations.

## Deploy checklist

1. Create dedicated D1 database and record its database ID.
2. Apply `schema.sql` using the D1 console or Wrangler.
3. Replace the D1 placeholders in `wrangler.toml` with the actual dedicated database name and ID.
4. Configure Access for the Worker API and restrict access to authorized staff only.
5. Set the exact Access team domain and audience tag in Worker configuration.
6. Deploy the Worker, then test unauthorized requests return HTTP 401.
7. Test authorized CRUD operations using test records; verify activity log entries.
8. Add backup/retention policy and privacy notice before storing real client data.

## API routes

- `GET /api/clients` and `GET /api/clients/:id`
- `POST /api/clients`, `PATCH /api/clients/:id`, `DELETE /api/clients/:id`
- `GET /api/leads` and `GET /api/leads/:id`
- `POST /api/leads`, `PATCH /api/leads/:id`, `DELETE /api/leads/:id`
- Equivalent routes for `/api/campaigns`

The API validates basic field types, status values, platform values, date formats, and non-negative integer budget/fee values. Monetary values are stored in minor units (e.g. rupiah as whole rupiah units; for currencies with fractional units, use the currency's minor-unit convention).

## Important current limitations

- The existing `admin.html` is still a localStorage prototype and is **not yet connected** to this API.
- This API is not a complete CRM: no client portal, file uploads, email notifications, payment processing, reporting scheduler, or fine-grained staff roles yet.
- The Access policy is a required outer security boundary. Do not expose the Worker publicly without it.
- Never store passwords, OTPs, payment-card data, or ad-platform recovery secrets.
- Review privacy, retention, and client contract requirements before production use.


See [TESTING.md](./TESTING.md) for the required authentication, CRUD, validation, and isolation checks before real client data is entered.
