# Scrap Market UAE

A mobile-first marketplace for scrap materials, recycling goods, vehicle parts, machinery and relevant used goods across the United Arab Emirates.

## Main features

- English, Arabic, Urdu and Bengali support, with additional language options in the interface.
- Browse approved listings across UAE locations.
- Post advertisements that remain pending until an administrator approves them.
- Buyer-to-seller messaging for account-based listings.
- WhatsApp contact for approved legacy scrap listings.
- Administrator dashboard for approving, rejecting and deleting listings, reviewing reports and viewing marketplace messages.
- Supabase authentication, database Row Level Security and private admin authorization.
- Installable Progressive Web App (PWA) with an offline app shell.

## Closed-app push notifications (setup required)

Web Push uses a browser-generated subscription, a per-project VAPID key pair, and the Supabase Edge Function `send-message-push`.

1. Deploy the database migration `202612190006_add_push_subscriptions.sql`.
2. Generate a VAPID key pair using `tools/vapid-key-generator.html`. The generator runs locally in the browser and does not upload the keys.
3. Set the private key only in Supabase Dashboard → Edge Functions → Secrets as `VAPID_PRIVATE_KEY`. Also add `VAPID_SUBJECT` (a support mailto address) and `VAPID_PUBLIC_KEY`.
4. Put the matching public key in the `VAPID_PUBLIC_KEY` constant in `index.html`.
5. Deploy `supabase/functions/send-message-push/index.ts` as the `send-message-push` Edge Function with JWT verification enabled.
6. Users sign in and choose **Enable Notifications** on the Messages page. Each browser/device has its own subscription.

Never commit or share the VAPID private key. The Edge Function verifies the signed-in sender and message ownership before sending. Expired push endpoints are removed when the push service returns HTTP 404 or 410.

## Android installation

Open the published site in Chrome, open the browser menu, and choose **Install app** or **Add to Home screen** when available. Marketplace data, sign-in and messaging require an internet connection.

## Technology

- Front end: HTML, CSS and JavaScript
- Hosting: GitHub Pages
- Authentication, database and media: Supabase

## Moderation

New account-based listings are submitted as pending. Only an authenticated account present in the Supabase `admin_users` table can access administrator actions. Public visitors can see approved listings only.

## Safety

Scrap Market UAE connects buyers and sellers. Users must independently verify counterparties, materials, permits and payments. Do not share one-time passwords or send advance payments to unknown people.
