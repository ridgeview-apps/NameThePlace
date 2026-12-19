# Decisions

Why Name the Place works the way it does. Read the section for an area before changing it. What the code does lives in the code; open work is in [roadmap.md](roadmap.md).

## Product

- **Routes, not random questions.** A course travels between neighbours (e.g. Iceland → Ireland → UK) so nearby places reinforce each other. Reverse and Shuffle are playback modes over the same authored route, not separate routes.
- **A continent is the largest course.** The travel mechanic needs genuinely adjacent neighbours; a cross-continent course would need intercontinental camera leaps that break the sense of travelling through a region.
- **Wrong answers don't force a retry.** Retry-until-correct breaks the route's pacing, so a miss reveals the answer and the player moves on.
- **Categories group courses by what's being named** (Countries, Capitals, Regions), not by place. This keeps the free/paid line visible from the home screen, and new subnational content slots into Regions, plus Capitals when it has capitals.
- **Locked courses stay visible.** A category with locked courses shows a lock, and one that mixes free and locked courses names its free courses up front ("Europe free · 7 more"), so players know what they can play before tapping in. Locked rows open the paywall.
- **Free tier:** every Countries course plus Europe Capitals. World geography at the country level is free; capitals beyond Europe and everything subnational are premium. Europe (countries and capitals both free) is the hook for the upgrade.
- **One "Full Version" purchase** (non-consumable, £2.99) unlocks everything else. A single unlock is simpler to explain and maintain than per-region pricing. The paywall doesn't promise future courses.
  - Called the "Full Version" everywhere: a named tier such as "Name the Place Plus" reads like a subscription.
  - The product IDs (`…unlockeverything`) predate the name, and App Store Connect can't rename them.
  - `isPremium` is per `CourseEntry`, not per category, because free and premium courses share categories.
  - Partial course previews were rejected: a mid-course paywall feels like a bait-and-switch.
- **Subnational place types:** ceremonial counties for England (the most recognisable set), the 8 preserved counties for Wales, council areas for Scotland, and the 32 traditional counties for the island of Ireland.
- **English only.** Localise only alongside market-specific content (e.g. French régions with French), or if App Analytics shows strong non-English demand. The premium content is mostly for English-speaking markets, and translating only the UI would leave English place names on the answer buttons. Per-language names would come from Natural Earth's `NAME_FR`, `NAME_ES`, … fields.
- **Review prompt:** after 3 finished courses since the last ask, on a score of at least 70%, at most once per app version. Asking resets the count, so each later prompt also needs more finished courses.
- **Accessibility nutrition labels:** Larger Text and Sufficient Contrast, not VoiceOver, because naming the highlighted place needs sight of the map.
- **Separate apps for other domains.** The engine has no map knowledge so a future "Name the ___" game (history, science) can reuse it, but each domain ships as its own app.

## Map

- **A custom `Canvas` renderer, not MapKit.** Apple's terms forbid caching map tiles for offline use, and MapKit has no "download this region" API for third-party apps. MapKit as a gesture engine over a bundled `MKTileOverlay` was ToS-compliant but rejected: tiles are raster (bigger and blurrier when zoomed than vector polygons), and the real work (flat per-place fills, precise hit-testing, crisp rendering at any zoom) has to be custom either way.
- **Web Mercator, not equirectangular:** it matches the expected map look, with less high-latitude distortion. Move to Metal only if profiling shows `Canvas` can't keep up.
- **Manual zoom limits:** players can pinch out to 75% of the course overview's zoom, and zoom in to 1.5× the tightest node framing (at least 20,000), so reviewing a finished course gets as close as the game did, even for small, dense places like the English counties.
- **One camera state** (`CameraState`) for both gestures and scripted flights, so they compose and render through one path.
- **iPad framing cap:** a framed place's longest side is capped at `CameraState.maxFramedPlaceSize`, so iPad shows the land around a place instead of filling the screen with it. iPhone framing is unchanged.
- **Travel marker:** a plane on country courses, where hops cross continents, and a top-down arrow on subnational ones, where a plane feels oversized. Any marker must be a top-down silhouette, because it rotates to the heading (a car or train can't be).
- **Current-place glow:** a breathing glow around the coastline, not a full-polygon opacity throb, which read as an alarm flash.
- **The progress HUD sits above the map, outside the question panel,** so it stays visible through the flights between questions instead of disappearing with the panel.
- **Context labels in capital games** are larger (14pt) than visited labels, because the prompt only says "Name the capital", so the map label is the only place the country is named.
- **Vintage Atlas is the only palette.** Prussian blue marks the current place (the engraver's ink of old atlases): it stands apart from the tan land and the olive/red feedback, where amber read as muddy brown. Controls use the sepia ink, not the map accent, because a colour that pops on the map isn't always legible as text on frosted chrome. Colours commented with a contrast ratio must keep it: the app claims the Sufficient Contrast label.

## Map data

- **Natural Earth** (public domain), preprocessed offline into bundled GeoJSON; never fetched at runtime.
- **Topology rule.** Never simplify co-bordering polygons independently within one resource file. Shared borders must have bit-for-bit identical coordinates, or gaps and overlaps show during the pulse animation. Natural Earth's admin-0 and admin-1 data is already consistent, so the generators apply no simplification. If simplification is ever needed, use a topology-aware tool (e.g. TopoJSON), not per-polygon Douglas–Peucker.
- **Lakes are one overlay** in the ocean colour, drawn over both the land and the course fills, so a lake that straddles borders (the Great Lakes, Lake Victoria) needs no per-country cutouts.
- **Countries' `Place.location` is their capital's coordinates** (the GeoJSON `centroid` property), not a geographic centroid. Labels, pins and the trail use the curated `labelAnchor` instead.
- **`labelAnchor` is curated by hand.** Computed centres (bbox centre, vertex average, area-weighted centroid) were rejected: concave countries such as Norway and Finland get centres outside or at the edge of their polygon.
- **Label clashes are fixed in data, not code:** set a per-place `labelDirection` in the generator config (e.g. Bratislava `.right` to clear Vienna). The clash recurs wherever a capital sits close to its country's `labelAnchor`.
- **`subtitle` is data-driven.** Capitals reveal "Paris, France"; a future cities course would leave `subtitle` nil. Render code has no question-type awareness.

## Course authoring

- **Distractors** are the nearest places of the same kind, by `location`. Per-node overrides are only for known-weak cases (isolated islands, micro-states, places with few neighbours in the dataset), to keep route configs light. `distractorExcludeIds` drops geographically misleading neighbours before the nearest pick (e.g. Vatican from Italy's pool and vice versa).
- **Micro-states need a `cameraOverride`.** Tight zooms expose the 110m `world-land` background, which lacks most micro-states, so frame wide enough to show the neighbours (for Andorra, a ~1.3° box showing parts of France and Spain).
- **Context polygons are coloured but never badged.** `CourseSession` keeps context outcomes in their own sets (`contextCorrectPlaceIds`, `contextMissedPlaceIds`), which map to the badge-free `.contextVisited…` states, so a capital question doesn't badge its country as well. Don't merge them into the main sets.

## App Store and releases

- **The App Store name is "Name the Place: Geography Quiz"** because "Name the Place" was taken; the home screen name is "Name the Place".
- **Release notes:** `•` bullets, full stops, no "What's new" heading. The GitHub release reuses them.
- **Kept off the repo:** App Review contact details, notes and any test account stay on App Store Connect only.
- **CI secrets only through GitHub secrets**, never in xcconfigs, workflows or fastlane files, and never exposed to workflows triggered by forks or PRs.
