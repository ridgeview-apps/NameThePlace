# AGENTS.md — Name the Place

Canonical instructions for AI coding agents (Codex, Claude Code, etc.) working in
this repo. The root `CLAUDE.md` imports this file.

## Project

> The app was previously named "Name That Place" (`NameThatPlace`). If any script, file, or reference uses that old identifier, update it to "Name the Place" / `NameThePlace`.

"Name the Place" is an offline-first iOS/SwiftUI geography quiz game. Players travel along pre-planned routes (e.g. Iceland → Ireland → UK) answering multiple-choice questions as the camera pans/zooms to each place. Courses cover countries, capitals, and states, provinces and counties. `docs/decisions.md` records why the app works the way it does: read the relevant section before changing that area. Ideas and open questions after 1.0 are in `docs/roadmap.md`.

## Git & commits

- **Never commit without explicit approval** — show the diff and wait for confirmation first.
- Commit messages: **single-line subject only** — no body, no `Co-Authored-By` trailer.
- Run `xcrun swift-format format --in-place <file>` on every edited Swift file before committing.
- Pre-staged files are intentional (the user may stage before asking to commit) — not a concern.

## Status

1.0 is live on the App Store. Ideas and open questions are in `docs/roadmap.md`.

`CourseCatalogue.categories` is the list of shipped courses: **Countries** (every continent), **Capitals** (country capitals, then US state and Canadian province capitals) and **Regions** (US states, Canadian provinces and territories, English, Welsh and Irish counties, Scottish council areas).

## Adding a course

- Add it through the generated-data pipeline (see "Data pipeline" below): a deterministic generator script, the bundled resources, the course config, a `CourseCatalogue` entry, any `verify_data.py` updates, then `verify_data.py`, build and tests.
- **Course titles** — place first, then what's named: "Europe Countries", "Irish Counties". `CourseEntry.title` is the short label (e.g. "Europe"), since the category already says what's being named.
- **Subnational courses** — make the place-type decision explicit before generating data (e.g. council areas vs historic counties vs ceremonial/traditional counties).
- **Any new premium course** — also update `PresentationViews/Paywall/FullVersionFeatures.swift`, the paywall's hand-maintained list of what the Full Version includes.

## Architectural decisions (already made — do not relitigate)

- **Local Swift package extraction deferred** — the engine/renderer boundary exists structurally in the source folders. Do not extract to a local SPM package until it demonstrably earns the complexity.
- **No Combine** — use async/await throughout. `@Observable` for mutable state, not `ObservableObject`/`@Published`.
- **Separate apps for different domains** — geography, history, science etc. are separate apps, not one app with modes. Cross-promotion between own apps is Apple-permitted.
- **Fast Play feature flag** — `FeatureFlags.isFastPlayEnabled`, one of the hidden testing flags that `FeatureFlagsStore` saves to `UserDefaults`. `AppDataStore` owns the store, and `GameScreen` and `FeatureFlagsScreen` read it from the environment. `GameStore` seeds `camera.animationScale` when it's created, and `GameScreen` keeps it in sync by calling `GameStore.syncAnimationSpeed()` from `.onChange`. When `true`: `CameraState.animationScale` = `0.15`, `GameStore.feedbackPauseDuration` = `150ms`, `GameStore.lastAnswerLabelHold` = `400ms`. When `false`: `1.0`, `1.5s` and `2.5s` respectively. Toggled via the hidden Feature Flags screen (tap the App Version row in Settings 10 times). Do not replace these with a compile-time `#if DEBUG`.
- **Paywall bypass feature flag** — `FeatureFlags.isPaywallBypassed`, toggled on the same hidden Feature Flags screen. It only applies when `PurchaseStore.allowsPaywallBypass` is true, which `start()` sets from the install's `AppTransaction` environment: `.sandbox` (TestFlight) or `.xcode`, never `.production` or an unreadable record (DEBUG builds treat an unreadable record as `.xcode`). It starts false, so an App Store install never bypasses the paywall with a flag saved by the TestFlight install it replaced. The toggle is hidden when it can't apply. Every course lock and the paywall check `PurchaseStore.hasFullAccess` (bypass or purchase), never `hasFullVersion` directly. The same build ships to TestFlight and the App Store, so don't gate this with a build setting.

## Key implementation notes (non-obvious decisions)

- **MCQ button height equalization** — uses `Grid` + `GridRow` (not `LazyVGrid`) with `.fixedSize(horizontal: false, vertical: true)` on the Grid and `.frame(maxHeight: .infinity)` inside each button label. Background and overlay must be inside the Button label (after `frame(maxHeight: .infinity)`) for the full cell area to be tappable — a background outside the button is decorative only.
- **`selectedId` reset** — `QuestionPanelView` resets `@State private var selectedId` via `.onChange(of: question.correctPlace.id) { selectedId = nil }` to handle SwiftUI reusing the same view instance across question transitions before the exit animation completes.
- **French Guiana** — treated as its own country (`GUF`) in all course data. The generate script uses bbox center (not Natural Earth centroid properties) for any `id_overrides` remapped feature, because Natural Earth properties point to the source country (mainland France).
- **Russia in Europe course** — polygon clipped east to 100°E via Shapely in the generate script (deliberately well beyond the Urals so the straight cut sits offscreen); a `cameraOverride` frames European Russia (~20–65°E).
- **Course select** — `GameScreen` presents `CourseSelectScreen` as a full-screen cover. Its home screen shows `Continue` (the saved game, if any) and the `CourseCatalogue` categories; a `NavigationStack(path:)` pushes `CategoryDetailView` for a category's courses. Settings and the Full Version paywall are sheets on top of it. Two non-obvious details: (1) `isCourseSelectPresented: Bool` is explicit state in `GameStore` (not derived from `selectedCourseResource`) so the cover is fully recreated on each presentation — using a binding on the resource caused a blank second open. (2) `allCourses: [String: Course]` is loaded once by `GameStore.loadMapData()` (called from `GameScreen`'s `.task`) and read by `CourseSelectScreen` from `GameStore`, which also starts, resumes and discards courses for it, so course data survives across presentations and push/pop navigation.
- **Playback modes** — `PlaybackMode` supports `.inOrder`, `.reverseOrder`, and `.random`. The course-picker ellipsis menu is shared by the Continue and course rows via `CoursePlaybackMenu`; add new playback options there instead of duplicating menu items.
- **Continue** — leaving a course (the quit dialog just says "Quit") saves progress to `SavedCourseSession` (one saved game only, so discarding `Continue` never brings back an older game), but only once the player has answered beyond where this visit started, so opening a course and leaving without answering keeps the existing save; completing a course deletes saved progress and updates `CourseRecord`. `Continue` resumes the saved play order and current node; its ellipsis menu can start over in any playback mode or discard progress.
- **Completion screen sheet** — `CourseCompleteView` is a bottom sheet that can't be swiped away: swiping down collapses it to a short strip (a 150pt detent alongside `.medium`/`.large`) showing the score plus Play Again / New Course, with the map behind it interactive so the finished route can be panned and zoomed. The view owns its detents and presentation modifiers. Session data is captured into a `CompletionData` value-type struct (`GameStore.CompletionData`) at the moment the game ends, so the sheet keeps rendering correctly after `session` is cleared. The sheet is presented exactly while `completionData` is non-nil; Play Again and New Course clear it to close the sheet.

## Rendering performance (read before touching the map)

**Be extremely cautious with any change to `Rendering/` — map/drawing changes repeatedly introduce panning/flight jitter that is invisible in a static screenshot and only shows when you actually pan and zoom.** The renderer is a hand-rolled `Canvas`; there is no MapKit doing this work for you.

The core fact: `MapView.body` reads observable `camera` properties, and the flight/gesture loops in `CameraState` mutate them roughly per frame, so **the entire Canvas redraws every frame** during any camera motion. Every draw pass, every polygon, every vertex runs 60×/sec, and each vertex reprojection is a `log`/`tan` (Web Mercator). This makes the map uniquely sensitive: work that is trivial once becomes a hotspot when it runs per-frame-per-vertex.

Hard-won rules — violate these and you will regress jitter:

- **No per-frame `drawLayer` / `.blur` / filters in the main Canvas.** A full-screen blurred layer composited every frame is the classic trap — it is exactly what made the coastline-halo pass jitter (later replaced by a plain wide translucent stroke). If you need softness, fake it with translucency/round joins, not a filter.
- **Don't add a draw pass that rebuilds paths already built elsewhere in the same frame.** `makePath` reprojects every vertex; each extra pass over `places` / `backgroundPlaces` multiplies that cost. Reuse paths within a frame and always cull off-screen features first (`isVisible`).
- **Keep the viewport culling, and never cull antimeridian boxes.** The guard is `crossesAntimeridian || longitudeSpan > 180` — Alaska's bbox is the unflagged `[-179…179]` degenerate case.
- **Don't touch the animation pacing.** Replacing the `Task.sleep(16ms)` loops with a `CADisplayLink`/vsync frame clock was tried and made jitter *worse*. Attack per-frame *work*, not pacing.
- **Preserve the tiered-geometry LOD.** `TieredGeometry` mid/low tiers are populated at load by `GeometrySimplifier` (RDP) and switched by `zoomScale` (lowMax=700, midMax=5000): below `lowMax` a continent or the world is on screen, up to `midMax` is a regional view, and above that one country or state fills the screen and full detail is worth the cost. The RDP tolerances (0.03° mid, 0.12° low) are far below one screen pixel at the zooms that select them, so the simplification is invisible. Overview/course-start pans rely on the simplified tiers; disabling them brings back full-resolution jitter.

**Always validate a rendering change by panning and zooming a dense course (e.g. a full continent), not just by looking at a still frame.**

## Data pipeline

The GeoJSON resource files are **generated outputs, not editable source.** Their single source of truth is the generators in `Scripts/python/`:

| Output | Generator |
|---|---|
| `Resources/World/<region>-places.geojson` | `generate-country-places.py` |
| `Resources/Subnational/us-states-places.geojson` | `generate-us-states.py` |
| `Resources/Subnational/canada-provinces-places.geojson` | `generate-canada-provinces.py` |
| `Resources/Subnational/english-counties-places.geojson` | `generate-uk-counties.py` |
| `Resources/Subnational/welsh-counties-places.geojson` | `generate-welsh-counties.py` |
| `Resources/Subnational/scotland-councils-places.geojson` | `generate-scotland-councils.py` |
| `Resources/Subnational/ireland-counties-places.geojson` | `generate-ireland-counties.py` |
| `Resources/Subnational/ireland-border.geojson` | `generate-ireland-border.py` |
| `Resources/Basemap/world-land.geojson` | `generate-world-land.py` |
| `Resources/Basemap/lakes.geojson` | `generate-lakes.py` |

See `docs/decisions.md` (Map data) for the topology rule.

**Never hand-edit a generated file.** Doing so silently drifts the data away from the scripts, so the next regeneration reverts the change. Every data change goes through the generator instead:
- Label placement tweaks → generator config: `label_anchor_overrides` / `cap_label_dir` (country generator, keyed by output id) or the `STATES` dict (`generate-us-states.py`).
- Carving a territory out of another (e.g. Western Sahara from Morocco) → `split_territories`.
- New places → follow the existing pattern: download Natural Earth data, apply no simplification, emit via `geojson_format.write_geojson`.

Regenerate a region (run from repo root):
```
uv run --project Scripts/python python Scripts/python/generate-country-places.py <region>
```
Regions: `europe`, `north-america`, `asia`, `africa`, `south-america`, `oceania`.

Natural Earth is pinned per script to `NE_REF = "v5.1.2"` so regeneration is deterministic — bump it deliberately, then regenerate and commit the resulting data.

**After any generator change, run the drift check:**
```
uv run --project Scripts/python python Scripts/python/verify_data.py
```
It regenerates every output to a temp file and byte-compares against the committed copy, exiting non-zero on any drift. A semantic/parsed-field comparison is NOT sufficient — geometry vertex order, JSON key order, and number formatting (`-61.20` vs `-61.2`) only surface in a byte/text diff, which is what this check does.

During route/config iteration, use the fast checks:
```
uv run --project Scripts/python python Scripts/python/verify_data.py --quick
```
After changing one generated resource, target just that output while iterating:
```
uv run --project Scripts/python python Scripts/python/verify_data.py --target asia-places.geojson
```
Before committing generated-data changes, run the full default `verify_data.py`.

All course/config JSON files under `Resources/` (outside the asset catalog) must be written with the canonical pretty-printed JSON formatting enforced by `verify_data.py`. Do not hand-format them differently; if a course config is compact or inconsistently formatted, normalize it through the pipeline formatter/check instead.

Country/state/region courses and their matching capital courses must keep the same route order; capital courses may omit base nodes only when that course deliberately has no capital question for that place. `verify_data.py` enforces this for all continent country/capital pairs and for subnational course pairs, including matching `contextPlaceIds`, question types, and ordered capital subsets.

Use course-level `backgroundExcludeIds` when a course's detailed places do not share IDs with a coarse `world-land` feature that would otherwise bleed through underneath them. Keep paired country/state and capital courses in sync; `verify_data.py` enforces matching exclusions.

Use optional per-node `startAnimationDuration` only for first-node camera outliers that need a slower course-start zoom. When set on a country/state node, set the same value on the matching capital node; `verify_data.py` enforces this.

When changing a `labelAnchor`, verify the point is **on-land** (point-in-polygon against that feature's own geometry) before committing; prefer a central point, not an off-feature "dodge" position.

## Tech stack

- Swift 6, strict concurrency checking on. Use async/await and actors, not completion-handler patterns.
- Every target defaults to `MainActor` isolation, so test suites don't need `@MainActor`. `XCTestCase` subclasses in the UI tests must be marked `nonisolated`, because otherwise their inherited initialisers and `setUpWithError()` clash with XCTest's nonisolated ones; mark their methods `@MainActor` instead.
- SwiftUI only — no UIKit unless something is genuinely impossible in SwiftUI. iOS 18+ deployment target.
- No MapKit, no third-party mapping SDK. The map is a custom `Canvas`-based renderer with a hand-rolled lat/lon → screen projection (Web Mercator). See `docs/decisions.md` (Map) for why MapKit was rejected — do not reintroduce it.
- No third-party dependencies for the MVP. If SPM packages are added later, note them here.
- Country/place geometry comes from Natural Earth data (public domain), preprocessed offline into bundled GeoJSON (see "Data pipeline"). Never fetch map data over the network at runtime — offline is a hard requirement.

## Architecture

The app uses MV with data stores, the same pattern as Tube Service: there are no view models. State and logic live in `@MainActor` stores (`@Observable` where views read them), and views read them from the environment.

### Data stores

`NameThePlaceApp` creates one `AppDataStore` and shares it, plus each store it owns, through `appEnvironment(_:)`.

| Store | Owned by | Responsibility |
|---|---|---|
| `AppDataStore` | `NameThePlaceApp` | Creates and owns the stores below; `start()` starts `PurchaseStore` |
| `PurchaseStore` | `AppDataStore` | The Full Version purchase, restore, and the paywall bypass (`hasFullAccess`). Holds `FeatureFlagsStore` to read the bypass flag |
| `ProgressStore` | `AppDataStore` | SwiftData writes: `CourseRecord` best scores and the single `SavedCourseSession` |
| `FeatureFlagsStore` | `AppDataStore` | The hidden testing flags (`FeatureFlags`), saved to `UserDefaults` |
| `GameStore` | `AppDataStore` | Map data, the camera, the current `CourseSession` and its state machine, course select and completion state. Calls `ProgressStore` to save |
| `ReviewPromptStore` | `GameStore` | When to ask for an App Store review, saved to `UserDefaults` |

- `FeatureFlagsStore` is an `@Observable` store rather than `@AppStorage`, so `hasFullAccess` updates every view as soon as the bypass flag changes.
- `GameScreen` forwards `CourseSession` state changes to `GameStore.handleStateChange` from `.onChange`, rather than the store observing the session itself, to keep the flight timing as it was before the store existed.
- `GameStore+MapInputs` derives `MapView`'s inputs (visual states, pulse, travel marker, answer feedback, arrival label) from the store, so `MapView` itself stays a plain input-driven view. These never read the camera's per-frame properties, so `GameScreen` re-renders only when the game moves on; anything tied to flight progress (e.g. the arrival label's scale) is worked out inside `MapView`, which already redraws per frame.
- `AppDependencies` holds only what tests inject: `UserDefaults`, the Full Version product ID and `readInstallEnvironment`. `.live` reads the real values. Don't add anything to it that tests don't need to replace.
- Unit tests run inside the app. The scheme's `-unit-tests` argument (`ProcessInfo.isRunningUnitTests`) swaps `GameScreen` for a placeholder and uses an in-memory model container, so tests never start StoreKit, load the map or touch saved progress.
- UI tests (`NameThePlaceUITests`, so far only the App Store screenshots) launch the app with `-ui-test-scenario <name>`. `UITestScenario` (Debug only) seeds one saved game and some best scores into an in-memory container, and gives the launch its own emptied `UserDefaults` with Fast Play and the paywall bypass on, plus an `.xcode` install environment so the bypass applies without StoreKit. Tests find controls by accessibility identifiers (`courseSelect.continue`, `answer-<placeId>`, …); keep the test target's copy of the scenario names in step with the app's.

### Folders

The app's source folders mirror Tube Service's Swift packages, but they're plain folders in one target, so the compiler doesn't enforce the boundaries. Keep to them by hand.

| Folder | Contents | Rule |
|---|---|---|
| `NameThePlace/App/` | App entry point, `AppDataStore`, `AppDependencies`, `AppConfig`, small app-wide extensions | Wiring only |
| `NameThePlace/Models/` | `Place`, `Course`, `Node`, `CourseCatalogue`, `FeatureFlags`, SwiftData models | Value types plus the `@Model` classes; no logic that needs a store |
| `NameThePlace/Engine/` | `CourseSession`, `Question`: progression, questions, distractors, scoring, state machine | No SwiftUI, Canvas or map knowledge — reusable for future "Name the ___" games |
| `NameThePlace/DataStores/` | The stores above, plus `PlaceLoader` for the bundled data | No views |
| `NameThePlace/Rendering/` | `MapView` (Canvas), projection, camera, geometry simplification, the Vintage Atlas `MapTheme`, visual states | Read "Rendering performance" first |
| `NameThePlace/PresentationViews/` | "Dumb", previewable views: question panel, completion sheet, course-select header and rows, paywall parts, map overlays, Settings view, shared styling, `OlderOSFallbacks` | Take values and closures; never read a store from the environment |
| `NameThePlace/Screens/` | `GameScreen`, `CourseSelectScreen`, `SettingsScreen`, `FullVersionPaywallScreen`, `FeatureFlagsScreen` | Read stores and compose presentation views |
| `NameThePlace/Resources/` | Generated GeoJSON and course JSON (`World/`, `Subnational/`, `Basemap/`), `Localizable.xcstrings`, asset catalog, app icons | Generated data comes from `Scripts/python/` (see "Data pipeline") |
| `NameThePlaceTests/` | Swift Testing unit tests and `TestFixtures` | — |
| `NameThePlaceUITests/` | XCUIAutomation UI tests: `ScreenshotTests` (captured by `fastlane screenshots` through the `NameThePlaceUITests` scheme and its Screenshots test plan), page objects and `SnapshotHelper` | Only reached through the UI test scheme; branch checks don't run it |
| `Config/` | xcconfigs (Base, Debug, Release, `CI/Beta`, `CI/Prod`) and the local StoreKit config | — |
| `Scripts/`, `fastlane/`, `.github/` | Data generators, lint, release lanes and workflows | Shown in the Xcode `Tooling` group, where `fastlane/` and `Scripts/` files are listed by hand |
| `docs/` | Decisions and the roadmap | — |

### Where new code goes

- **Shared state or logic** → a store in `DataStores/`, owned by `AppDataStore` (or by `GameStore` if only the game uses it), and added to `appEnvironment(_:)` if views need it.
- **Something tests need to replace** (defaults, IDs, system reads) → `AppDependencies`.
- **Pure game rules** → `Engine/`.
- **Map drawing** → `Rendering/`, following "Rendering performance" below.
- **A view that only displays values** → `PresentationViews/`, with a preview. **A view that reads stores** → `Screens/`.
- **An iOS 26 API with an older-OS fallback** → a helper in `PresentationViews/OlderOSFallbacks.swift`; call sites don't do their own `#available` checks.
- **User-facing text** → `Localizable.xcstrings` as a symbol key with English text and a translator comment (e.g. `course.select.section.continue`, used as `.courseSelectSectionContinue`), never a plain literal. `StringCatalogTests` checks this after an Xcode build has synced the catalog. Debug-only text is marked "Don't translate". Place names and course titles from the bundled data stay English.
- **Build-time config** (URLs, emails, product IDs) → an xcconfig, exposed through Info.plist and read by `AppConfig` (or `AppDependencies` for the product ID). Each xcconfig keeps build settings and app config / Info.plist values in their own labelled sections; keep the labels even in short files.
- **A new course** → see "Adding a course".

## Build & project management

This is a standard Xcode-managed project (`.xcodeproj`), created and maintained through Xcode's UI.

- The `NameThePlace/` folder is a `PBXFileSystemSynchronizedRootGroup` (folder reference). Xcode auto-discovers all files in the tree: `.swift` files are compiled, and resource files (JSON, GeoJSON, asset catalogs) are bundled automatically. No manual "Target Membership" or "Copy Bundle Resources" registration is needed — just add the file to the right subfolder on disk and build.
- Build: `xcodebuild -scheme <SchemeName> -destination 'platform=iOS Simulator,name=iPhone 16' build`
- Test: `xcodebuild -scheme <SchemeName> -destination 'platform=iOS Simulator,name=iPhone 16' test`

## Coding conventions

- SwiftUI views stay small and composable — no giant `body` closures. Extract subviews.
- No force-unwraps (`!`) or force-tries in shipped code paths.
- Models are value types (`struct`), apart from the SwiftData `@Model` classes; store and engine state is `@Observable`.
- Respect the engine/renderer split: the core engine has zero knowledge of maps, Canvas, or SwiftUI rendering details.
- Limit changes to what was asked; do not make unrelated edits.
- Use the Testing framework for unit tests and XCUIAutomation for UI tests.

## Do not

- Do not introduce MapKit, Google Maps, or any tile-fetching/network-dependent mapping library.
- Do not manually add files via Xcode's "Add Files" dialog or drag-into-navigator — the folder reference auto-discovers everything. Just place the file in the correct subfolder on disk.
- Do not commit raw/unprocessed Natural Earth shapefiles — only the processed, simplified, bundled assets produced by the data pipeline.
