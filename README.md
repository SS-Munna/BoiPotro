# Boi Potro · বইপত্র

**Group 11** · CSC460 Multimedia Systems / CSE464 Mobile Application Development · Section 2 · Independent University, Bangladesh · Autumn 2026 · Submitted to Md. Abu Kaoser

| Member | Student ID | Area |
|---|---|---|
| Solaiman Munna | 2111315 | App setup and Firebase connection, accounts and privacy, home, catalogue and search, book page, For You and reading assistant, My Library and e-reader, আড্ডা, staff tools, admin dashboard and catalogue management, project report |
| Asif Ahmed | 2221602 | Cart, checkout, demo payments, orders, sell-back and pre-loved copies |
| Arnob Datta | 2221684 | Security rules, Cloud Functions (server checks), form validation and tests |

The project report and slides are in [`report/`](report/).

Boi Potro is a Flutter bookstore for Bangla and English readers. Home opens first. The online university demo uses one Firebase project for accounts, books, carts, orders, staff access and purchased reading across devices. The Android emulator demo uses its own local data.

## Try the online bookstore

1. Install the APK from `artifacts/Boi Potro.apk` and open Home. Tap a book cover, choose **Print edition**, then use **Add to print cart**. The cart is also available from the shopping bag in the top bar.
2. Sign in when prompted. Review your quantities, tap **Continue to delivery**, enter fictional delivery details and a Bangladeshi mobile number, choose **Cash on delivery**, **bKash** or **SSLCommerz**, then place the order. bKash and SSLCommerz are simulated for this university project: no money moves, no PIN or card number is asked for, and the order is recorded as paid with a `DEMO-` transaction number (refunded if cancelled). The shared demo supports up to three distinct print titles per order and one new order per minute. The cart can hold additional titles for another order.
3. Open *The Monsoon Letters*, choose **E-book**, open checkout, choose bKash or SSLCommerz and confirm the demo payment. Open **My Library** to read, bookmark or resume on the same account. The academic demo records the order without collecting money.
4. Go to **For You** for recommendations, or choose **Ask the reading assistant** on a book. Answers identify the source. Live responses use Gemini on devices that pass App Check. Catalogue responses use the available book notes.
5. Staff can submit **Apply for staff access** from Account. The owner opens **Account → Admin dashboard → Staff applications and access** and approves a pending application. Approved staff can open **Manage catalogue → Add book → Publish book**. Published titles enter the Home feed and search.

### Administrator access

Sign in using the email and password you registered in the app. Firebase Console permissions and bookstore roles are separate. The hosted administrator is identified by their Firebase Authentication UID. The owner manages the binding in the console by setting `config/store.adminUid` to that UID and setting `role` to `admin` and `suspended` to `false` on the matching `access/{uid}` document. Only provision a UID you have verified under Authentication. Keep the existing protected configuration fields when updating an account binding.

The Spark project uses `firebase.hosted.json` and `firestore.online.rules`. Firestore validates order totals, stock movements, staff transitions and versioned e-book entitlements. Small covers and short, rights-cleared reading files are stored as separate Firestore documents. Academic digital checkout requires `allowDemoPurchases` to be true in the protected `config/store` document. The local callable backend and the separate production flavor use `firebase.json` and `firestore.rules`.

The [online owner guide](docs/online-owner.md) explains the setup and how to approve a staff application.

## Run in Chrome

From this folder, start the local Flutter development preview.

```powershell
flutter run -d chrome
```

## Run on iPhone

Use a Mac with Xcode and Flutter. Open `ios/Runner.xcworkspace`, select a signing team in **Runner → Signing & Capabilities**, and choose an iPhone or simulator running iOS 15 or later. Run `flutter devices` and then `flutter run -d <device-id>` from this folder.

## Install the Android APK

`artifacts/Boi Potro.apk` is the online release for Android 7.0 or later on ARM64, ARMv7 and x86-64. To rebuild it, run the following command.

```powershell
flutter build apk --release --flavor online --dart-define-from-file=firebase.online.json --obfuscate --split-debug-info=build/symbols
```

To install the same APK over the previous online build on a USB-connected Android phone, enable USB debugging, unlock the phone and accept its debugging prompt. In PowerShell, run this command from the project folder, then tap **Boi Potro** on the phone.

```powershell
& "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" -d install -r ".\artifacts\Boi Potro.apk"
```

For an installed phone using Wi-Fi or mobile data, the online app talks directly to Firebase. USB is only needed for the installation command above.

## Run the Android demo

Use Flutter 3.47.7 or later with Dart 3.13.5, an Android 36 SDK or newer, Node.js 22, Java 21 and the [Firebase CLI](https://firebase.google.com/docs/cli). Run these commands from this folder in PowerShell.

```powershell
flutter pub get
npm.cmd --prefix functions ci
$env:FUNCTIONS_DISCOVERY_TIMEOUT = '55'
firebase emulators:start --project demo-boipotro --only auth,firestore,storage,functions --export-on-exit=.emulator-data
```

The last command stays running. When restarting after the first export, add `--import=.emulator-data` to restore the catalogue, orders, roles, entitlements and reader state. The clean catalogue snapshot from verification is in `.firebase-data` and can be imported the same way. If using the npm-installed CLI under `.firebase-tools`, replace `firebase` with `& .\.firebase-tools\node_modules\.bin\firebase.cmd`.

In a second terminal, seed the catalogue and run the app on a running Android virtual device. Use `flutter devices` to confirm its ID.

```powershell
npm.cmd --prefix functions run seed
flutter run --flavor demo -d emulator-5554
```

To provision the demo administrator, run the command below and enter the temporary password at the masked prompt. The emulator account accepts `admin` or `admin@gmail.com`. The account can change its password in Settings. Use demo-only credentials and fictional delivery information.

```powershell
npm.cmd --prefix functions run bootstrap
```

To exercise staff approval, register an account with **Apply for staff access**, sign out, sign in as the demo administrator and approve the request under **Admin dashboard → Staff applications**. Sign back in as staff and open **Manage catalogue → Add book → Publish**. The title enters New arrivals, catalogue search, its active categories and eligible discovery results. Staff can reopen the seeded *Platform Seven* draft to publish the original demo story, or upload a PNG, JPEG or WebP cover and a UTF-8 TXT story for a new book. The catalogue tracks an edition version for each updated story. Purchased versions remain readable after a catalogue title is archived.

### Build the local demo APK

Run `flutter build apk --debug --flavor demo`. Flutter writes the local demo APK to `build/app/outputs/flutter-apk/app-demo-debug.apk`.

```powershell
$adb = "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe"
& $adb -s emulator-5554 install -r .\build\app\outputs\flutter-apk\app-demo-debug.apk
& $adb -s emulator-5554 shell am start -n com.solaimanmunna.boipotro.demo/com.solaimanmunna.boipotro.MainActivity
```

The standard Android emulator reaches the desktop Firebase services at `10.0.2.2`. For a physical phone attached through USB debugging, run `adb reverse tcp:PORT tcp:PORT` for `8080`, `5001`, `9099` and `9199`. Build or run with `--dart-define=EMULATOR_HOST=127.0.0.1` and select your phone's device ID.

## Permissions and data lifecycle

| Data | Reader access | Staff or administrator access |
| --- | --- | --- |
| Books, inventory and categories | Read published books and active categories | Authorized managers edit through secured Firestore transactions online and callable handlers in the local demo. Publish, unpublish or archive titles, upload versioned assets, set stock and activate or hide categories. |
| Profiles, cart and preferences | Manage own profile, cart and preferences | Main administrator can list and suspend customer accounts. |
| Staff applications and roles | Apply, read own status and withdraw a pending application | Main administrator alone can approve, reject, suspend or revoke staff. Server records transitions. |
| Orders | Place a server-priced order, read own receipts and cancel eligible print orders | Authorized staff can process print orders. The backend validates transitions and restores stock once for eligible cancellations. |
| E-book receipts and content | Read own receipts and entitled editions. Save or delete personal bookmarks and progress. | Backend grants demo entitlement atomically and checks the purchased version on content reads. |
| AI reports | Submit a report while signed in | Main administrator can review and resolve reports. |
| Account deletion | Reauthenticate and request deletion in Settings | The local callable backend cleans up account data and anonymizes retained orders. Hosted accounts lock immediately on request; the owner completes deletion within 30 days (see the owner guide). Settings also offers **Download my data** as JSON. |

In the local Android flavor, the catalogue, orders and role state are persisted in the emulators. Firebase Security Rules protect private paths, and callable handlers recheck live privileges, calculate totals and apply inventory and entitlement changes transactionally. The two original sample stories live under `boipotro-brief/catalogue` and are uploaded to protected storage during seeding. The APK includes the approved public artwork and login photograph.

## Tests

```powershell
flutter analyze
flutter test
npm.cmd --prefix functions run check
npm.cmd --prefix functions test
npm.cmd --prefix functions run test:emulator
flutter test integration_test/store_flow_test.dart -d emulator-5554 --flavor demo
node functions/scripts/verify-android-admin.js emulator-5554
```

Run the emulator tests and Android walkthroughs against disposable demo data. The staff publication test script provisions a temporary administrator and removes that account after the run. It requires a seeded emulator without an existing administrator.

## Live Gemini and production release

The hosted Android demo connects to Firebase AI Logic in the same Spark project as the bookstore. It uses the Gemini Developer API. For the online class APK, Android App Check uses a package-restricted reCAPTCHA Enterprise site key from `AI_ANDROID_RECAPTCHA_SITE_KEY`. The separate production build uses Play Integrity. The reading assistant includes the book’s public description and any editor-supplied reading guide. Short excerpts require a purchased edition with assistant permission. Results are labelled as live or catalogue-based. Real-device attestation, network availability, regional eligibility and free-tier quota affect whether a live answer is available.

Apple devices require a registered App Check provider and matching credentials for this app. Chrome live AI requires a registered reCAPTCHA Enterprise site key supplied as `--dart-define=AI_WEB_RECAPTCHA_SITE_KEY=...`. The Chrome bookstore preview runs without that key and can display catalogue answers. For Firebase’s project setup, see the [Flutter AI Logic guide](https://firebase.google.com/docs/ai-logic/get-started?platform=flutter).

For a no-billing demonstration, commerce can stay on the local emulator suite while a separate eligible Spark project provides Firebase AI Logic with the Gemini Developer API. Register the demo Android application ID, configure Android App Check and the per-user AI quota, and provide `AI_FIREBASE_PROJECT_ID`, `AI_FIREBASE_API_KEY`, `AI_FIREBASE_APP_ID` and `AI_FIREBASE_SENDER_ID` as Dart defines. Choose an available model with `GEMINI_MODEL` if needed. App Check must accept the demo app's attestation before live results can work. See [AI Logic pricing](https://firebase.google.com/docs/ai-logic/pricing), [App Check for AI Logic](https://firebase.google.com/docs/ai-logic/app-check) and [service quotas](https://firebase.google.com/docs/ai-logic/quotas).

For a controlled debug run on an Android emulator, the demo flavor accepts `--dart-define=AI_APP_CHECK_DEBUG=true`. Register the debug token from the device log with the separate AI project and keep it out of source and shared logs. Production uses Play Integrity. [Firebase App Check debug provider for Flutter](https://firebase.google.com/docs/app-check/flutter/debug-provider)

The production flavor uses `com.solaimanmunna.boipotro` and targets Android API 36 or newer. Configure a separately owned Firebase project using Dart defines `FIREBASE_PROJECT_ID`, `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID` and `FIREBASE_STORAGE_BUCKET`. Register Play Integrity, configure App Check enforcement, and provision the production administrator through trusted infrastructure. Hosted Storage and Functions deployment require owner approval for billing. Production e-book checkout requires Google Play Billing, server-side purchase verification and refund reconciliation before launch. [Target API requirements](https://support.google.com/googleplay/android-developer/answer/11926878) · [Payments policy](https://support.google.com/googleplay/android-developer/answer/9858738)

For a signed Android App Bundle, place owner-controlled upload-key settings in the ignored `android/key.properties` file using `storeFile`, `storePassword`, `keyAlias` and `keyPassword`, then use `flutter build appbundle --release --flavor production` with the production Firebase defines. Before submission, verify the signed bundle on devices, check 16 KB page-size compatibility, publish a privacy policy and account-deletion URL, complete Data safety and provide a working support contact and moderation process. The drafts in [the brief](boipotro-brief/technical/privacy-and-terms-draft.md) require the operator's contact and retention details. [Android page-size guidance](https://developer.android.com/guide/practices/page-sizes) · [Play account deletion](https://support.google.com/googleplay/android-developer/answer/13327111) · [AI-generated content](https://support.google.com/googleplay/android-developer/answer/13985936)
