# LDV Movie — setup database & admin

## What this adds
- Film submissions with private review access.
- Published film catalog table.
- Admin allowlist controlled by Supabase Auth UUID.
- Private storage bucket `ldv-films` for licensed video assets.
- Admin dashboard at `admin.html`.

## 1. Create a dedicated Supabase project
Use a project dedicated to LDV Movie. Do not reuse credentials from WEB3 VISION or LUKI PLATFORM unless you intentionally choose to merge those products.

## 2. Create the schema
Open Supabase → SQL Editor → New query. Paste and run `supabase/schema.sql`.

## 3. Create the owner login
In Supabase → Authentication → Users, create/sign up the owner account. Copy that user's UUID, then run this SQL (replace the placeholder):
```sql
insert into public.ldv_admins (user_id)
values ('PASTE_AUTH_USER_UUID_HERE');
```
Only a trusted owner should be added to `ldv_admins`. Never add an untrusted user.

## 4. Configure the website
Copy `config.example.js` to `config.js` and fill in:
- Project URL
- anon/public key

The anon key is designed for browser use with RLS enabled. Never use the Supabase service_role/secret key in any HTML or JavaScript file.

## 5. Open admin
Visit `admin.html`, sign in with the owner account. The panel checks the admin allowlist before showing submissions or allowing catalog management.

## Important limitations
- The current public submission page still prepares an email; it is not yet wired to insert submissions into Supabase. The database and admin review workflow are ready for that next integration step.
- Do not publish a film until the license/permission is verified for the exact use, territory, term, and monetization model.
- The bucket is private. A public player or signed-playback flow needs a separate implementation; do not make copyrighted files public by default.
- The SQL creates the private bucket with a 2 GiB per-file cap. Confirm your Supabase plan's storage limits and costs before uploading video.
