# Name the Place

Name the Place is an offline-first iOS geography quiz game built with SwiftUI, available on [the App Store](https://apps.apple.com/app/id6844546782). Each course travels from place to place across a region (e.g. Iceland → Ireland → UK), asking a multiple-choice question at every stop while a custom map camera pans and zooms along the way. Courses cover the countries and capitals of every continent, plus US states, Canadian provinces and territories, and counties and council areas across the UK and Ireland.

All map and place data is bundled with the app. Nothing is fetched at runtime.

## Screenshots

<p>
<img width="200" alt="Europe countries course" src="docs/images/screenshots/01-EuropeCountries.png" />
<img width="200" alt="US states course" src="docs/images/screenshots/02-USStates.png" />
<img width="200" alt="Asia capitals course" src="docs/images/screenshots/03-AsiaCapitals.png" />
<img width="200" alt="Africa countries course complete" src="docs/images/screenshots/04-AfricaCountriesComplete.png" />
<img width="200" alt="Course select" src="docs/images/screenshots/05-CourseSelect.png" />
<img width="200" alt="Regions courses" src="docs/images/screenshots/06-Regions.png" />
</p>

## Getting Started

1. Install the Xcode version in [`.xcode-version`](.xcode-version).
1. Open `NameThePlace.xcodeproj`, select an iOS simulator and tap "Run".

Debug builds use their own bundle ID (`.debug` suffix), so they install alongside the App Store app on a device. The scheme runs with the local StoreKit configuration ([`NameThePlace.storekit`](Config/Storekit/NameThePlace.storekit)), so the Full Version purchase can be tested without App Store Connect.

To run fastlane locally, install the Ruby version in [`.ruby-version`](.ruby-version), then:

```sh
bundle install
bundle exec fastlane unit_tests
```

The test and screenshot lanes need no secrets (see [`Scripts/screenshots.sh`](Scripts/screenshots.sh)). The signing and App Store Connect lanes run on CI, which holds the keys.

The data scripts in [`Scripts/python`](Scripts/python) need [uv](https://docs.astral.sh/uv/) (see [Map data](#map-data)).

## Architecture

The app uses the [MV architecture](https://azamsharp.com/2023/02/28/building-large-scale-apps-swiftui.html): there are no view models. State and logic live in data stores, which views read from the SwiftUI environment.

The source is split into folders that mirror the Swift packages of [Tube Service](https://github.com/ridgeview-apps/tube-service), the app this one shares its structure with:

* `Models` - the data types used across the app (e.g. `Place`, `Course`, `CourseCatalogue`) and the SwiftData models for saved progress
* `Engine` - the game rules: course progression, questions, distractors and scoring. It knows nothing about maps or SwiftUI, so it could drive a future "Name the ___" game in another subject
* `Rendering` - the map: a SwiftUI `Canvas` renderer with its own Web Mercator projection, camera and level-of-detail geometry. There's no MapKit
* `DataStores` - the app's state and business logic
* `PresentationViews` - plain ("dumb") views and reusable components, with no business logic, so they work well in SwiftUI previews
* `Screens` - the screens, which read the data stores and wire everything together
* `App` - the app entry point and the store container

Each arrow points from a folder to the folders that use it:

```mermaid
graph TD
    Models --> Engine
    Models --> Rendering
    Models --> DataStores
    Models --> PresentationViews
    Engine --> DataStores
    Engine --> PresentationViews
    Rendering --> DataStores
    Rendering --> PresentationViews
    Rendering --> Screens
    DataStores --> Screens
    PresentationViews --> Screens
    Screens --> App
    DataStores --> App
```

These are folders in one target rather than packages, so the compiler doesn't enforce the boundaries. The main point is the same as in Tube Service: `PresentationViews` and `DataStores` never use each other, and `Screens` brings them together.

### Data stores

`AppDataStore` is created once by the app and owns the other stores:

* `PurchaseStore` - the Full Version in-app purchase, restore, and a paywall bypass that only works on TestFlight and Xcode installs
* `ProgressStore` - best scores and the saved game, using SwiftData
* `FeatureFlagsStore` - hidden testing flags (e.g. Fast Play), saved in `UserDefaults`
* `GameStore` - the map data, camera, current course and its state machine. It holds `ReviewPromptStore`, which decides when to ask for an App Store review

`AppDependencies` holds only the values tests need to replace (`UserDefaults`, the product ID and the install environment).

### Map data

Map and place data comes from [Natural Earth](https://www.naturalearthdata.com) and is turned into bundled GeoJSON by deterministic Python generators in [`Scripts/python`](Scripts/python). The GeoJSON files are generated outputs, so changes go through the generators rather than the files.

To regenerate a world region (`europe`, `north-america`, `asia`, `africa`, `south-america` or `oceania`):

```sh
uv run --project Scripts/python python Scripts/python/generate-country-places.py europe
```

Each subnational course and the basemap have their own generator (`generate-us-states.py`, `generate-world-land.py` and so on).

See [AGENTS.md](AGENTS.md) for the detailed conventions and [the design doc](docs/name-the-place-design-doc.md) for the reasoning behind them.

## Tests

### Unit tests

Unit tests (`NameThePlaceTests`) use [Swift Testing](https://developer.apple.com/documentation/testing/) and cover the data stores, the game engine, the camera and projection maths, the course catalogue and the string catalog. Run them from Xcode or with `bundle exec fastlane unit_tests`.

The tests run inside the app, which shows a placeholder instead of the game while they do, so they never start StoreKit or touch saved progress.

### UI tests

UI tests (`NameThePlaceUITests`) use [XCUIAutomation](https://developer.apple.com/documentation/xcuiautomation) and run through the `NameThePlaceUITests` scheme. So far they only capture the App Store screenshots (`ScreenshotTests`), which `fastlane screenshots` runs. Each launch starts from a seeded saved game (`UITestScenario`, Debug only) in an in-memory store, with its own settings, so it never touches real progress. Generate them locally with [`Scripts/screenshots.sh`](Scripts/screenshots.sh).

### Data checks

`verify_data.py` regenerates every bundled data file and compares it byte for byte with the committed copy. It also checks the course files' formatting and that each country, state or county course and its capitals course follow the same route:

```sh
uv run --project Scripts/python python Scripts/python/verify_data.py
```

## Config

The app's config uses `.xcconfig` files, which are easier to merge than a `.pbxproj` file:

1. Base (see [`Base.xcconfig`](Config/Base.xcconfig)). This holds the app version and the values every build shares (display name, App Store link, contact email), and the others include it.
1. Debug (see [`Debug.xcconfig`](Config/Debug.xcconfig)). This is used for previews, tests and running the app from Xcode, and uses automatic code signing.
1. Release (see [`Release.xcconfig`](Config/Release.xcconfig)). This is used for CI / App Store builds and uses manual code signing (see [fastlane](#fastlane) below).
1. CI builds add an environment on top of Release: [`CI/Beta.xcconfig`](Config/CI/Beta.xcconfig) for TestFlight betas (with their own bundle ID, icon and in-app purchase product ID) or [`CI/Prod.xcconfig`](Config/CI/Prod.xcconfig) for the App Store.

Values the app reads at runtime are exposed in `Info.plist` and loaded by [`AppConfig`](NameThePlace/App/AppConfig.swift). The Beta and App Store apps are separate App Store Connect apps, so each has its own Full Version product ID.

## fastlane

* [fastlane](https://fastlane.tools) is used to build and distribute the app.
* fastlane's [`match`](https://docs.fastlane.tools/actions/match/) handles code signing for CI builds.
* fastlane uses the [App Store Connect API](https://docs.fastlane.tools/app-store-connect-api/), so CI needs no Apple ID password or 2-factor authentication.
* [`snapshot`](https://docs.fastlane.tools/actions/snapshot/) generates the App Store screenshots, and [`deliver`](https://docs.fastlane.tools/actions/deliver/) uploads them and the App Store metadata.

The lanes are listed in [`fastlane/README.md`](fastlane/README.md), which fastlane generates from the [`Fastfile`](fastlane/Fastfile).

## CI and releases

GitHub Actions workflows build, test and release the app. Their comments explain the details.

* [Branch checks](.github/workflows/branch-checks.yml) lints and runs the unit tests on every push to a `feature/**` or `hotfix/**` branch.
* [Beta](.github/workflows/beta.yml) lints, tests and builds every push to `main` with the Beta config, and uploads it to [TestFlight](https://developer.apple.com/testflight/).
* [Screenshots](.github/workflows/screenshots.yml) generates the App Store screenshots on each device and, with "upload" ticked, replaces the version's screenshots on App Store Connect after an approval. Run it on the release branch of the version to change.
* [Check Secret](.github/workflows/check-secret.yml) prints a fingerprint of a repository secret, to compare with a local value from [`Scripts/fingerprint-secret.sh`](Scripts/fingerprint-secret.sh).

To release a version:

1. Run [Start release](.github/workflows/start-release.yml) on `main`. It's a dry run unless you untick it. It creates `release/<version>` for the version in `Base.xcconfig`, bumps `main` to the next version, and starts the App Store workflow on the release branch and Beta on `main`.
1. The [App Store](.github/workflows/app-store.yml) workflow's **Build and upload** job builds with the Prod config, uploads to TestFlight and syncs the App Store metadata.
1. Approve **Submit for review** to send the build to App Review. It also tags the commit with the version and creates a draft GitHub release.
1. Once Apple approves the version, approve **Publish** to release it on the App Store. It also publishes the GitHub release and deletes the release branch.

## Acknowledgements

Map and place data is derived from [Natural Earth](https://www.naturalearthdata.com), which is in the public domain.

## License

Licensed under the Apache License, Version 2.0. See [LICENSE](LICENSE).
