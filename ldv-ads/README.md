# LDV Ads

Bilingual (Indonesian / English) landing page for the LDV Ads digital advertising service.

## Scope
- Meta Ads (Facebook and Instagram)
- TikTok Ads
- Google Ads
- Ad creative, campaign optimization, and reporting
- Proposed introductory service packages; final scope and price must be confirmed with each client
- Ad spend is paid by clients directly to advertising platforms and is separate from LDV service fees

## Current implementation
- Standalone static page at `ldv-ads/index.html`
- Responsive layout with Indonesian / English toggle
- Consultation brief form copies the entered brief locally; it does not submit data to a server or store leads
- No external account credentials or ad platform permissions are collected

## Before public launch
1. Confirm official WhatsApp / email contact details.
2. Confirm package prices, deliverables, revision limits, reporting frequency, and terms.
3. Add genuine portfolio examples only after completed client work and permission.
4. Add privacy notice and secure lead submission method if a backend/CRM is introduced.
5. Test mobile layout, form behavior, accessibility, and links on the deployed preview.

This is a development draft and is not yet deployed.

## Internal dashboard prototype

- `admin.html` is an internal, browser-only prototype for lead tracking, campaign notes, weekly report templates, and JSON export.
- Prototype records use browser `localStorage`; they are not synced to a server and may be lost when browser/site data is cleared.
- This page has no authentication or server-side access control. `noindex` is only a crawler hint, not a security boundary. Do not publish or use it for real client-sensitive information until authentication, authorization, and a secure backend are implemented.
- Never store ad account passwords, OTPs, payment credentials, recovery codes, or other secrets in this prototype.
- No deployment or merge to the default branch has been performed.

## Backend foundation (not deployed)

- Dedicated D1 schema: `backend/schema.sql` (clients, leads, campaigns, activity log).
- Cloudflare Worker API: `backend/worker.js` with Cloudflare Access JWT signature, issuer, audience, and expiry verification.
- Worker config template: `backend/wrangler.toml`; deployment/security checklist: `backend/DEPLOYMENT.md`.
- API routes cover clients, leads, and campaigns. The existing browser-only dashboard is not connected yet.
- Create a separate LDV Ads D1 database; do not reuse LDV Finance or WEB3 data stores. Configure Cloudflare Access before deploying or exposing the API.
