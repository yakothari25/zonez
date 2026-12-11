# Setting up Zonez

Everything here is on free tiers. Plan about an hour the first time.

## 1. Supabase (database, auth, realtime)

1. Create a project at supabase.com (free plan). Pick the **Mumbai (ap-south-1)** region.
2. **SQL Editor** -> New query -> paste all of `supabase/migrations/0001_init.sql` -> Run.
3. **Project Settings -> API Keys**: copy the Project URL and the **publishable** key into `env.json` (copy `env.example.json` first).
4. Optional: **Database -> Extensions**, enable `pg_cron`, then run the commented cleanup block at the bottom of the migration.

Free-plan note: a Supabase free project pauses after a week with no activity. Open the dashboard or use the app at least weekly during the beta.

## 2. Google Cloud (sign-in, maps, places)

In console.cloud.google.com, create one project (e.g. "Zonez").

**OAuth consent screen**: External, app name Zonez, your support email, scopes `email` and `profile`. Publish it (no review needed for these scopes).

**Credentials -> Create OAuth client ID**, twice:

| Type | Settings | Used for |
| --- | --- | --- |
| Web application | no redirect needed | `GOOGLE_WEB_CLIENT_ID` in env.json, and Supabase |
| Android | package `app.zonez.zonez`, SHA-1 of your debug key (`cd android && ./gradlew signingReport`) | Lets the Android app sign in |

Later add a second Android client (or the same one) with the **Play App Signing** SHA-1 from Play Console -> Setup -> App integrity, and your upload key SHA-1. Sign-in fails on Play builds without this.

In **Supabase -> Authentication -> Sign In / Providers -> Google**: enable it, paste the Web client ID and secret, and put the Web client ID in "Client IDs". Leave "Skip nonce check" off.

**APIs to enable** (APIs & Services -> Library):

- **Maps SDK for Android**. Create an API key restricted to Android apps (`app.zonez.zonez` + your SHA-1s) and to this API. Put it in `android/local.properties`:
  ```
  MAPS_API_KEY=AIza...
  ```
- **Places API (New)**, optional, powers the "Places" zone mode. Create a second key restricted to Places API (New). Put it in env.json as `PLACES_API_KEY`. If you restrict it to the Android app too, also set `ANDROID_CERT_SHA1` (no colons) in env.json.

Set a **budget alert** (Billing -> Budgets, e.g. ₹500) and per-API daily quotas so a bug can't run up a bill. The app caches place searches for 30 minutes per area, and the mobile Maps SDK has no per-load charge, so beta traffic should stay inside Google's free monthly allowance.

## 3. Run it

```
flutter pub get
flutter run --dart-define-from-file=env.json
```

The first account you create needs verifying: take the selfie in the app, then in Supabase **SQL Editor** run the queries in `supabase/admin.sql` to find it and set `verification = 'verified'`. Pull to refresh in the app.

## 4. Manual selfie verification during the beta

New users take a selfie. It lands in **Storage -> selfies** (private, only you can see it). Once or twice a day:

1. Run query 1 in `supabase/admin.sql` to list pending people.
2. Open their selfie in Storage. Check it's a real, live face of an adult.
3. Run the approve or reject line from query 2.

People can browse their profile while pending but can't go available until verified. Reports show up in query 3.

## 5. Google Play

1. Create the upload key once and keep it safe (losing it is painful):
   ```
   keytool -genkey -v -keystore ~/zonez-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Then `android/key.properties` (git-ignored):
   ```
   storeFile=/home/you/zonez-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```
2. Build: `flutter build appbundle --dart-define-from-file=env.json`
3. Play Console -> Create app -> upload to **Internal testing** first, then **Closed testing**. New personal developer accounts must run a closed test with at least 12 testers for 14 days before production, so start this early.
4. Before review you need:
   - A **privacy policy URL** (a simple public page is fine) covering: Google account email, first name, birth year, gender, interests, selfie (for verification only), approximate location while available, exact location only when you share with a friend, chats, and how to delete your account.
   - **Data safety** form matching the above. Location: collected, not shared with third parties, used for app functionality.
   - **Account deletion**: in-app under You -> Delete account. Play also asks for a web link where people can request deletion; a form or email address on your privacy page works.
   - **Target audience**: 18+. Content rating questionnaire: it has user-to-user chat and location sharing.
   - Location permission declaration: foreground only.

Change `applicationId` in `android/app/build.gradle.kts` before the first upload if you want something other than `app.zonez.zonez`. It can never change afterwards. Update the Android OAuth client and Maps key restrictions to match.

## What's in the beta and what's next

In: Google sign-in, profile, selfie verification (manual), go available for 1 or 2 hours, Distance zones (100 m to 2 km) and Places zones, nearby list by shared interests, requests with notes and a 10/hour limit, accept/ignore, friends, realtime chat, timed exact-location sharing, unfriend, block, report, private places, women-only and verified-only visibility, trusted contact, SOS, account deletion.

Next: push notifications for requests and messages (Firebase Cloud Messaging plus a Supabase Edge Function), phone OTP, automated face match, photos on profiles, an admin web page instead of SQL.
