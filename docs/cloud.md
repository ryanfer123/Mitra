# Operating Mitra Cloud

The Mac talks directly to Supabase for email sign-in and preference sync. The [Render service](https://dashboard.render.com/web/srv-dcmctt61egvs73e2gjc0) reads the shared library and handles hosted text questions. The service uses the caller’s Supabase session to request an allowance from the [Mitra project](https://supabase.com/dashboard/project/tnbtkvoxbhonpkqawvsy). It never needs the Supabase service role.

## Approve an account

1. Have the user sign up and confirm their email. Sign-in alone grants access to private preferences.
2. In Supabase Authentication → Users, verify the account and copy its UUID.
3. Run the following in the project SQL editor with the actual UUID. Only approve accounts you intend to fund.

```sql
insert into private.hosted_members (user_id, daily_limit)
values ('<verified-user-uuid>'::uuid, 10)
on conflict (user_id) do update set daily_limit = excluded.daily_limit;
```

To disable hosted answers for that account, set the limit to zero.

```sql
update private.hosted_members set daily_limit = 0
where user_id = '<verified-user-uuid>'::uuid;
```

The database reserves a request before contacting Sarvam, so an upstream failure can use an allowance. The counter resets on the next request after midnight UTC. Removing the account also removes its preferences and allowance. The private membership table has row-level security and no client policies. Only the restricted reservation function can update the counter for a client.

## Hosted voice replies

The Mac requests `POST /v1/ask` with `Accept: application/x-ndjson`. After the same Supabase allowance check, the gateway sends complete text segments as newline-delimited JSON. Concatenate the `text` fields in order, preserving whitespace. Only `{"done":true}` marks success. If the stream stops early, the app stops playback and shows an error. It never automatically resubmits a question that may have used an allowance.

Deploy the updated Render service and Mac app to enable early playback. No Supabase migration is needed. Older clients still receive a single JSON answer. The updated Mac app also accepts that format from an older gateway, with playback starting after the entire answer arrives.

## Publish an example

In the Supabase table editor, add a unique integer ID, title and prompt to `public.examples`. Review the text before setting `published` to true. Published prompts are public. The library returns the first 20 by ID and caches them for up to 60 seconds on Render. The app always opens a prompt for review.

## Deploy and check

- Apply the [SQL migration](../supabase/migrations/20261224075012_mitra_cloud.sql) once per new Supabase project. The policies restrict preferences to their owner and examples to published rows.
- On Render use a Node web service rooted at `cloud`, with `node --test server.test.mjs` for the build and `node server.mjs` for startup. Set the health path to `/healthz`. This deployment uses manual deploys from `main`.
- Set `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` and `SARVAM_API_KEY` in Render. Keep the provider key server-side. The [Supabase publishable key](https://supabase.com/docs/guides/api/api-keys) identifies the client project. Row-level security enforces user access. If switching projects, update the public client configuration in [MitraCloud.swift](../app/Sources/Mitra/Settings/MitraCloud.swift) and rebuild.
- Check [health](https://mitra-mac-ryan.onrender.com/healthz) and [published examples](https://mitra-mac-ryan.onrender.com/v1/examples) after deploying. A successful health check only confirms the process is responding.
- The gateway accepts a single question of up to 2,000 UTF-16 units. It caps responses at 512 tokens and accepts no provider key, audio, files, tool instructions or model selection in the API payload. Missing sessions return 401, unapproved accounts 403 and exhausted allowances 429.

The app keeps sessions in memory, refreshes an expired access token on demand and signs out locally even if remote revocation is unavailable. The Mac’s direct provider configuration is independent of this service.

### Email confirmation

Set the [Supabase Site URL](https://supabase.com/dashboard/project/tnbtkvoxbhonpkqawvsy/auth/url-configuration) to `https://mitra-mac.vercel.app/confirmed.html`. Older clients rely on this default. New clients also set it explicitly for sign-up and resend. The page discards the URL parameters and fragment. Only a successful sign-in in the Mac app creates a usable app session.

If an email opened localhost, try signing in before requesting another message. An email may already be confirmed. Use the latest link once. Supabase’s [default mail service](https://supabase.com/docs/guides/auth/auth-smtp) restricts recipients to project team members. Configure custom SMTP before offering email registration to everyone.
