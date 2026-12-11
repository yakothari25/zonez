# Zonez

Meet people who are here, right now. Go available, pick a zone (a distance like 200 m, or a place like a cafe, pub or mall), see who else is available in that zone, and send a request. If they accept you're friends: chat, and share your exact location for a short time to find each other. Friends stay friends until one of you unfriends.

Android-first Flutter app on Supabase (Google sign-in, Postgres + PostGIS, Realtime) and Google Maps / Places. Beta cities: Mumbai and Nagpur.

## Privacy by design

- **Invisible until available.** You only appear while you're available, and only to people who are available in the same zone (it's two-way).
- **Zone, never distance.** Others see "in your zone, at a cafe" or "at Brew Lane Cafe". Coordinates live in a table nobody else can read; the server never returns distance and lists people in random order.
- **Exact location is friends-only and time-boxed** (15/30/60 min), and you can stop any time.
- **Private places.** Mark home and work; you go invisible automatically within 300 m.
- **Limits.** 10 requests an hour. Ignoring is silent. Block hides you both ways; report also blocks.
- **Women only / verified only** visibility switches, a trusted contact, and SOS (call 112, text your location).
- **Foreground location only**, no background tracking.

## Layout

```
lib/
  main.dart            auth gate: sign in -> profile -> selfie verification -> app
  config.dart          build-time keys (--dart-define-from-file=env.json)
  data/api.dart        Supabase calls and app state
  data/places.dart     Google Places (New) nearby search, cached
  screens/             nearby, requests, friends, chat, you, onboarding, verify, sign_in
  widgets/common.dart  avatar, interest chips, person sheet, block/report
supabase/
  migrations/0001_init.sql   schema, row level security, RPCs, realtime, storage
  admin.sql                  approve selfies, read reports, beta stats
```

See [SETUP.md](SETUP.md) to get it running.
