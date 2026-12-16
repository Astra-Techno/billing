# Getting AI Billing onto the Play Store

Everything here is a draft for the owner to check. Nothing has been uploaded,
no Play Console account has been made, and the steps marked **Owner** are
decisions or sign-offs only the business can make.

## 1. Decide before the first upload (Owner)

- **Play Console account.** An organisation account (needs a D-U-N-S number,
  shows the company as the developer) or a personal one (needs 12 testers for
  14 days of closed testing before production). Both cost a one-time fee.
- **Package name.** The build uses `in.astratechno.ai_billing`
  (`android/app/build.gradle.kts`, `applicationId`). Play never lets it change
  after the first upload, so change it now if it should be different. The
  Kotlin `namespace` and the `MainActivity.kt` folder can stay as they are.
- **App name.** "AI Billing" on the phone (`AndroidManifest.xml`,
  `android:label`) and in the listing drafts. Play allows 30 characters.
- **Who signs the privacy policy and support contact** (see
  `privacy-policy.md`).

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
- Privacy policy: publish `privacy-policy.md` on the company's website and put
  its address in the listing.
- Data safety form: answers drafted in `data-safety.md`.
- Content rating questionnaire: a business tool with no user-generated public
  content, no ads, no gambling.
- Target audience: 18 and over (a business tool, not for children).
- App access: Play reviewers need a working sign-in. Make a demo shop on the
  server with a test login and give it in "App access".
- Start with **Internal testing**, then closed testing, then production.

## Not in this release

- Crash reports from phones (needs a service such as Firebase Crashlytics or
  Sentry; owner's choice).
- Push notifications and faster photo uploads (need server work first).
