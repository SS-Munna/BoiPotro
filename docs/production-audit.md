# Boi Potro production audit

Audit date: 1 December 2026. Scope: every file under `lib/`, `functions/src`, `functions/scripts`, `firestore.rules`, `firestore.online.rules`, `storage.rules`, `firestore.indexes.json`, Android/iOS config, tests and dependencies.

Ground rules used for this audit:

- Payments are simulated on purpose. Payment items are judged as "ready to plug in a real provider", not as live payments.
- There are two backends. **Online** (the APK you hand out) runs on the Spark plan, so Firestore rules are the only server and enforce all business logic in [firestore.online.rules](../firestore.online.rules). **Local/production** runs Cloud Functions in [functions/src](../functions/src) with [firestore.rules](../firestore.rules) and [storage.rules](../storage.rules).
- Status meanings: `OK` = verified in code; `Partial` = present but with a gap; `Missing` = not present; `Critical Risk` = exploitable now.

## Status after fixes (1 December 2026)

| Item | Now | What changed |
|---|---|---|
| 1.2 Stock hoarding | Fixed | Online: one new order per customer per minute, enforced in the rules (`orderThrottle`). Local backend: at most 3 waiting orders per customer, and a scheduled job (`expirePendingOrders`) cancels unconfirmed orders after 48 hours. |
| 1.2 Hot document | Known limit | Load test: 60 buyers racing for one title, no overselling and stock stays consistent, but only 8 orders completed before the rest gave up. Needs a server queue on the Blaze plan for big launches. |
| 1.3 Stale edits | Fixed | The book editor sends the `updatedAt` it loaded; both backends reject the save if another editor changed the book. Sales no longer change `updatedAt`. |
| 2.3 Payment states | Fixed (simulated) | Cash on delivery, bKash and SSLCommerz. Orders carry `payment`, `paymentStatus` (`due`, `paid`, `refunded`) and a `DEMO-` reference. The rules and functions enforce the transitions. No real gateway, as required for the university project. |
| 3.2 Unbounded lists | Fixed | Admin and staff lists load 25 at a time from the server with **Show more**; order history is capped at 50. The catalogue stays at 250 titles (enough for the demo). |
| 3.5 Load testing | Fixed | `functions/test/load-checkout.js` |
| 4.1 Field whitelist | Fixed | `validBook` uses `hasOnly`; covers must belong to an existing book. |
| 4.1 Input validation | Fixed | `lib/validators.dart`: names, display names, email, strong passwords, Bangladeshi mobile numbers (Bangla digits and +88 accepted), addresses, book fields, prices and stock, with live error messages and input filters. |
| 4.4 Dependencies | Fixed | `firebase-admin` 14.5.1; `npm audit` reports 0 vulnerabilities. |
| 4.6 Hardening | Fixed | Obfuscated release build command; online flavor signs with an upload key when `android/key.properties` exists; report cooldown is now 30 s. |
| 5.4 CI | Ready | `.github/workflows/ci.yml` runs once the project is on GitHub. |
| 6.1 Online deletion and export | Fixed | **Delete account** in the online app removes personal reading data, locks the account and queues an owner request; **Download my data** saves a JSON export. |
| 6.2 Online audit trail | Fixed | Append-only `audit` collection. Staff order-status changes must write their entry in the same commit, or the rules refuse them. |
| 6.3 Crash reporting | Fixed | Firebase Crashlytics in release builds (not debug or the local demo); handled Firebase errors are recorded without personal data. |
| Still the owner's job | Open | Enforce App Check, restrict API keys, create the signing key, process deletion requests. Steps are in [online-owner.md](online-owner.md). |

The findings below describe the state before these fixes.

**Headline: no Critical Risk was found.** Attempts to bypass the rules (IDOR, self-promotion to staff or admin, client-chosen prices, double stock use, reading unpaid e-books) are blocked, and the existing emulator tests confirm this. The gaps are in operations (crash reporting, CI, git, load tests), scaling (unbounded lists), and abuse limits.

Verification run on this date: `flutter analyze` is clean; Flutter tests 10/10; backend unit tests 5/5; online-rules emulator tests 3/3; backend emulator tests 9/9. `npm audit` reports 8 moderate issues (see 4.4).

---

## 1. Executive scorecard

| # | Area | Item | Status |
|---|------|------|--------|
| 1.1 | Concurrency | Database transactions for stock, orders, entitlements | OK |
| 1.2 | Concurrency | Optimistic checks inside transactions / hot documents | Partial |
| 1.3 | Concurrency | Double submit, stale overwrite, batch vs transaction | Partial |
| 2.1 | Payments | Idempotency of order and purchase creation | OK |
| 2.2 | Payments | Webhook signature verification | Missing (no provider yet; expected for demo) |
| 2.3 | Payments | Payment state machine and reconciliation | Missing for real payments; order state machine OK |
| 3.1 | Scale | Timeouts, limits, 5xx handling, client retry | Partial |
| 3.2 | Scale | Indexes, query limits, pagination | Partial |
| 3.3 | Scale | Caching, persistence, disposal | OK |
| 3.4 | Scale | Data model hot spots and document size | Partial |
| 3.5 | Scale | Load testing | Missing |
| 4.1 | Security | Injection, path and field validation | Partial |
| 4.2 | Security | Privilege escalation and admin isolation | OK |
| 4.3 | Security | Token integrity, App Check, local storage | Partial |
| 4.4 | Security | Dependency and secret scanning | Partial |
| 4.5 | Security | Penetration-test readiness (rules tests) | OK |
| 4.6 | Security | Release hardening and rate limiting | Partial |
| 5.1 | Testing | Unit tests | Partial |
| 5.2 | Testing | Integration tests with emulators | OK |
| 5.3 | Testing | End-to-end user journeys | Partial |
| 5.4 | Testing | CI regression pipeline | Missing |
| 6.1 | Compliance | PII protection, deletion and export | Partial |
| 6.2 | Compliance | Server-side pricing, integer money, audit ledger | Partial (online has no audit ledger) |
| 6.3 | Compliance | Crash reporting, logging, alerting | Missing |

---

## 2. Detailed findings

### 1. Concurrency, locking and data consistency

**1.1 Transactions: OK**
- Online print checkout reads each book and cart line, checks status, price and stock, then writes the order, stock and cart in one transaction ([hosted_commerce.dart:52](../lib/hosted_commerce.dart:52)). The rules re-check both sides of every stock change (`validLineStock`, `pairedStockMove` in [firestore.online.rules](../firestore.online.rules)).
- Cancellation restores stock with `FieldValue.increment` in the same transaction as the status change ([hosted_commerce.dart:148](../lib/hosted_commerce.dart:148)).
- Local backend: `checkoutPrint`, `changeOrderStatus`, `purchaseDemoEbook`, `saveBook`, `setStaffStatus` all use `db.runTransaction` ([commerce.js](../functions/src/commerce.js), [accounts.js](../functions/src/accounts.js), [catalogue.js](../functions/src/catalogue.js)). The emulator test "two concurrent buyers cannot both reserve the final print copy" proves it.
- Cart add uses a transaction ([commerce.dart:41](../lib/commerce.dart:41)).

**1.2 Optimistic checks and hot documents: Partial**
- Preconditions are re-read inside the transaction (stock, price, status, cart quantity). OK.
- Hot document risk: every print sale writes the single `books/{id}` document (and `inventory/{id}` on the local backend). A bestseller launch with hundreds of buyers per second will cause transaction contention and retries, then failures. Acceptable for a demo, not for a 10,000-user launch.
- There is no per-user limit on open cash-on-delivery orders. One account can reserve the entire stock with orders it never intends to pay for, and pending orders never expire. This is the most realistic abuse path. See P1-1.

**1.3 Double submit and stale overwrite: Partial**
- Buttons lock while busy: checkout `_busy` ([commerce.dart:560](../lib/commerce.dart:560)), e-book `_busy`, book editor `_working`, staff application `_waiting`, cart `_saving`. OK.
- Stale overwrite: the book editor checks only stock (`expectedPrintStock`). If two staff edit the same book, the last save silently replaces the other's title, description and prices ([hosted_management.dart:_saveBook](../lib/hosted_management.dart), [catalogue.js:59](../functions/src/catalogue.js:59)). See P2-1.
- Online staff approval uses a `WriteBatch` ([hosted_management.dart](../lib/hosted_management.dart), `setStaffStatus`). This is safe because the rules validate the transition against the stored state, so a stale batch is rejected.

### 2. Payments, webhooks and crash recovery

**2.1 Idempotency: OK**
- Online: the client generates a 36-hex random order ID once per checkout screen ([commerce.dart:62](../lib/commerce.dart:62)). Re-sending returns the existing order and rejects a mismatched one ([hosted_commerce.dart:64](../lib/hosted_commerce.dart:64)). E-book purchase returns the existing entitlement.
- Local: `checkoutKeys/{sha256(uid/kind/requestId)}` with a fingerprint is written in the same transaction ([commerce.js:4](../functions/src/commerce.js:4)). Covered by emulator tests.

**2.2 Webhook verification: Missing (expected)**
No payment provider exists. Digital checkout is limited to the emulator (`purchaseDemoEbook` refuses outside the demo project, [commerce.js:82](../functions/src/commerce.js:82)) and to `allowDemoPurchases` online ([firestore.online.rules:285](../firestore.online.rules:285)). Nothing to fix until a provider is chosen. P1-6 lists what must exist on that day.

**2.3 State machine and reconciliation: Partial**
- Print orders have a strict state machine enforced in both backends (`pending → confirmed → processing → shipped → delivered`, cancel only before shipping; [domain.js](../functions/src/domain.js), `canTransition` in the online rules).
- E-book orders go straight to `delivered`. A real provider needs `initiated → pending → paid / failed / refunded`, plus a reconciliation job. Not needed while payment is fake.

### 3. High concurrency, performance and scale

**3.1 Timeouts and errors: Partial**
- Functions: `maxInstances: 12`, App Check enforced outside the emulator, 120 s timeout only on `deleteAccount` ([common.js:17](../functions/src/common.js:17)). Expected errors are `HttpsError`s; unexpected errors become `INTERNAL`, and the client shows a friendly message ([store.dart:119](../lib/store.dart:119)).
- `maxInstances: 12` caps cost but will reject traffic at 10,000 users (each instance handles 80 concurrent requests by default on 2nd-gen, so about 960 in-flight calls).
- Client: emulator calls time out after 40 s and AI calls after 18 s. Online Firestore calls have no app-level timeout; the SDK retries with backoff. Most screens show "Try again" on error. OK for a demo.

**3.2 Indexes and pagination: Partial**
- Every composite query has an index: `books(status, publishedAt)`, `orders(uid, createdAt)`, `orders(kind, createdAt)` in [firestore.indexes.json](../firestore.indexes.json). Indexes `orders(status, subtotal)` and `books(status, language, publishedAt)` / `books(status, categoryIds, publishedAt)` are not used by any current query (minor extra write cost).
- Unbounded queries:
  - The whole catalogue is loaded once, capped at 250, and searched on the device ([store.dart:264](../lib/store.dart:264)). Book 251 and later never appear in Home or search.
  - Staff/admin lists stream entire collections with no limit and sort on the device: books, categories, staff applications, orders, reports ([management.dart:1549](../lib/management.dart:1549), queries at lines 22, 701, 1044, 1095, 1164). With 50,000 orders this downloads 50,000 documents on every open.
  - A customer's order history has no limit ([commerce.dart:36](../lib/commerce.dart:36)).

**3.3 Caching and disposal: OK**
- Firestore offline persistence is on by default on Android and iOS (not explicitly configured, which is fine).
- Covers are cached in memory (32 entries) ([store.dart:331](../lib/store.dart:331)); asset covers use `cacheWidth`.
- Streams are owned by `StreamBuilder`. The only manual subscription is cancelled in `dispose` ([discovery.dart:700](../lib/discovery.dart:700)). Reader timer and scroll controller are disposed ([commerce.dart:1804](../lib/commerce.dart:1804)).

**3.4 Data model: Partial**
- IDs are random (no monotonic hot spots).
- Online: e-book text and cover bytes are stored inside Firestore documents (limits 400 KB text and 700 KB cover in the editor, [management.dart:183](../lib/management.dart:183)). Fine for short demo stories; real books need Cloud Storage (Blaze plan).
- `config/store` is read inside every checkout transaction. Reads don't contend, so this is OK.
- Book-stock hot document: see 1.2.

**3.5 Load testing: Missing**
No k6, Artillery or emulator stress script exists. See P2-5 for a starter script.

### 4. Security, access control and hardening

**4.1 Injection and validation: Partial**
- No SQL, no WebViews, no raw HTML rendering. Callable inputs go through `id()`, `text()`, `integer()`, `oneOf()` validators ([common.js](../functions/src/common.js)); IDs must match `^[A-Za-z0-9_-]{1,128}$`, so path traversal is impossible. Online order IDs must match `^[a-f0-9]{36}$`.
- `hasOnly` whitelists exist for users, cart, progress, bookmarks, settings, applications, orders, library, reports and edition files.
- Gaps:
  - `validBook` has no key whitelist ([firestore.online.rules:172](../firestore.online.rules:172)), so staff can add arbitrary fields to public book documents (for example `featured: true`, or large junk fields).
  - `catalogueCovers` create does not check that `bookId` exists, and covers are never deleted ([firestore.online.rules:202](../firestore.online.rules:202)).
  - Both are staff-only, so the risk is low. See P2-2.

**4.2 Privilege escalation: OK**
- Clients cannot write `access/*`, `config/*`, `inventory/*`, `audit/*` or `deletionJobs/*` on either backend. Online, only the owner (by UID in `config/store.adminUid`, which can only be changed in the console) can approve staff, and the main admin role is protected.
- Local backend requires both a custom claim (`storeRole`) and the live `access` document ([common.js:73](../functions/src/common.js:73), [firestore.rules](../firestore.rules)), so suspension takes effect immediately even with an old token.
- Online uses Firestore role documents instead of custom claims. That is the only option on Spark without a server, and it is safe because those documents are rule-protected. If you move online to Blaze, switch to claims plus document like the local backend.

**4.3 Tokens and App Check: Partial**
- Firebase callables verify ID tokens automatically. Revocation isn't checked per call, but `requireRole` reads the live `access` and `deletionJobs` documents on every sensitive call, which has the same effect. `deleteAccount` requires a sign-in in the last 5 minutes and revokes refresh tokens.
- No tokens in `SharedPreferences` (the package isn't used); Firebase Auth stores its session in platform storage.
- App Check: the online APK activates reCAPTCHA Enterprise ([hosted_ai.dart](../lib/hosted_ai.dart)), and production uses Play Integrity. **Enforcement for Firestore and AI Logic is a console switch that can't be checked from code.** If it's off, a script with the public API key can call Firestore directly (the rules still apply, but bots aren't blocked). See P1-4.
- iOS uses DeviceCheck; README notes it isn't registered yet.

**4.4 Dependencies and secrets: Partial**
- `npm audit`: 8 moderate vulnerabilities, all via `firebase-admin@13` (uuid buffer bounds check, gaxios and others). The fix is `firebase-admin@14.5.1`, a major version upgrade. See P1-5.
- `flutter pub outdated`: only patch and minor updates (file_picker 13.4.1 and transitive packages). No known advisories.
- Secret scan: only Firebase client API keys in [firebase.online.json](../firebase.online.json) and [firebase_hosted_options.dart](../lib/firebase_hosted_options.dart). These are public identifiers, not secrets, but they should be restricted in Google Cloud (P1-4). No service-account JSON, private keys or `key.properties` are present. The emulator auth export has no accounts.

**4.5 Penetration-test readiness: OK**
Rules are tested against the emulator using REST calls (equivalent to `@firebase/rules-unit-testing`): [hosted-access.test.js](../functions/test/hosted-access.test.js), [hosted-commerce.test.js](../functions/test/hosted-commerce.test.js), [emulator.test.js](../functions/test/emulator.test.js). They cover IDOR on orders and libraries, self-promotion, editing published editions, price tampering, cross-user stock, archived-book access and suspended staff. No deep links are declared in [AndroidManifest.xml](../android/app/src/main/AndroidManifest.xml). Cleartext traffic is allowed only in the `demo` flavor (for the local emulator).

**4.6 Release hardening and rate limiting: Partial**
- `android:allowBackup="false"` OK. No `print`/`debugPrint` calls in `lib/`. Flutter enables R8 for release builds by default.
- The README build commands don't use `--obfuscate --split-debug-info`.
- The online APK is signed with this PC's debug key ([build.gradle.kts:48](../android/app/build.gradle.kts:48)). If this PC is lost, phones can't install updates.
- Rate limits: reports allow one per second (effectively none). Checkout, cart and application writes have no per-user limit (see 1.2). Callables are capped by `maxInstances` only.

### 5. Testing

**5.1 Unit tests: Partial.** 10 Flutter tests (search, money formatting, discovery, reader) and 5 backend domain tests. No tests for `Book.fromMap`, cart rules (`_CartLine.available`), `_parseTaka`, or the hosted commerce class against a mocked Firestore.

**5.2 Integration with emulators: OK.** Backend suite (9 scenarios) and online rules suite (3 scenarios) both run against the Firebase emulators and pass.

**5.3 End-to-end: Partial.** [store_flow_test.dart](../integration_test/store_flow_test.dart) and [admin_flow_test.dart](../integration_test/admin_flow_test.dart) cover browse, cart, checkout and staff publishing on an Android emulator. Missing: sign-up, password reset, failure recovery (network loss mid-checkout), offline-to-online sync, and the online flavor.

**5.4 CI: Missing.** The folder isn't a git repository yet, and there is no pipeline. See P1-3.

### 6. Data protection, financial integrity and compliance

**6.1 PII: Partial**
- Delivery name, phone and address live only inside private `orders` documents (owner, staff for print orders, admin). Public `books` and `categories` contain no PII. No analytics or crash SDK, so nothing leaks into logs.
- Local backend: full self-service deletion that removes private data and anonymises kept orders ([accounts.js:171](../functions/src/accounts.js:171)).
- **Online: "Delete account" is hidden** ([account.dart:876](../lib/account.dart:876)) and deletion is owner-assisted. Google Play requires an in-app deletion path and a web deletion link. See P0-2.
- No data export (right of access). See P2-4.

**6.2 Financial integrity: Partial**
- Money is integer poisha everywhere; price input is parsed without doubles ([management.dart:1660](../lib/management.dart:1660)).
- Prices and totals are always set by the server: computed in functions, or checked by rules against the book document online (`before.printPrice == line.unitPrice`, `subtotal == sum`, `delivery == 6000`). OK.
- Audit ledger: the local backend writes an `audit` record in the same transaction as every sensitive action ([common.js:81](../functions/src/common.js:81)), and clients can't read or write it. **Online has no audit ledger**; only orders and `reviewedBy` remain. See P2-3.

**6.3 Observability: Missing.** No Crashlytics, no structured function logging, no alerts on errors, rule denials or failed checkouts. See P1-2.

---

## 3. Prioritised action plan

### What to do first (operational, not code)
1. Publish the updated online rules (needed for the excerpt and reading-guide fixes):
   ```powershell
   firebase.cmd deploy --project boi-potro --config firebase.hosted.json --only firestore
   ```
2. Rebuild the APK with obfuscation (P1 hardening):
   ```powershell
   flutter build apk --release --flavor online --dart-define-from-file=firebase.online.json --obfuscate --split-debug-info=build/symbols
   ```
3. Create the git repository when ready (`git init`), commit, and keep `build/symbols` out of git but backed up.

### P0: required before any public store release

**P0-1 Real payment provider (when you leave demo mode).** Keep the fake flow for the class demo. Before real money: Google Play Billing for e-books (required by Play policy for digital goods), server-side purchase verification, refund handling, and the state machine in P1-6. Online cannot do this on Spark; it needs Cloud Functions (Blaze).

**P0-2 Account deletion in the online build.** Minimum version that works on Spark: let the user lock their own account and file a deletion request, and give the owner a checklist.

`firestore.online.rules`, inside `match /databases/{database}/documents`:
```
match /deletionJobs/{uid} {
  allow get: if owner(uid) || administrator();
  allow list: if administrator();
  allow create: if owner(uid)
    && request.resource.data.keys().hasOnly(['requestedAt', 'email'])
    && request.resource.data.requestedAt == request.time
    && request.resource.data.email == request.auth.token.email;
}
```
Because `active()` already treats an existing `deletionJobs/{uid}` as locked, the account becomes read-only at once.

`lib/account.dart`: show "Delete account" for online too, and in `_VerifyPasswordScreenState._submit` branch on `store.onlineDemo`:
```dart
if (widget.deleteAccount && widget.store.onlineDemo) {
  final uid = user.uid;
  final db = widget.store.db;
  await db.collection('deletionJobs').doc(uid).set({
    'requestedAt': FieldValue.serverTimestamp(),
    'email': user.email,
  });
  // Remove what the rules let the owner delete; the owner removes the rest.
  for (final name in ['cart', 'progress', 'bookmarks']) {
    final docs = await db.collection('users').doc(uid).collection(name).get();
    for (final doc in docs.docs) {
      await doc.reference.delete();
    }
  }
  await db.doc('users/$uid/settings/reading').delete();
  await widget.store.auth.signOut();
}
```
Then publish a deletion web page (Play Console asks for its URL) and document the owner steps in [docs/online-owner.md](online-owner.md).

**P0-3 Release signing.** Create an upload keystore and `android/key.properties`, and sign the online flavor with it instead of the debug key:
```kotlin
create("online") {
    dimension = "environment"
    signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
}
```

### P1: high

**P1-1 Stop stock hoarding with unpaid orders.**

Online rules: add a per-user order cooldown, written in the same transaction as the order (same pattern as `reportThrottle`):
```
match /orderThrottle/{uid} {
  allow create, update: if owner(uid) && active(uid)
    && request.resource.data.keys().hasOnly(['updatedAt', 'orderId'])
    && request.resource.data.updatedAt == request.time
    && existsAfter(/databases/$(database)/documents/orders/$(request.resource.data.orderId))
    && !exists(/databases/$(database)/documents/orders/$(request.resource.data.orderId))
    && (!exists(/databases/$(database)/documents/orderThrottle/$(uid))
      || resource.data.updatedAt + duration.value(2, 'm') <= request.time);
}
```
and in `validPrintOrder` add:
```
&& getAfter(/databases/$(database)/documents/orderThrottle/$(request.auth.uid)).data.orderId == id
```
In [hosted_commerce.dart](../lib/hosted_commerce.dart) `checkout`, add inside the transaction before `tx.set(ref, …)`:
```dart
tx.set(db.collection('orderThrottle').doc(uid), {
  'orderId': ref.id,
  'updatedAt': FieldValue.serverTimestamp(),
});
```
Check the rule read budget: three lines already use most of it, so run `hosted-commerce.test.js` after this change. If the budget is exceeded, drop the limit to two titles per order.

Local backend: cap open orders per customer inside `checkoutPrint`, and expire stale orders:
```js
// functions/src/commerce.js, inside the checkoutPrint transaction after requireRole
const open = await tx.get(db.collection('orders')
  .where('uid', '==', actor.uid).where('status', '==', 'pending').limit(3));
if (open.size >= 3) throw new HttpsError('resource-exhausted', 'Finish or cancel an open order first.');
```
```js
// functions/src/maintenance.js
const { onSchedule } = require('firebase-functions/v2/scheduler');
const expirePendingOrders = onSchedule({ schedule: 'every 60 minutes', region: 'us-central1' }, async () => {
  const cutoff = new Date(Date.now() - 48 * 3600 * 1000);
  const stale = await db.collection('orders').where('status', '==', 'pending')
    .where('createdAt', '<', cutoff).limit(200).get();
  for (const doc of stale.docs) {
    await changeOrderStatus({ orderId: doc.id, status: 'cancelled' }, systemActor, false);
  }
});
```
(Export `changeOrderStatus` and give `requireRole` a system-actor bypass.) Add indexes:
```json
{ "collectionGroup": "orders", "queryScope": "COLLECTION", "fields": [{"fieldPath":"uid","order":"ASCENDING"},{"fieldPath":"status","order":"ASCENDING"}] },
{ "collectionGroup": "orders", "queryScope": "COLLECTION", "fields": [{"fieldPath":"status","order":"ASCENDING"},{"fieldPath":"createdAt","order":"ASCENDING"}] }
```

**P1-2 Crash reporting and alerts.**
```yaml
# pubspec.yaml
  firebase_crashlytics: any   # then pin the version `flutter pub add` picks for your firebase_core
```
```dart
// lib/main.dart
void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    runApp(const BoiPotro());
  }, (error, stack) => FirebaseCrashlytics.instance.recordError(error, stack, fatal: true));
}
// After Firebase.initializeApp in Store.connect:
FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
PlatformDispatcher.instance.onError = (error, stack) {
  FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
  return true;
};
await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
```
Never call `setUserIdentifier` with an email, or `log` with addresses or phone numbers. For functions, log with `logger.error({ action, uid, code })` from `firebase-functions/logger`, and set Cloud Monitoring alerts on function error rate and Firestore rule denials (`firestore.googleapis.com/rules/evaluation_count` filtered by `result=DENY`).

**P1-3 CI pipeline** (once the repo is on GitHub). `.github/workflows/ci.yml`:
```yaml
name: ci
on: [push, pull_request]
jobs:
  flutter:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.47.7', channel: stable }
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test
  backend:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: 22 }
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: 21 }
      - run: npm ci --prefix functions
      - run: npm --prefix functions run check
      - run: npm --prefix functions test
      - run: npm audit --prefix functions --omit=dev --audit-level=high
      - run: npx -y firebase-tools@latest emulators:exec --project demo-boipotro-hosted --config firebase.hosted.json --only auth,firestore "node --test functions/test/hosted-access.test.js functions/test/hosted-commerce.test.js"
      - run: npx -y firebase-tools@latest emulators:exec --project demo-boipotro --only auth,firestore,storage,functions "npm --prefix functions run seed && npm --prefix functions run test:emulator"
```

**P1-4 Lock down the public keys and turn on App Check enforcement.**
- Firebase console → App Check → APIs: enforce for **Cloud Firestore** and **Firebase AI Logic** after checking the metrics page shows nearly all requests verified.
- Google Cloud console → Credentials: restrict the Android key to package `com.solaimanmunna.boipotro` plus your signing SHA-1, the iOS key to the bundle ID, and the web key to your domains. Restrict each key's APIs to the Firebase ones it uses.

**P1-5 Upgrade firebase-admin.** `npm install --prefix functions firebase-admin@^14.5.1`, then run the backend emulator suite. It's a major version, so check the release notes for anything `common.js` uses (`getFirestore`, `AggregateField`, `recursiveDelete`).

**P1-6 Paginate admin lists and the catalogue.**
`_DocumentList` ([management.dart:1520](../lib/management.dart:1520)): order on the server and page with a cursor.
```dart
// Pass an ordered query, e.g. store.db.collection('orders').orderBy('createdAt', descending: true)
static const _page = 25;
final _docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
bool _more = true, _loading = false;

Future<void> _next() async {
  if (_loading || !_more) return;
  setState(() => _loading = true);
  var query = widget.query.limit(_page);
  if (_docs.isNotEmpty) query = query.startAfterDocument(_docs.last);
  final page = await query.get();
  setState(() {
    _docs.addAll(page.docs);
    _more = page.docs.length == _page;
    _loading = false;
  });
}
```
Customer order history: add `.limit(50)` to `_Commerce.orders` ([commerce.dart:36](../lib/commerce.dart:36)). Catalogue: for more than 250 titles, query by category or language on the server (indexes already exist) and use a search service (Algolia or Typesense Firebase extension) instead of device-side search.

**P1-7 Real payment readiness (on the day you add a provider).** Order states `initiated → pending → paid | failed | refunded`; a webhook function that verifies the provider signature against the raw body (`req.rawBody`), rejects timestamps older than 5 minutes, and records `paymentEvents/{providerEventId}` with `tx.create` (duplicates fail, so they are no-ops); and a scheduled job that asks the provider for the status of any order stuck in `pending` for more than 15 minutes.

### P2: medium

**P2-1 Stale edits in the book editor.** Send the `updatedAt` the editor loaded and reject saves if it changed.
```dart
// management.dart _save: add
'expectedUpdatedAt': (widget.initial?['updatedAt'] as Timestamp?)?.millisecondsSinceEpoch,
```
```dart
// hosted_management.dart _saveBook, after reading previous
final seen = data['expectedUpdatedAt'];
final current = (previous?['updatedAt'] as Timestamp?)?.millisecondsSinceEpoch;
if (previous != null && seen != null && seen != current) {
  throw const FormatException('Someone else changed this book. Reopen it before saving.');
}
```
Do the same check in `catalogue.js` `saveBook`.

**P2-2 Whitelist book fields in the online rules.** At the start of `validBook`:
```
d.keys().hasOnly(['title','author','alias','authorBio','description','language','genres','rights',
  'printPrice','ebookPrice','printStock','status','hasEbook','digitalVersion','coverPath',
  'readingGuide','assistantAllowed','createdAt','updatedAt','publishedAt','stockOrder','stockIndex',
  'featured','popular','authorAlias'])
```
In `catalogueCovers` create, add
```
&& existsAfter(/databases/$(database)/documents/books/$(request.resource.data.bookId))
```
so a cover can only be stored for a book that exists (or is created in the same save).

**P2-3 Audit trail online.** Add an append-only `audit/{id}` collection that staff write in the same batch as order-status and catalogue changes, with a rule `allow create: if manager() && request.resource.data.actorUid == request.auth.uid && request.resource.data.createdAt == request.time;` and no update or delete.

**P2-4 Data export.** Add "Download my data" in Settings that collects the user's profile, orders, library and bookmarks into JSON and shares it with `share_plus`.

**P2-5 Load test starter.** `functions/test/load-checkout.js`, run against the hosted emulator:
```js
// node functions/test/load-checkout.js 200
const { key, put, commit, signup } = require('./hosted-fixtures');
const users = Number(process.argv[2] ?? 100);
(async () => {
  const accounts = await Promise.all(Array.from({ length: users }, signup));
  const started = Date.now();
  const results = await Promise.allSettled(accounts.map((user) =>
    commit(user.idToken, [/* the same writes hosted-commerce.test.js uses for one order */])));
  const ok = results.filter((r) => r.status === 'fulfilled' && r.value.ok).length;
  console.log({ users, ok, failed: users - ok, ms: Date.now() - started });
})();
```
Pass criteria: no more successful orders than stock, no 5xx, p95 under 2 s on the emulator. For production numbers use k6 against a staging project, not the live one.

**P2-6 Small items.**
- Report cooldown from 1 s to 30 s ([firestore.online.rules:228](../firestore.online.rules:228), [accounts.js:136](../functions/src/accounts.js:136)).
- Raise `maxInstances` (for example 100) and set `concurrency: 80` explicitly before a large launch ([common.js:17](../functions/src/common.js:17)).
- Remove the unused indexes `orders(status, subtotal)` unless a report needs them.
- Delete the stray `firestore-debug.log` (500 KB) from the project root and add `*-debug.log` to `.gitignore` (already covered by `*.log`).
- Add unit tests for `Book.fromMap`, `_parseTaka`, `_CartLine.available` and `money()` edge cases.
