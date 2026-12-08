# AGENTS.md — Name the Place

Canonical instructions for AI coding agents (Codex, Claude Code, etc.) working in
this repo. `docs/CLAUDE.md` is a pointer to this file.

## Project

> The app was previously named "Name That Place" (`NameThatPlace`). If any script, file, or reference uses that old identifier, update it to "Name the Place" / `NameThePlace`.

"Name the Place" is an offline-first iOS/SwiftUI geography quiz game. Players travel along pre-planned routes (e.g. Iceland → Ireland → UK) answering multiple-choice questions as the camera pans/zooms to each place. Starting scope: countries and capitals. See `/docs/name-the-place-design-doc.md` for the full design — read the relevant section before implementing any new subsystem.

## Git & commits

- **Never commit without explicit approval** — show the diff and wait for confirmation first.
- Commit messages: **single-line subject only** — no body, no `Co-Authored-By` trailer.
- Run `xcrun swift-format format --in-place <file>` on every edited Swift file before committing.
- Pre-staged files are intentional (the user may stage before asking to commit) — not a concern.

## Current milestone

Core gameplay loop is complete and validated. Courses shipped (see `CourseCatalogue.categories`):
- **Europe**: Countries (46) + Capitals (45). Russia clipped to 100°E (offscreen seam) with a `cameraOverride` framing European Russia.
- **Asia**: Countries + Capitals
- **Africa**: Countries + Capitals
- **South America**: Countries (13, incl. French Guiana) + Capitals
- **North America**: Countries (23 sovereign states: mainland, Central America, Caribbean) + Capitals
- **Oceania**: Countries (14 sovereign states) + Capitals
- **United States**: States + State Capitals (premium)
- **Canada**: Provinces + Province Capitals (premium)

The rendering stack, camera transitions, trail reveal, pulse/glow animations, and MCQ panel are all working. SwiftData persistence is in place — best score is stored in `CourseRecord`, and unfinished sessions are stored in `SavedCourseSession` so players can continue later.

Active areas of development: flag rendering on visited labels (data model ready, render layer deferred — §18), localization (§19).

## Upcoming course content

- **UK pack** — planned premium pack under `Regions`. Initial course should be **English Counties**, using **ceremonial counties** for recognizability. Do not label it "UK Counties" until Scotland/Wales/Northern Ireland content exists. Add it through the generated-data pipeline: create a deterministic generator script (likely `Scripts/python/generate-uk-counties.py`), emit bundled resources, add the course config, wire it into `CourseCatalogue`, update verification as needed, then run `verify_data.py`, build, and tests.
- **Any new premium course** — also update `PresentationViews/FullVersionFeatures.swift`, the paywall's hand-maintained list of what the Full Version includes.
- Future UK pack expansion can include Scotland, Wales, and Northern Ireland as separate courses once their place definitions are decided. Make the place-type decision explicit before generating data (e.g. council areas vs historic counties vs ceremonial/traditional counties).

## Pending tasks (priority order)

1. Flag rendering on visited labels (§18)
2. Localization (§19)

## Architectural decisions (already made — do not relitigate)

- **Tests before SwiftData** — establish the test harness before adding persistence.
- **Local Swift package extraction deferred** — the engine/renderer boundary exists structurally in the source folders. Do not extract to a local SPM package until it demonstrably earns the complexity (likely after tests and SwiftData are in place).
- **No Combine** — use async/await throughout. `@Observable` for mutable state, not `ObservableObject`/`@Published`.
- **Separate apps for different domains** — geography, history, science etc. are separate apps, not one app with modes. Cross-promotion between own apps is Apple-permitted.
- **Fast Play feature flag** — `FeatureFlags.isFastPlayEnabled`, one of the hidden testing flags that `FeatureFlagsStore` saves to `UserDefaults`. `AppDataStore` owns the store, and `GameScreen` and `FeatureFlagsView` read it from the environment. `GameStore` seeds `camera.animationScale` when it's created, and `GameScreen` keeps it in sync by calling `GameStore.syncAnimationSpeed()` from `.onChange`. When `true`: `CameraState.animationScale` = `0.15`, `GameStore.feedbackPauseDuration` = `150ms`, `GameStore.lastAnswerLabelHold` = `400ms`. When `false`: `1.0`, `1.5s` and `2.5s` respectively. Toggled via the hidden Feature Flags screen (tap the app title 10 times on the course select screen). Do not replace these with a compile-time `#if DEBUG`.
- **Paywall bypass feature flag** — `FeatureFlags.isPaywallBypassed`, toggled on the same hidden Feature Flags screen. It only applies when `PurchaseStore.allowsPaywallBypass` is true, which `start()` sets from the install's `AppTransaction` environment: `.sandbox` (TestFlight) or `.xcode`, never `.production` or an unreadable record (DEBUG builds treat an unreadable record as `.xcode`). The toggle is hidden when it can't apply. Every course lock and the paywall check `PurchaseStore.hasFullAccess` (bypass or purchase), never `hasFullVersion` directly. The same build ships to TestFlight and the App Store, so don't gate this with a build setting.

## Key implementation notes (non-obvious decisions)

- **MCQ button height equalization** — uses `Grid` + `GridRow` (not `LazyVGrid`) with `.fixedSize(horizontal: false, vertical: true)` on the Grid and `.frame(maxHeight: .infinity)` inside each button label. Background and overlay must be inside the Button label (after `frame(maxHeight: .infinity)`) for the full cell area to be tappable — a background outside the button is decorative only.
- **`selectedId` reset** — `QuestionPanelView` resets `@State private var selectedId` via `.onChange(of: question.correctPlace.id) { selectedId = nil }` to handle SwiftUI reusing the same view instance across question transitions before the exit animation completes.
- **French Guiana** — treated as its own country (`GUF`) in all course data. The generate script uses bbox center (not Natural Earth centroid properties) for any `id_overrides` remapped feature, because Natural Earth properties point to the source country (mainland France).
- **Russia in Europe course** — polygon clipped east to 100°E via Shapely in the generate script (deliberately well beyond the Urals so the straight cut sits offscreen); a `cameraOverride` frames European Russia (~20–65°E).
- **Course select sheet** — `CourseSelectView` is presented as a bottom sheet (`.medium`/`.large` detents) so the map is always visible behind it. It uses a `NavigationStack(path:)` internally for browse group → pack → course drill-down, with iOS 18 zoom transitions (`matchedTransitionSource` + `navigationTransition(.zoom(sourceID:in:))`). Top-level browse groups currently separate `World Geography` from `States & Counties`; packs remain the unit that groups playable courses. Two non-obvious details: (1) `isCourseSelectPresented: Bool` is explicit state in `GameStore` (not derived from `selectedCourseResource`) so the sheet view is fully recreated on each presentation — using a binding on the resource caused a blank second open. (2) `allCourses: [String: Course]` is loaded once by `GameStore.loadMapData()` (called from `GameScreen`'s `.task`) and passed to `CourseSelectView`, so course data survives across sheet presentations and push/pop navigation. The sheet uses `.interactiveDismissDisabled()`.
- **Playback modes** — `PlaybackMode` supports `.inOrder`, `.reverseOrder`, and `.random`. The course-picker ellipsis menu is shared by recent and pack rows via `CoursePlaybackMenu`; add new playback options there instead of duplicating menu items.
- **Continue** — leaving a course saves progress to `SavedCourseSession` (one saved game only); completing a course deletes saved progress and updates `CourseRecord`. `Continue` resumes the saved play order and current node; its ellipsis menu can start over in any playback mode or discard progress.
- **Completion screen sheet** — `CourseCompleteView` is a bottom sheet that can't be swiped away: swiping down collapses it to a short strip (a 150pt detent alongside `.medium`/`.large`) showing the score plus Play Again / Choose Course, with the map behind it interactive so the finished route can be panned and zoomed. The view owns its detents and presentation modifiers. Session data is captured into a `CompletionData` value-type struct (`GameStore.CompletionData`) at the moment the game ends, so the sheet keeps rendering correctly after `session` is cleared. The sheet is presented exactly while `completionData` is non-nil; Play Again and Choose Course clear it to close the sheet.

## Rendering performance (read before touching the map)

**Be extremely cautious with any change to `Rendering/` — map/drawing changes repeatedly introduce panning/flight jitter that is invisible in a static screenshot and only shows when you actually pan and zoom.** The renderer is a hand-rolled `Canvas`; there is no MapKit doing this work for you.

The core fact: `MapView.body` reads observable `camera` properties, and the flight/gesture loops in `CameraState` mutate them roughly per frame, so **the entire Canvas redraws every frame** during any camera motion. Every draw pass, every polygon, every vertex runs 60×/sec, and each vertex reprojection is a `log`/`tan` (Web Mercator). This makes the map uniquely sensitive: work that is trivial once becomes a hotspot when it runs per-frame-per-vertex.

Hard-won rules — violate these and you will regress jitter:

- **No per-frame `drawLayer` / `.blur` / filters in the main Canvas.** A full-screen blurred layer composited every frame is the classic trap — it is exactly what made the coastline-halo pass jitter (later replaced by a plain wide translucent stroke). If you need softness, fake it with translucency/round joins, not a filter.
- **Don't add a draw pass that rebuilds paths already built elsewhere in the same frame.** `makePath` reprojects every vertex; each extra pass over `places` / `backgroundPlaces` multiplies that cost. Reuse paths within a frame and always cull off-screen features first (`isVisible`).
- **Keep the viewport culling, and never cull antimeridian boxes.** The guard is `crossesAntimeridian || longitudeSpan > 180` — Alaska's bbox is the unflagged `[-179…179]` degenerate case.
- **Don't touch the animation pacing.** Replacing the `Task.sleep(16ms)` loops with a `CADisplayLink`/vsync frame clock was tried and made jitter *worse*. Attack per-frame *work*, not pacing.
- **Preserve the tiered-geometry LOD.** `TieredGeometry` mid/low tiers are populated at load by `GeometrySimplifier` (RDP) and switched by `zoomScale` (lowMax=700, midMax=5000). Overview/course-start pans rely on the simplified tiers; disabling them brings back full-resolution jitter.

**Always validate a rendering change by panning and zooming a dense course (e.g. a full continent), not just by looking at a still frame.**

## Data pipeline

The GeoJSON resource files (`Resources/*-places.geojson`, `Resources/world-land.geojson`) are **generated outputs, not editable source.** Their single source of truth is the generators in `Scripts/python/`: `generate-country-places.py`, `generate-us-states.py`, `generate-world-land.py`. See design doc §4 and §5 for the topology rule and per-file provenance.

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

All top-level course/config files in `Resources/*.json` must be written with the canonical pretty-printed JSON formatting enforced by `verify_data.py`. Do not hand-format them differently; if a course config is compact or inconsistently formatted, normalize it through the pipeline formatter/check instead.

Country/state/region courses and their matching capital courses must keep the same route order; capital courses may omit base nodes only when that course deliberately has no capital question for that place. `verify_data.py` enforces this for all continent country/capital pairs and for subnational course pairs, including matching `contextPlaceIds`, question types, and ordered capital subsets.

Use course-level `backgroundExcludeIds` when a course's detailed places do not share IDs with a coarse `world-land` feature that would otherwise bleed through underneath them. Keep paired country/state and capital courses in sync; `verify_data.py` enforces matching exclusions.

Use optional per-node `startAnimationDuration` only for first-node camera outliers that need a slower course-start zoom. When set on a country/state node, set the same value on the matching capital node; `verify_data.py` enforces this.

When changing a `labelAnchor`, verify the point is **on-land** (point-in-polygon against that feature's own geometry) before committing; prefer a central point, not an off-feature "dodge" position.

## Tech stack

- Swift 6, strict concurrency checking on. Use async/await and actors, not completion-handler patterns.
- SwiftUI only — no UIKit unless something is genuinely impossible in SwiftUI. iOS 18+ deployment target.
- No MapKit, no third-party mapping SDK. The map is a custom `Canvas`-based renderer with a hand-rolled lat/lon → screen projection (Web Mercator). See design doc §4 for why MapKit was rejected — do not reintroduce it.
- No third-party dependencies for the MVP. If SPM packages are added later, note them here.
- Country/place geometry comes from Natural Earth data (public domain), preprocessed offline into bundled simplified GeoJSON (see design doc §4). Never fetch map data over the network at runtime — offline is a hard requirement.

## Project structure

- `App/` — the app entry point.
- `Models/` — `Place`, `Course`, `Node` and related data structures (design doc §5).
- `Engine/` — domain-agnostic game engine: course/node progression, question generation, distractor selection, scoring, state machine (design doc §8). Must not import anything Canvas/rendering-specific — this layer is meant to be reusable for future non-geography "Name the ___" games (design doc §3, §13).
- `DataStores/` — the loader that parses bundled place/course data into `Place`/`Course` at launch, and the purchase/entitlement store.
- `Rendering/` — the map renderer: Canvas drawing, projection math, geometry simplification, camera model (design doc §6), hit-testing, map state/trail visualization (design doc §7).
- `PresentationViews/` — "dumb", previewable SwiftUI views, including the question panel (design doc §11) and shared styling.
- `Screens/` — stateful top-level SwiftUI screens that compose the presentation views.
- `Resources/` — bundled Natural Earth-derived assets, course JSON files.
- `Tests/` — unit tests.

## Build & project management

This is a standard Xcode-managed project (`.xcodeproj`), created and maintained through Xcode's UI.

- The `NameThePlace/` folder is a `PBXFileSystemSynchronizedRootGroup` (folder reference). Xcode auto-discovers all files in the tree: `.swift` files are compiled, and resource files (JSON, GeoJSON, asset catalogs) are bundled automatically. No manual "Target Membership" or "Copy Bundle Resources" registration is needed — just add the file to the right subfolder on disk and build.
- Build: `xcodebuild -scheme <SchemeName> -destination 'platform=iOS Simulator,name=iPhone 16' build`
- Test: `xcodebuild -scheme <SchemeName> -destination 'platform=iOS Simulator,name=iPhone 16' test`

## Coding conventions

- SwiftUI views stay small and composable — no giant `body` closures. Extract subviews.
- No force-unwraps (`!`) or force-tries in shipped code paths.
- Models are value types (`struct`); engine/game state is `@Observable` (or `ObservableObject` if targeting an iOS version that needs it).
- Respect the engine/renderer split (design doc §3): the core engine has zero knowledge of maps, Canvas, or SwiftUI rendering details.
- Limit changes to what was asked; do not make unrelated edits.
- Use the Testing framework for unit tests and XCUIAutomation for UI tests.

## Do not

- Do not introduce MapKit, Google Maps, or any tile-fetching/network-dependent mapping library.
- Do not manually add files via Xcode's "Add Files" dialog or drag-into-navigator — the folder reference auto-discovers everything. Just place the file in the correct subfolder on disk.
- Do not commit raw/unprocessed Natural Earth shapefiles — only the processed, simplified, bundled assets produced by the data pipeline.
