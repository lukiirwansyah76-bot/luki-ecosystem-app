# LDV CONNECT

**Connect people. Create value. Unlock opportunities.**

LDV CONNECT is planned as a global social and creator-business platform under LUKI DIGITAL VISION. It combines a social network, communities, creator identity, media discovery and a future opportunity marketplace.

## Current foundation

- Mobile-first responsive PWA interface.
- Four editorial pillars: Life & Inspiration, Entertainment, AI & Technology, Business & Opportunity.
- Interactive local preview feed (posts are stored in this browser only).
- Navigation shells for Discover, Communities, Messages, Opportunity Hub, Media Hub and Creator Profile.
- Cloudflare Worker API foundation with health, category and read-only feed routes.
- Dedicated D1 schema in `worker/schema.sql`.
- No dependency on LDV Finance or WEB3 VISION databases.

## Preview

Open `index.html` through a static web host or local development server. The preview supports category filtering, search, sorting, local post creation, local likes, and navigation previews. Local preview data is not an account or cloud-synced content.

## Dedicated Cloudflare setup

1. Create a separate Cloudflare D1 database named `ldv-connect-db`.
2. Keep its database ID private in the deployment configuration; never reuse another LDV project's database.
3. Apply `worker/schema.sql` to this D1 database.
4. Replace the placeholder database ID in `worker/wrangler.toml`.
5. Set `ALLOWED_ORIGIN` to the exact deployed LDV CONNECT origin.
6. Deploy the Worker as `ldv-connect-api`.
7. Verify `/health` reports database connected.

The current API intentionally disables write endpoints until a dedicated identity/session service, authorization checks, rate limiting and moderation controls are implemented. Do not expose anonymous post creation or messaging.

## Planned implementation sequence

1. Identity, secure sessions, profiles and account recovery.
2. Feed API, posts, reactions, comments and follows.
3. Groups, channels, private messaging and notification delivery.
4. Creator portfolios and verified contribution records.
5. Opportunity listings, applications and organization verification.
6. Media storage, video delivery, subscriptions and creator payouts.
7. AI discovery and matching with user controls and transparent ranking.

## Security and privacy principles

- Separate D1 database and separate credentials for this application.
- Never put secrets in browser code or commit them to Git.
- Validate and authorize every write on the server.
- Enforce object-level permissions for private posts, messages and applications.
- Add abuse reporting, moderation, rate limits, retention and account deletion before public launch.
- Do not treat follower count as verified skill or trust.
- Payment and payout flows require provider integration and legal/compliance review.

## Scope notes

This is a foundation branch, not a production launch. Authentication, realtime messaging, uploads, payment, moderation operations and external LDV integrations are not yet connected. No paid service or deployment has been initiated by this repository change.