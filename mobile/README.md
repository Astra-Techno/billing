# AI Billing for Android (Flutter)

The phone app for AI Billing (Phases 1 and 2). It talks to the **existing PHP API** with the same
sign-in and endpoints as the web app, so the backend needs no change.

## What Phase 1 does

| Screen | What it does | API it uses |
|---|---|---|
| Sign in | Email and password; optional server address (defaults to the live server) | `POST /login` |
| Choose shop | Shown only when the account has more than one business | `POST /switch-business` |
| Home | Today's sales, money to collect, overdue count, quick actions, recent bills | `list/Dashboard:stats`, `list/Dashboard:today`, `list/Invoice` |
| New bill | Search items or type a barcode, + and − steppers, walk-in or a saved customer | `list/Product:changes` (or `all/Product` on an older server), `task/Inventory/overview`, `list/Client`, `task/Client/create` |
| Payment | Cash, UPI (shows a UPI QR when the shop has a UPI ID, read from `item/Business:counter`, which leaves out bank details) or card, then Complete sale. "Customer will pay later" saves an unpaid bill | `task/Invoice/checkout` with a retry-safe `pos_request_id`, or `task/Invoice/create` + `markSent` |
| Sale complete | Share the bill PDF (WhatsApp or any app), view the bill, next bill | `GET /invoice/{id}/pdf` |
| Bills | Filter by status (Unpaid covers sent, part paid and overdue), search, endless scroll | `list/Invoice` |
| Bill detail | Items, GST, payments; record a payment or mark a draft sent; share PDF | `item/Invoice`, `list/Invoice:items`, `list/Invoice:payments`, `task/Payment/record`, `task/Invoice/markSent` |
| Customers | Who owes what, call, WhatsApp reminder the owner sends themselves, add a customer | `list/Client`, `list/Invoice` |
| More | Switch shop, open the full web app, see signed-in devices, sign out | `POST /logout` |

Tax, discount and round-off always come from the server; the phone shows an estimate while billing.
The sign-in token is kept in Android's encrypted storage, and any 401 signs the phone out.

## What Phase 2 adds

| Feature | How it works | API it uses |
|---|---|---|
| Bluetooth printing | More > Bluetooth printer lists printers already paired in Android settings (58 mm PSF588/SC588 and similar). Print from Sale complete or any bill, print a test page, or switch on "Print every sale". The receipt is the same ESC/POS receipt the Counter PC prints. | `GET /invoice/{id}/serial-data` |
| Barcode scanning | The scan button in the New bill search box opens the camera; keep scanning and each item adds itself (barcode first, then SKU). Unknown codes say so. | none (uses the saved item list) |
| Offline quick bills | Opening New bill saves the shop's items on the phone. With no internet, a cash, UPI or card sale can be kept on the phone ("Keep on phone, send later"), a pending receipt can still be printed, and Home shows what is waiting. It sends by itself when the app opens, every 45 seconds while open, or with Send now. Each kept sale reuses its own `pos_request_id` and sale date, so a retry never bills twice. A sale the server turns down (for example, an item no longer sold) stays on the phone, marked, to retry or remove. "Customer will pay later" still needs the internet. | `task/Invoice/checkout` (idempotent on `pos_request_id`) |

The Bluetooth code is a small Kotlin channel in `MainActivity.kt` (classic Bluetooth serial), with no
third-party printer plugin. Android 12+ asks for "Nearby devices" the first time you look for a printer.
Camera scanning uses `mobile_scanner` (Google ML Kit) and asks for the camera the first time.

Kept sales and the saved item list belong to one server and shop. Signing out keeps them, so they can be sent
after the same shop signs in again; the sign-out box warns when sales are still waiting.

## Tamil

More > Language switches the whole app between English and தமிழ் (Tamil), and the sign-in screen has the
same switch at the top. The phone remembers the choice. Every open screen redraws in the new language
without losing the bill being made. Dates and times use Tamil month names in Tamil.

- The words are in `lib/l10n/tamil.dart`, keyed by the English text. They were written by the developer and
  still need a check by a native speaker who works at a counter. Change only the text on the right.
- New words go through `t('English text')` in the code (or `plural(...)` for "1 bill" and "3 bills"). A test
  fails if any phrase on screen has no Tamil, or if a `{name}` is missing from the Tamil.
- What leaves the phone stays in English for now: printed receipts (58 mm printers print Latin letters in
  their text mode), the shared bill message and the WhatsApp payment reminder.

## Run it

```
cd mobile
flutter pub get
flutter run            # with an Android phone or emulator connected
flutter test           # unit tests plus flow tests (sale, offline sale, scanning, printing) against a fake server
flutter build apk --release
```

Needs Flutter 3.50 or newer.

## Release

`store/RELEASE.md` walks through a Play Store release on the owner's personal Play account: the
package name it keeps (`in.astratechno.ai_billing`), what a personal account shows and its 12-tester, 14-day
closed test before production, making the upload key, building the app bundle and what to test
on a real phone first. Release builds are signed with the key named in `android/key.properties`
(copy `android/key.properties.example`; it stays out of git) and fall back to debug keys with a
warning when that file is missing. `store/` also holds drafts of the English and Tamil listing, the
privacy policy, the Data safety answers and the 512 px store icon. The launcher icon is the white
receipt on the app's blue, with an Android 8+ adaptive version and a themed-icon layer.

## Android APK on GitHub

`.github/workflows/android-apk.yml` builds the app on GitHub, so shops can install it from the website
before it is on the Play Store.

| When | What it does |
|---|---|
| A pull request that changes `mobile/` | Runs `flutter test` and builds the APK, to check it still builds. Publishes nothing. |
| A push to `main` that changes `mobile/`, or **Actions > Android APK > Run workflow** | Runs the tests, builds a signed release APK and publishes it as a GitHub Release (tag `android-v1.0.0-build12`), marked as the latest release. |

The website's download button points at
`https://github.com/Astra-Techno/billing/releases/latest/download/AI-Billing.apk`, which always serves the newest
build. Set `VITE_ANDROID_APK_URL` when building the web app to point it somewhere else. Because the link follows
GitHub's "latest" release, keep any other release you make in this repository (for example a Windows installer)
from being marked latest, or give the website its own address through `VITE_ANDROID_APK_URL`.

The version name comes from `version:` in `pubspec.yaml`; the build number (Android's `versionCode`) is the
workflow's run number, so each build installs over the previous one and keeps the phone's data. When you later
build for Play yourself, use a `--build-number` higher than the newest GitHub build.

### Signing secrets

Every published APK must be signed with the same key, or phones refuse to update and the shop has to uninstall
first, which loses sales kept on the phone. Make the key once (the same upload key as `store/RELEASE.md`, if you
already made it), then add these in **GitHub > Settings > Secrets and variables > Actions > New repository secret**:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The `.jks` file as base64: `base64 -w 0 ~/ai-billing-upload.jks` (macOS: `base64 -i ~/ai-billing-upload.jks`; Windows PowerShell: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\ai-billing-upload.jks"))`) |
| `ANDROID_KEYSTORE_PASSWORD` | The keystore password |
| `ANDROID_KEY_PASSWORD` | The key password (often the same as the keystore password) |
| `ANDROID_KEY_ALIAS` | The key alias, `upload` if you used the command in `key.properties.example` |

The workflow writes the key and `android/key.properties` into the build machine's temporary folder for that
run only; neither is ever committed.

**Without the secrets** the tests still run and an APK is still built, but it is signed with a throwaway debug
key that changes on every run. It is kept for 30 days with the workflow run (Actions > the run > Artifacts) for
testing on your own phone, and nothing is published, so the website link keeps the last signed build.

**Play Store later.** With Play App Signing, Google re-signs Play downloads with its own key, so a phone that
installed the website APK can't update from Play without uninstalling first. To avoid that, when you set up the
app in Play Console choose to use your own key as the app signing key (upload this same keystore), so the
website APK and the Play build share one signature.

## Not yet done

- Not checked on a real phone yet: the APK and app bundle builds (including R8 shrinking and the new icon), the Bluetooth printer, the camera and how Tamil looks in Android's font. The tests run the
  screens against fakes, and the Kotlin channel was compiled against the Android and Flutter libraries.

## Server changes made for the phone

| Change | What it gives the phone |
|---|---|
| `item/Business:counter` | The shop's name, address, GSTIN and UPI ID for receipts and UPI, without bank details. |
| `device_name` on `POST /login`, `task/Auth/sessions`, `task/Auth/endSession` | Each sign-in carries the phone's maker and model. More > Signed-in devices lists them and signs out an old or lost phone. Sign-ins with no name show as "Web browser". |
| `list/Dashboard:today?filter.date=` and `filter.unpaid=1` on `list/Invoice` | Home gets today's sales as one small answer for the phone's own date, instead of downloading up to 1,000 of today's bills. "To collect" opens one Unpaid list of sent, part paid and overdue bills. On an older server the phone falls back to the old way. |
| `list/Product:changes` (pages of up to 1,000, `filter.since`) | New bill fetches every item once, in pages of 500, then only items whose details or stock changed since the last visit. Switched-off items come back as inactive so the phone drops them. Pull to refresh, or a day since the last full load, fetches everything again (this also picks up tax rate changes). Leaves out the purchase price. |
| `task/CashierShift/current`, `open`, `close` with `source: phone`, `shift_id` on checkout and payments, migration `042_phone_cashier_shifts.sql` | More > Cashier shift opens a shift with the cash in the drawer, shows bills, cash, UPI and card in it, and closes it with the cash counted (short, over or matching). Phone shifts have no counter or device and are optional. While one is open, each sale carries its id, including sales kept on the phone; the server only counts it while that shift is open and belongs to the cashier. Closing warns about sales still waiting on the phone. Counter PC shifts work as before, and the shift history on the web lists phone shifts as "Phone". |

## API gaps still open

- No endpoint to register a phone for push notifications.
- Uploads are base64 inside JSON, slow for camera photos.
- Offline sales are checked against stock and prices only when they reach the server; there is no way to hold
  stock for a phone while it is offline.
- Offline receipts can't show the final bill number or GST split, because both are made by the server at checkout.
