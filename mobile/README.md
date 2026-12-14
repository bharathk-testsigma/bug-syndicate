# Bug Syndicate for Android and iOS

The Bug Syndicate bank as a native app, built with Flutter. Same server, same rules, same test customers and
magic values as the web app, so a test plan written for one works on the other.

## Get the app

Every push to `mobile/` builds the app on GitHub Actions (**Actions → Mobile app**):

| Build | Artifact | Use it for |
| --- | --- | --- |
| Android APK | `bug-syndicate-android-apk` | Real phones, emulators, Testsigma / Arcus / any Appium cloud |
| iOS simulator app | `bug-syndicate-ios-simulator` (`Runner.app`, zipped) | iOS simulators |

The APK is signed with a debug key, so it installs anywhere. A build for real iPhones needs an Apple
developer signing identity and isn't produced yet.

- Android application id: `com.bugsyndicate.app`
- iOS bundle id: `com.bugsyndicate.app`

## Test customers and magic values

Password `Test@1234` for everyone, verification code `123456` (`000000` is always expired).

| Email | Profile |
| --- | --- |
| `avery@bugsyndicate.test` | Everyday customer: checking and savings, 3 verified recipients, two cards |
| `nina@bugsyndicate.test` | Brand new: zero balance, every empty state |
| `paige@bugsyndicate.test` | Power user: 540+ transactions, 64 recipients, higher limits |
| `owen@bugsyndicate.test` | Low balance, failed and reversed transactions, frozen card |
| `leo@bugsyndicate.test` | Locked account |

Amount `13` fails, `777` stays pending for a minute, `666` succeeds then reverses. Recipient account
`00000000` isn't found; biller numbers ending `00` don't respond, ending `11` have no bill due.
The full list is in the app's testing playground.

## The server

The app talks to the real Bug Syndicate server (`https://bug-syndicate.netlify.app/api`, the web app's
`?transport=remote` mode). Each install gets its own **sandbox**, so one tester's data never mixes with another's.
From the testing playground you can reset the sandbox, start a new one, or point the app at another server
(for example a local `npm run serve:api` at `http://10.0.2.2:8788/api` from the Android emulator).

Build against another server: `flutter build apk --dart-define=API_BASE=https://…/api`.

## Test ids

Every control carries a stable id, named like the web app's `data-testid` values (`login-email`,
`login-submit`, `transfer-amount`, `review-confirm`, `otp-0` … `otp-5`, `toast-success`):

- **Android:** the element's `resource-id` (Appium: `By.id("login-submit")` or
  `//*[@resource-id="login-submit"]`)
- **iOS:** the element's `accessibilityIdentifier` (Appium/XCUITest: accessibility id)
- **Flutter tests:** `find.byKey(ValueKey('login-submit'))`

Select boxes open a sheet of options: tap the box (`<name>`), then the option (`<name>-option-<value>`).
Messages under a field are `<name>-error`, `<name>-success` and `<name>-hint`.

Two screens are web pages inside the app: **Sign in with Bug Syndicate ID** and the **biller directory**
in Add biller. Switch to the web context to work in them (Android WebView debugging is on).

## Deep links

`bugsyndicate://app/<section>` opens a section: `transactions`, `transactions?open=<reference>`,
`recipients?add=1`, `bills?tab=history`, `statements`, `cards`, `transfer?to=<recipient id>&amount=25`,
`notifications`, `support`, `profile`, `settings`, `playground`, `playground?reset=1` (resets the sandbox),
`whats-new`. A link that needs a session opens after sign-in.

```
adb shell am start -a android.intent.action.VIEW -d "bugsyndicate://app/playground?reset=1" com.bugsyndicate.app
xcrun simctl openurl booted "bugsyndicate://app/transactions"
```

## Files the app saves

Receipts, statements (PDF, CSV) and transaction exports go to the app's own Downloads folder:
`/sdcard/Android/data/com.bugsyndicate.app/files/Downloads` on Android (`adb pull`, or Appium `pullFile`),
`Documents/Downloads` in the app container on iOS. The playground lists them.

## Develop

```bash
cd mobile
flutter pub get
flutter run                       # a connected device or emulator
flutter test                      # unit and widget tests
python3 tool/adb_drive.py out     # drive an installed build through every section with adb
```

CI (`.github/workflows/mobile.yml`) analyzes, tests and builds on every push, then runs the release build on
an Android 14 emulator against the real API on a local Postgres, driving it by test id the way Appium does.
`tool/gen_releases.py` regenerates the in-app What's new from `src/content/releases.ts`.
