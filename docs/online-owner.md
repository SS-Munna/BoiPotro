# Set up your online Boi Potro administrator

Use the existing email/password account you registered inside Boi Potro. Your display name and the Google account that manages the Firebase project have separate purposes. The bookstore checks a Firebase Authentication user ID (UID) to authorize the administrator.

## Connect an existing account

1. In the updated app, sign in and open **Account → Profile and settings → Account ID**. Tap **Copy account ID**.
2. In Firebase Console, select the **boi-potro** project. Open **Authentication → Users** and find the email you used inside Boi Potro. Check that its **User UID** exactly matches the ID you copied. Keep your current password.
3. When ready to publish the hosted permissions, open PowerShell in the main project and use the command below. Review the project name and any index prompts. This command updates the live Firestore rules and indexes, so run it only when the project owner approves.
4. Open **Firestore Database → Data** in the same project and its default database. In the **config** collection, open the document **store**. If it is missing, create the collection and enter `store` as the document ID. Add or update the **adminUid** field as a **string** and paste your UID. For the university demo's simulated e-book checkout, add **allowDemoPurchases** as a **boolean** with the value **true**. Preserve the document's existing fields.
5. In the top-level **access** collection, open or create a document with your entire UID as its document ID. Add **role** as a **string** with the lowercase value **admin**, and **suspended** as a **boolean** with the value **false**. Save it. Only the designated owner UID can use the administrator permissions.
6. Open **Account** using the updated APK. The cobalt profile panel should say **Administrator**, and **Store management** should include **Admin dashboard** and **Manage catalogue**. The app listens for role changes. If you changed accounts during setup, sign out and sign back in using the registered Boi Potro email/password.

```powershell
cd "C:\Users\ssmun\development\BoiPotro"
firebase.cmd deploy --project boi-potro --config firebase.hosted.json --only firestore
```

## Approve staff and publish a book

1. The prospective staff member signs in on their own device, opens **Account → Apply for staff access**, writes their reason and submits. They may also apply during registration.
2. In the administrator account, open **Account → Admin dashboard → Staff applications and access**, find the applicant and select **Approve**. The signed-in applicant's account should then show **Approved catalogue staff**. This permission can be suspended, reinstated or revoked from the same screen.
3. The approved staff member opens **Account → Manage catalogue → Add book**. For an empty category collection, select **Create the first category**, enter a genre, save and select it on the book form. Provide a title, author, overview, publication rights and a price for at least one edition. Print editions need stock for checkout. A digital edition needs an original or licensed UTF-8 text file.
4. Tap **Publish book**. Readers can open **Home** and search for the published title. E-book file uploads create immutable versions so existing readers retain the edition they purchased.

## Payments in the demo

Checkout offers **Cash on delivery**, **bKash** and **SSLCommerz**. The two online options are simulated because this is a university project: the app never contacts bKash or SSLCommerz, never asks for a PIN, OTP or card number, and records the order as paid with a `DEMO-XXXXXXXXXXXX` reference. Cancelling a paid order marks it **Refunded (demo)**. Cash-on-delivery orders show **Due on delivery** until staff mark them delivered.

The online options only work while `config/store.allowDemoPurchases` is `true`. Set it to `false` to leave only cash on delivery.

## Process an account deletion request

When a reader taps **Delete account**, the app removes their cart, bookmarks, reading progress and preferences, creates `deletionJobs/{uid}` and locks the account. The admin dashboard shows the number of requests. Complete each one within 30 days:

1. **Firestore → deletionJobs**: note the UID and email.
2. **Firestore → users/{uid}**: delete the document and its `library` and `settings` subcollections.
3. **Firestore → orders**: filter `uid == {uid}`. In each order delete the `deliveryAddress` field and replace `uid` with `deleted`. Keep amounts for the store's records.
4. Delete `access/{uid}`, `staffApplications/{uid}`, `reportThrottle/{uid}` and `orderThrottle/{uid}` if they exist.
5. **Authentication → Users**: delete the account.
6. Back in `deletionJobs/{uid}`, add `finishedAt` as a timestamp. Keep the document so the UID stays locked.

## Before sharing the APK widely

1. **One signing key.** Create it once and keep it backed up outside this PC. If you lose it, nobody can install updates over your APK. Choose your own passwords when `keytool` asks:

   ```powershell
   & "$env:JAVA_HOME\bin\keytool.exe" -genkeypair -v -keystore "$env:USERPROFILE\boipotro-upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```

   Then create `android/key.properties` (it is git-ignored) with `storeFile`, `storePassword`, `keyAlias=upload` and `keyPassword`. The online build signs with it automatically. Phones that installed an older debug-signed APK must uninstall it once before installing the newly signed one.
2. **App Check.** Firebase console → App Check → APIs. Check that most requests are verified, then click **Enforce** for Cloud Firestore and Firebase AI Logic.
3. **API key restrictions.** Google Cloud console → APIs & Services → Credentials. Restrict the Android key to package `com.solaimanmunna.boipotro` and your signing SHA-1, the iOS key to its bundle ID, and the web key to your domains.
4. **Crash reports.** Release builds send crashes to Firebase Crashlytics (debug and local demo builds don't). Open **Crashlytics** in the console after the first release run. Obfuscated stack traces need the symbols from `build/symbols`:

   ```powershell
   firebase.cmd crashlytics:symbols:upload --app=1:361402250667:android:49a9ea6867deba5c6d0eee build/symbols
   ```

## Test the hosted rules locally

The hosted-mode emulators use Auth on port 18602 and Firestore on port 18601. In a first terminal run:

```powershell
firebase.cmd emulators:start --project demo-boipotro-hosted --config firebase.hosted.json --only auth,firestore
```

In a second terminal run:

```powershell
node --test functions/test/hosted-access.test.js functions/test/hosted-commerce.test.js
```

To check that many buyers racing for the same book never oversell it, run the load test in the second terminal:

```powershell
node functions/test/load-checkout.js 60 15
```

The permission test creates a disposable owner when the isolated database has none. If the emulator already has a test owner, supply that emulator user's `QA_ADMIN_EMAIL` and `QA_ADMIN_PASSWORD` as environment variables for the test process. All fixtures point to loopback and a dedicated demo project ID.
