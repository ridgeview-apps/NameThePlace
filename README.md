# Name the Place

Name the Place is an offline-first iOS geography quiz game built with SwiftUI. Players travel along authored routes, answering multiple-choice questions while a custom map camera pans and zooms from place to place.

The current game focuses on countries, capitals, and selected subnational courses. It uses bundled Natural Earth-derived data and does not fetch map tiles or geography data at runtime.

## Features

- Route-based geography quizzes with smooth camera travel between places
- Multiple-choice questions for countries, capitals, states, and provinces
- Custom SwiftUI `Canvas` map renderer with Web Mercator projection
- Offline bundled GeoJSON resources
- Course progress, best scores, and saved sessions persisted with SwiftData
- Playback modes for authored routes: in order, reverse order, and random
- Premium course support through StoreKit configuration

## Requirements

- Xcode 16 or newer
- iOS 18 simulator or device
- Swift 6
- `uv` for Python data-generation and verification scripts

## Project Structure

- `NameThePlace/App/` - app entry point
- `NameThePlace/Models/` - course, node, place, route, and persistence models
- `NameThePlace/Engine/` - domain-agnostic game flow, scoring, questions, and route progression
- `NameThePlace/DataStores/` - bundled data loading and purchase state
- `NameThePlace/Rendering/` - custom map renderer, projection, camera, and visual states
- `NameThePlace/PresentationViews/` - reusable gameplay and course-select UI
- `NameThePlace/Screens/` - top-level SwiftUI screens
- `NameThePlace/Resources/` - bundled course JSON, GeoJSON, basemap data, and assets
- `NameThePlaceTests/` - unit tests
- `Scripts/python/` - deterministic data generators and verification tools
- `docs/` - design notes and agent-facing project guidance

## Build

From the repository root:

```bash
xcodebuild -scheme NameThePlace -destination 'platform=iOS Simulator,name=iPhone 16' build
```

## Test

```bash
xcodebuild -scheme NameThePlace -destination 'platform=iOS Simulator,name=iPhone 16' test
```

## Data Pipeline

GeoJSON and course resources are generated outputs. Do not hand-edit bundled generated data files.

Run the full data drift check after generator or course-data changes:

```bash
uv run --project Scripts/python python Scripts/python/verify_data.py
```

For faster iteration:

```bash
uv run --project Scripts/python python Scripts/python/verify_data.py --quick
```

To regenerate a world region:

```bash
uv run --project Scripts/python python Scripts/python/generate-country-places.py europe
```

Supported regions are `europe`, `north-america`, `asia`, `africa`, `south-america`, and `oceania`.

## Development Notes

- The map is a custom renderer, not MapKit.
- Keep the engine independent of SwiftUI rendering and map-specific concepts.
- Avoid Combine; prefer Swift concurrency and `@Observable`.
- Run `xcrun swift-format format --in-place <file>` on edited Swift files before committing.
- See `AGENTS.md` and `docs/name-the-place-design-doc.md` before changing renderer behavior or data-generation logic.

## Acknowledgements

Map and place data is derived from [Natural Earth](https://www.naturalearthdata.com), which is in the public domain.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
