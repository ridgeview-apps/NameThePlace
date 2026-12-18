# Pre-launch checklist

Everything still to do before the first App Store release. Tick items off as they're done and add new ones as they come up.

## Code

- [x] Folder restructure to mirror Tube Service (App / Models / Engine / DataStores / Rendering / PresentationViews / Screens)
- [x] Data stores: `AppDataStore` owning `PurchaseStore`, `ProgressStore` and `FeatureFlagsStore` (`GameStore` joins it with the `RootView` split)
- [x] Break up `RootView` into `GameScreen` + `GameStore` + small presentation views
- [x] Show a "Running unit tests…" placeholder instead of `RootView` when the app hosts unit tests (as Tube Service does), so tests don't start StoreKit or touch the real UserDefaults
- [x] Screens vs views: every view that reads a store is a `…Screen` in `Screens/` (`CourseSelectScreen`, `FullVersionPaywallScreen`, `FeatureFlagsScreen`), with the course-select rows and paywall parts split out into `PresentationViews/`
- [x] "Bypass Paywall" feature flag, only honoured on TestFlight / Xcode installs
- [x] Decide the minimum iOS version: 1.0 shipped targeting iOS 18.6 (with iOS 26 fallbacks); the project and tests stay on 26.5
- [x] Natural Earth credit in an acknowledgements / about screen (Settings → Acknowledgements)
- [x] Settings screen (gear on the home screen): Contact Us, Rate This App, Restore Purchases, app version and acknowledgements. The hidden Feature Flags screen now opens from 10 taps on the App Version row
- [x] Add a privacy policy link to Settings once the URL exists (Settings → Privacy Policy, opening the shared ridgeviewapps.com policy)
- [x] Flags on visited labels (design doc §18): already rendered as "🇫🇷 France" in `drawVisitedLabels`, despite §18 calling it deferred
- [x] Decide whether localization (design doc §19) blocks launch. No: English only at launch, because the premium content is mostly for English-speaking markets. The string catalog covers all UI text, but place names and course titles come from the bundled JSON/GeoJSON and stay English; translating those would need per-language data
- [x] String catalog: move all user-facing text into `Localizable.xcstrings` (English only for now), so adding a language later only needs translations. Decide between plain literal keys and generated symbol keys (Tube Service uses symbols, e.g. `Text(.tubeServicePlusTitle)`). Done in Chunk 4c with symbol keys; `StringCatalogTests` keeps it that way
- [ ] ±180° pan gap on the map
- [x] Confirm the 10-tap Feature Flags screen behaves as intended in Release (checked with TestFlight build 1.0.0 (5), a Release build)
- [x] Zero build warnings (app and tests)

### In-app purchase

- [x] Bug: the paywall stays open after buying (it only closes after Restore purchases). A purchase made in a StoreKit `ProductView` isn't reported through `Transaction.updates`, and nothing handles its result, so `hasUnlockedEverything` never changes. Fix with `.onInAppPurchaseCompletion` → `PurchaseStore.handlePurchaseResult`, as Tube Service's `TubeServicePlusView` does
- [x] Bring the purchase store and paywall behaviour in line with Tube Service (one-off purchase instead of a subscription): restore alerts, failure handling, restore link styling
- [x] Paywall revamp: copy, icons and layout (e.g. "US States and State Capitals" undersells the Canada and UK/Ireland packs, and "Capital routes beyond Europe" needs checking against the catalogue)
- [x] Call the purchase the "Full Version" everywhere: it's currently "Unlock Everything" (locked-row caption), "Unlock All Courses" (paywall title, button, StoreKit display name) and "unlock purchase" (restore message). Say "courses", not "routes"; list what's included (capitals worldwide, US states, Canadian provinces, UK & Ireland counties) in the paywall and the StoreKit / App Store Connect description; drop the "Future premium routes" promise. Keep the product IDs (App Store Connect can't rename them); optionally rename `UnlockEverythingPaywallView` / `hasUnlockedEverything` to match
- [x] Restore Purchases outside the paywall too (it's currently only reachable by tapping a locked course). Put it in the about screen, along with the Natural Earth credit, version and privacy/support links
- [x] After the paywall revamp, replace the in-app purchase review screenshot (in both apps) and the placeholder display name and description
- [x] Close button on the paywall sheet (it can only be swiped away). Use `CloseButton` from `OlderOSFallbacks.swift`, as Settings does. The Feature Flags sheet has the same gap (debug-only, lower priority)

### Course select

- [x] Continue row menu: "Continue" and "Play in order" both use `play.fill`, so they look the same at a glance. Change one or both icons and/or labels
- [x] Settings gear on the home screen: use the same glass circle as the map buttons (a material disc before iOS 26)
- [x] Continue card: drop "In Order" from the progress line ("Question 3 / 46"); only Reverse and Shuffle are named

### Game polish

- [x] Remove the lat/long grid (graticule) from the map
- [x] Enlarged label on arrival: after answering, show the place's label and flag at about 2× size, then shrink it to the normal 10pt as the camera flies to the next place (tied to flight progress). On the last answer, shrink it after a 2–3 s pause. Do this after chunk 5 (`GameStore` will own the just-answered place and flight progress)
- [x] Stronger glow around the question's place: the breathing coastline glow was too subtle to notice
- [x] Review prompt on the completion sheet: after 3 finished courses since the last ask, on a score of at least 70%, at most once per app version
- [x] Single map theme: Vintage Atlas only. The Classic theme, the accent override, the Feature Flags Appearance section and the debug palette menu are gone
- [x] Arrival label: keep the 2× label inside the screen when the place is near an edge (Dublin on the capitals course, Juneau on US state capitals)
- [x] iPad over-zoom: cap how big a place is framed on screen, so iPad shows the surrounding land instead of filling the screen (e.g. Iceland at the start of Europe Countries). iPhone framing unchanged
- [x] Larger country/region label in capital games: the prompt only says "Name the capital", so the map label is the only place the country is named. Draw it at 14pt (about 1.4× the 10pt label) in the Canvas, still nudged clear of the capital pin

## CI and builds

- [x] xcconfigs: Base / Debug / Release + CI Beta / Prod, with `MAIN_TARGET_*` overrides
- [x] Beta app: `.beta` bundle ID and `AppIconBeta` (the icon artwork is tracked under Content)
- [x] fastlane (Beta, App Store, release lanes) ported from Tube Service
- [x] GitHub workflows: branch checks, Beta, App Store, start release, check secret
- [x] Add the repo to the org-level App Store Connect and match secrets
- [x] Create the `app-store` GitHub environment with required reviewers (it gates Submit for review and Publish)
- [x] "Beta Testers" external TestFlight group in the main app. 1.0 went to internal testers only; from 1.1 the App Store workflow sends release builds to "Beta Testers", as in Tube Service
- [x] First Beta build on TestFlight
- [x] Screenshots workflow (needs UI tests), or capture v1 screenshots manually
- [x] Run `verify_data.py` in branch checks, so generated data that's drifted from its generators can't reach `main` (today it's only run by hand)
- [x] Match Tube Service's GitHub repo settings (via `gh api`): turn on "Automatically delete head branches" (`delete_branch_on_merge`), and add a "Protect Main" branch ruleset on the default branch that blocks deletion and force pushes (Tube Service's ruleset has no required checks or reviews, so direct pushes to `main` still work)

## App Store Connect

- [x] Create the app records: main ("Name the Place: Geography Quiz", because "Name the Place" was taken) and Beta ("Name the Place Beta")
- [x] Home screen name "Name the Place" for both apps (the Beta icon has a BETA banner to tell them apart)
- [x] Unlock Everything in-app purchase in both apps, with the product IDs from `Config/*.xcconfig`: `com.ridgeviewapps.nametheplace.appstore.unlockeverything` (main) and `com.ridgeviewapps.nametheplace.unlockeverything` (Beta)
- [x] Price (£2.99), plus localised display name and description for English (UK) as well as English (US)
- [x] Join the App Store Small Business Program
- [x] StoreKit config: fill in `policyURL`
- [x] App Privacy nutrition label: "Data Not Collected"
- [x] Age rating (incl. the 2025 questions, and Shared Location and Dating and Relationships added in fastlane 2.243.0) in `fastlane/metadata/rating_config.json`: every answer None or No. `upload_metadata` uploads it
- [x] Privacy policy URL and support URL (the shared ridgeviewapps.com privacy and support pages)
- [ ] Accessibility nutrition labels: Larger Text and Sufficient Contrast are saved for iPhone and iPad. Publish them once 1.0 is live, because App Store Connect only allows that after a release. Not VoiceOver, because naming the highlighted place needs sight of the map

## Content and metadata

- [x] Name, subtitle, keywords, description, promo text and categories in `fastlane/metadata/` (en-GB). Review contact details and notes are entered on App Store Connect, not in the repo
- [x] Release notes for 1.0 (`•` bullets, full stops, no "What's new" heading). The App Store doesn't show them for a first version, but the GitHub release uses them
- [x] Course titles use two patterns: most read "Asia Capitals" / "Africa Countries", but "Countries of Europe", "Countries of South America", "Capitals of Europe" and "Counties of Ireland" read the other way. Pick one (they show side by side in the Continue row and course lists). Went with "Europe Countries" / "Irish Counties"
- [x] App icon: `Resources/AppIcon.icon` (Icon Composer: ring and land layers on navy). Xcode generates the pre-iOS 26 icons from it, so no fallback set is needed
- [x] Beta app icon: `Resources/AppIconBeta.icon`, the same navy icon with a red BETA banner layer (as in Tube Service)
- [x] Marketing URL: add `fastlane/metadata/en-GB/marketing_url.txt` once the website revamp has a Name the Place page (not a launch blocker)

## QA

- [x] VoiceOver audit
- [x] VoiceOver run-through on a device: answers announce right/wrong, the HUD reads as one sentence, the map is skipped
- [x] VoiceOver focus rests on the Quit button during the flight between questions, before moving to the next prompt. Fixed by keeping the answered panel up through the flight when VoiceOver is on, and speaking the result as the chosen answer's value ("France, Wrong. It's Spain.") instead of a separate announcement, which VoiceOver followed by reading the answer again
- [x] Dynamic Type audit
- [x] Contrast check on the Vintage Atlas theme
- [x] Full play-through of every course on a device
- [x] Purchase, restore and bypass checked on TestFlight

## Before making the repo public

- [x] Add a LICENSE (Tube Service has one)
- [x] Natural Earth credit in the README (public domain, but credit is expected)
- [x] Re-scan history for secrets just before switching (clean on 2026-12-07: no keys, certs or tokens; the author email is already public on Tube Service)
- [x] CI secrets only via GitHub secrets (never in xcconfigs, workflows or fastlane files); no secrets exposed to workflows triggered by forks or PRs
- [x] Review AGENTS.md, docs/ and the design doc for anything that shouldn't be public (pricing ideas, internal notes)
- [x] App Store Connect review notes and any test account details stay out of the repo (they're kept on App Store Connect only)

## Docs

- [x] AGENTS.md architecture section updated after the restructure
- [x] README rewritten to the shared structure (Screenshots, Getting Started, Architecture, Tests, Config, fastlane, CI and releases)
- [ ] README: add the App Store link and screenshots once the app is live (the Screenshots section is a placeholder)
