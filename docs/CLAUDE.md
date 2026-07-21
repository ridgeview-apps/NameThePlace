# CLAUDE.md — Name That Place

## Project

"Name That Place" is an offline-first iOS/SwiftUI geography quiz game. Players travel along pre-planned routes (e.g. Iceland → Ireland → UK) answering multiple-choice questions as the camera pans/zooms to each place. Starting scope: countries and capitals. See `/docs/name-that-place-design-doc.md` for the full design — read the relevant section before implementing any new subsystem.

## Current milestone

Core gameplay loop is complete and validated. Three courses ship: Europe Countries (`mcqCountryName`), Europe Capitals (`mcqCapitalName`), South America Countries (`mcqCountryName`). The rendering stack, camera transitions, trail reveal, pulse/glow animations, and MCQ panel are all working. No persistence/mastery tracking yet.

Active areas of development: completing the Europe courses (currently ~20 countries, missing Luxembourg and many others — these are placeholders, not finished courses), additional course content (US states, UK counties — see design doc §20), flag rendering on visited labels (data model ready, render layer deferred — §18), localization (§19).

## Tech stack

- Swift 6, strict concurrency checking on. Use async/await and actors, not completion-handler patterns.
- SwiftUI only — no UIKit unless something is genuinely impossible in SwiftUI. iOS 18+ deployment target.
- No MapKit, no third-party mapping SDK. The map is a custom `Canvas`-based renderer with a hand-rolled lat/lon → screen projection (Web Mercator). See design doc §4 for why MapKit was rejected — do not reintroduce it.
- No third-party dependencies for the MVP. If SPM packages are added later, note them here.
- Country/place geometry comes from Natural Earth data (public domain), preprocessed offline into bundled simplified GeoJSON (see design doc §4). Never fetch map data over the network at runtime — offline is a hard requirement.

## Project structure

- `Sources/Engine/` — domain-agnostic game engine: course/node progression, question generation, distractor selection, scoring, state machine (design doc §8). Must not import anything Canvas/rendering-specific — this layer is meant to be reusable for future non-geography "Name that ___" games (design doc §3, §13).
- `Sources/Rendering/` — the map renderer: Canvas drawing, projection math, camera model (design doc §6), hit-testing, map state/trail visualization (design doc §7).
- `Sources/Models/` — `Place`, `Course`, `Node` and related data structures (design doc §5).
- `Sources/Data/` — bundled place/course data and the loader that parses it into `Place`/`Course` at launch.
- `Sources/Views/` — SwiftUI views, including the question panel (design doc §11).
- `Resources/` — bundled Natural Earth-derived assets, course JSON files.
- `Tests/` — unit tests.

## Build & project management

This is a standard Xcode-managed project (`.xcodeproj`), created and maintained through Xcode's UI.

- Add new source files via Xcode (File > New > File, or drag into the navigator) so they're automatically registered with the `NameThatPlace` target. If a file is ever added directly on disk outside Xcode, open the project afterward and confirm "Target Membership" is checked for it in the File Inspector — otherwise it won't be compiled.
- Build: `xcodebuild -scheme NameThatPlace -destination 'platform=iOS Simulator,name=iPhone 16' build`
- Test: `xcodebuild -scheme NameThatPlace -destination 'platform=iOS Simulator,name=iPhone 16' test`

## Coding conventions

- SwiftUI views stay small and composable — no giant `body` closures. Extract subviews.
- No force-unwraps (`!`) or force-tries in shipped code paths.
- Models are value types (`struct`); engine/game state is `@Observable` (or `ObservableObject` if targeting an iOS version that needs it).
- Respect the engine/renderer split (design doc §3): the core engine has zero knowledge of maps, Canvas, or SwiftUI rendering details.

## Do not

- Do not introduce MapKit, Google Maps, or any tile-fetching/network-dependent mapping library.
- Do not add source files by writing them to disk outside Xcode without then checking Target Membership — untracked files silently won't build.
- Do not commit raw/unprocessed Natural Earth shapefiles — only the processed, simplified, bundled assets produced by the data pipeline.
