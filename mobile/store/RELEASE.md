# Getting AI Billing onto the Play Store

Everything here is a draft for the owner to check. Nothing has been uploaded,
no Play Console account has been made, and the steps marked **Owner** are
decisions or sign-offs only the business can make.

## 1. Decide before the first upload (Owner)

- **Play Console account: decided, a personal account** in the owner's own
  name (not an organisation account). Section 6 says what that means.
- **Package name.** The build uses `in.astratechno.ai_billing`
  (`android/app/build.gradle.kts`, `applicationId`). Play never lets it change
  after the first upload, so change it now if it should be different. The
  Kotlin `namespace` and the `MainActivity.kt` folder can stay as they are.
- **App name.** "AI Billing" on the phone (`AndroidManifest.xml`,
  `android:label`) and in the listing drafts. Play allows 30 characters.
- **Developer name** shown on Play (see section 6) and the name and contact
  in `privacy-policy.md`.

## 2. Make the upload key (once, on the build computer)

```
keytool -genkey -v -keystore ~/ai-billing-upload.jks -keyalg RSA \
  -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties   # then fill it in
```

Keep the `.jks` file and its passwords backed up somewhere safe. Use Play App
Signing (the default): Google keeps the real app key, and a lost upload key
can be reset through Play support. `key.properties` and `*.jks` are already in
`android/.gitignore`.

Without `key.properties` a release build still works on a test phone, but it
is signed with debug keys and Gradle prints a warning. Play refuses it.

## 3. Build

```
cd mobile
flutter test
flutter build appbundle --release      # build/app/outputs/bundle/release/app-release.aab
```

Each upload needs a higher build number. Bump `version:` in `pubspec.yaml`
(`1.0.1+2`: 1.0.1 is what people see, 2 is the build number), or pass
`--build-name` and `--build-number`.

Release builds are shrunk with R8 (Flutter turns it on). `android/app/proguard-rules.pro`
holds the one extra rule the Flutter engine needs. If a release build crashes
where a debug build doesn't, look there first.

## 4. Test the release build on a real phone

Install it with `flutter install --release` or
`flutter build apk --release`, then go through:

- Sign in against the live server (release builds only reach `https://`
  servers; Android blocks plain `http://`).
- A bill paid by cash, by UPI with the QR, and a bill kept unpaid.
- Scanning a barcode with the camera.
- Printing on the shop's Bluetooth printer, and the receipt layout on paper.
- A sale with the phone in flight mode, then sending it when back online.
- More > Cashier shift: open, sell, close with counted cash.
- More > Signed-in devices shows the phone's real name.
- Switching to Tamil: check every screen for cut-off or overlapping text.
- The launcher icon on the home screen, and with themed icons on Android 13+.

## 5. Play Console (Owner)

- Store listing: `listing.md` (English and Tamil), the icon `icon-512.png`, a
  1024 x 500 feature graphic, and 2 to 8 phone screenshots taken from the
  release build.
- Privacy policy: publish `privacy-policy.md` on a public web page and put its
  address in the listing.
- Data safety form: answers drafted in `data-safety.md`.
- Content rating questionnaire: a business tool with no user-generated public
  content, no ads, no gambling.
- Target audience: 18 and over (a business tool, not for children).
- App access: Play reviewers need a working sign-in. Make a demo shop on the
  server with a test login and give it in "App access".
- Releases go Internal testing, then the closed test in section 6, then
  production.

## 6. What a personal account means

From Google's Play Console Help pages, read on 16 December 2026. Check them
again when you sign up, as Google changes these rules.

**Signing up.** A one-time registration fee, a Google account, and a Google
payments profile whose legal name and address you verify before you can
publish. The contact email, contact phone and developer email are each
checked with a one-time code. New personal accounts also verify a real
Android phone (Android 10 or later, not rooted) with the Play Console app
before an app can go live.
([Required information](https://support.google.com/googleplay/android-developer/answer/13628312),
[Device verification](https://support.google.com/googleplay/android-developer/answer/14316361))

**What people see on Play.** The developer name you choose (it can differ
from your legal name and can be changed later), your legal name, your
country, and the developer email. Your full address is shown only if you earn
money through Play (a paid app or in-app purchases). This app is free with no
in-app purchases, so it isn't shown. Some regions also show a phone number or
address.

**Testing before production.** Personal accounts made after 13 November 2023
can't publish to production until they run a **closed test with at least 12
testers who stay opted in for 14 days in a row**. Then you apply for
production access from the Dashboard (questions about the test, the app and
what you changed), and Google usually answers within 7 days. Plan for about
three weeks from the first closed-test upload to production.
([Testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465))

For this app, the 12 testers can be shop owners and cashiers already using
AI Billing on the web: they need a Google account on an Android phone, join
the closed test from its link, and keep the app installed for the 14 days.
Ask them to make real bills, print and scan, so the production application
has real feedback to describe. Each tester also needs a login on the server
(or the demo shop).

## Not in this release

- Crash reports from phones (needs a service such as Firebase Crashlytics or
  Sentry; owner's choice).
- Push notifications and faster photo uploads (need server work first).
