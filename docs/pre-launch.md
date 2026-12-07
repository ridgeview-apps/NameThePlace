# Pre-launch checklist

Everything still to do before the first App Store release. Tick items off as they're done and add new ones as they come up.

## Code

- [ ] Folder restructure to mirror Tube Service (App / Models / Engine / DataStores / Rendering / PresentationViews / Screens)
- [ ] Data stores: `AppDataStore` owning `PurchaseStore`, `ProgressStore`, feature flags and `GameStore`
- [ ] Break up `RootView` into `GameScreen` + `GameStore` + small presentation views
- [ ] "Bypass Paywall" feature flag, only honoured on TestFlight / Xcode installs
- [ ] Decide the minimum iOS version: the app targets 18.6 (with iOS 26 fallbacks), the project and tests 26.5
- [ ] Natural Earth credit in an acknowledgements / about screen
- [ ] Decide whether flag rendering on visited labels (design doc §18) blocks launch
- [ ] Decide whether localization (design doc §19) blocks launch
- [ ] ±180° pan gap on the map
- [ ] Confirm the debug-only palette menu and the 10-tap Feature Flags screen behave as intended in Release
- [ ] Zero build warnings (app and tests)

### In-app purchase

- [ ] Bug: the paywall stays open after buying (it only closes after Restore purchases). A purchase made in a StoreKit `ProductView` isn't reported through `Transaction.updates`, and nothing handles its result, so `hasUnlockedEverything` never changes. Fix with `.onInAppPurchaseCompletion` → `PurchaseStore.handlePurchaseResult`, as Tube Service's `TubeServicePlusView` does
- [ ] Bring the purchase store and paywall behaviour in line with Tube Service (one-off purchase instead of a subscription): restore alerts, failure handling, restore link styling
- [ ] Paywall revamp: copy, icons and layout (e.g. "US States and State Capitals" undersells the Canada and UK/Ireland packs, and "Capital routes beyond Europe" needs checking against the catalogue)

### Course select

- [ ] Continue row menu: "Continue" and "Play in order" both use `play.fill`, so they look the same at a glance. Change one or both icons and/or labels

## CI and builds

- [x] xcconfigs: Base / Debug / Release + CI Beta / Prod, with `MAIN_TARGET_*` overrides
- [x] Beta app: `.beta` bundle ID and `AppIconBeta` (the icon artwork is tracked under Content)
- [x] fastlane (Beta, App Store, release lanes) ported from Tube Service
- [x] GitHub workflows: branch checks, Beta, App Store, start release, check secret
- [ ] Add the repo to the org-level App Store Connect and match secrets
- [ ] Create the `app-store` GitHub environment with required reviewers (it gates Submit for review and Publish)
- [ ] Create the "Beta Testers" external TestFlight group in the main app (the App Store workflow distributes release builds to it)
- [ ] First Beta build on TestFlight
- [ ] Screenshots workflow (needs UI tests), or capture v1 screenshots manually

## App Store Connect

- [ ] Create the app records: main and Beta
- [ ] Unlock Everything in-app purchase in both apps, with the product IDs from `Config/*.xcconfig`: `com.ridgeviewapps.nametheplace.appstore.unlockeverything` (main) and `com.ridgeviewapps.nametheplace.unlockeverything` (Beta)
- [ ] Price, plus localised display name and description for English (UK) as well as English (US)
- [ ] Join the App Store Small Business Program
- [ ] StoreKit config: fill in `policyURL`
- [ ] App Privacy nutrition label (likely "Data Not Collected")
- [ ] Age rating (incl. the 2025 questions), uploaded via `rating_config.json`
- [ ] Privacy policy URL and support URL

## Content and metadata

- [ ] Name, subtitle, keywords, description, promo text in `fastlane/metadata/en-GB/` (it doesn't exist yet). The `upload_metadata` and submit lanes need it, plus `fastlane/metadata/rating_config.json`
- [ ] Release notes for 1.0 (`•` bullets, full stops, no "What's new" heading)
- [ ] App icon: the `AppIcon` set is empty. This blocks the first TestFlight upload, as App Store Connect rejects builds without an icon. Design it in Icon Composer (Liquid Glass layers, with default, dark and tinted appearances) to fit the Vintage Atlas look, and keep a fallback set if the minimum iOS version stays at 18.6
- [ ] Beta app icon: the `AppIconBeta` set exists but is empty. It needs artwork, a variant of the main icon

## QA

- [ ] VoiceOver audit
- [ ] Dynamic Type audit
- [ ] Contrast check on the Vintage Atlas theme
- [ ] Full play-through of every course on a device
- [ ] Purchase, restore and bypass checked on TestFlight

## Before making the repo public

- [x] Add a LICENSE (Tube Service has one)
- [x] Natural Earth credit in the README (public domain, but credit is expected)
- [x] Re-scan history for secrets just before switching (clean on 2026-12-07: no keys, certs or tokens; the author email is already public on Tube Service)
- [x] CI secrets only via GitHub secrets (never in xcconfigs, workflows or fastlane files); no secrets exposed to workflows triggered by forks or PRs
- [x] Review AGENTS.md, docs/ and the design doc for anything that shouldn't be public (pricing ideas, internal notes)
- [ ] App Store Connect review notes and any test account details stay out of the repo

## Docs

- [ ] AGENTS.md architecture section updated after the restructure
- [ ] README rewritten to the shared structure (Screenshots, Getting Started, Architecture, Tests, Config, fastlane, CI and releases)
