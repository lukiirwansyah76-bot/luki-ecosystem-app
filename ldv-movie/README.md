# LDV Movie

Mobile-first catalog MVP for a legal film discovery and streaming platform.

## Current MVP
- Responsive catalog and category filters.
- Search across catalog categories.
- Age guidance labels.
- Links to public film archives for research; each title's rights/license must be checked individually.
- Installable PWA shell and basic offline caching.

## Not yet implemented
- No hosted film files or direct playback.
- No user accounts, cloud database, subscriptions, or ad serving.
- No admin upload panel yet.

## Publish with GitHub Pages
This project lives in `ldv-movie/` inside `luki-ecosystem-app`.
In GitHub, open **Settings → Pages**, select **Deploy from a branch**, choose **main** and **/(root)**, then Save. The expected project URL is:

`https://lukiirwansyah76-bot.github.io/luki-ecosystem-app/ldv-movie/`

The exact URL only works after Pages is enabled for the repository.

## Content rights
Only host or embed films when the rights holder has authorized it or the license clearly permits the intended use, including commercial use if monetized. Publicly viewable does not automatically mean reusable or redistributable.

## Next technical phase
Choose a dedicated database/storage provider, define an admin role, create a film metadata table, and store only authorized video files or approved playback URLs. Never put service-role secrets in browser code.
