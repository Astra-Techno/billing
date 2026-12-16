# AI Billing for Android (Flutter)

Phase 1 of the phone app for AI Billing. It talks to the **existing PHP API** with the same
sign-in and endpoints as the web app, so the backend needs no change.

## What Phase 1 does

| Screen | What it does | API it uses |
|---|---|---|
| Sign in | Email and password; optional server address (defaults to the live server) | `POST /login` |
| Choose shop | Shown only when the account has more than one business | `POST /switch-business` |
| Home | Today's sales, money to collect, overdue count, quick actions, recent bills | `list/Dashboard:stats`, `list/Invoice` |
| New bill | Search items or type a barcode, + and − steppers, walk-in or a saved customer | `all/Product`, `task/Inventory/overview`, `list/Client`, `task/Client/create` |
| Payment | Cash, UPI (shows a UPI QR when the shop has a UPI ID) or card, then Complete sale. "Customer will pay later" saves an unpaid bill | `task/Invoice/checkout` with a retry-safe `pos_request_id`, or `task/Invoice/create` + `markSent` |
| Sale complete | Share the bill PDF (WhatsApp or any app), view the bill, next bill | `GET /invoice/{id}/pdf` |
| Bills | Filter by status, search, endless scroll | `list/Invoice` |
| Bill detail | Items, GST, payments; record a payment or mark a draft sent; share PDF | `item/Invoice`, `list/Invoice:items`, `list/Invoice:payments`, `task/Payment/record`, `task/Invoice/markSent` |
| Customers | Who owes what, call, WhatsApp reminder the owner sends themselves, add a customer | `list/Client`, `list/Invoice` |
| More | Switch shop, open the full web app, sign out | `POST /logout` |

Tax, discount and round-off always come from the server; the phone shows an estimate while billing.
The sign-in token is kept in Android's encrypted storage, and any 401 signs the phone out.

## Run it

```
cd mobile
flutter pub get
flutter run            # with an Android phone or emulator connected
flutter test           # unit tests plus a sign-in-to-sale flow test against a fake server
flutter build apk --release
```

Needs Flutter 3.50 or newer. Release signing and the Play Store listing come in Phase 3.

## Not in Phase 1

Bluetooth thermal printing, barcode scanning with the camera, the offline quick-bill queue and cashier shifts
are Phase 2. See the plan doc for the full phasing.

## API gaps noticed (backend left unchanged)

- Every token is saved with the name `web`, so a phone can't be listed or signed out on its own.
- No endpoint to register a phone for push notifications.
- Uploads are base64 inside JSON, slow for camera photos.
- `all/Product` has no limit, so very large catalogues download in full each time.
- No "updated since" filter for syncing only what changed.
- `list/Invoice` takes one `filter.status`, so "all unpaid" (sent, part paid and overdue together) needs three calls; the Bills tab shows them as separate filters.
- `item/Business` returns every business column to the phone, including bank details; a slimmer read for the app would be safer.
- No figure for today's sales, so Home adds up today's bills (up to 1,000) on the phone.
