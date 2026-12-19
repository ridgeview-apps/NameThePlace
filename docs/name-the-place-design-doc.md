# Name the Place — Design Doc

*iOS / SwiftUI geography learning game. Offline-first, zoomable map, route-based learning.*

Last updated: 2026-12-09

## 1. Concept

A geography quiz game that teaches places of the world by "traveling" along pre-planned routes rather than jumping randomly around the map. Courses cover countries and capitals, plus states, provinces and counties. Planned expansion: cities. Longer-term: the same engine repurposed for other "Name the ___" games outside geography (e.g. history — kings/queens; science — elements).

Must work fully offline. Country polygons need enough detail that shapes are recognizable (good coastlines), not simplified blobs.

## 2. Core Gameplay Loop

1. Player selects a course (e.g. "Europe Countries").
2. Map opens on a world/regional view, then the camera travels to the first place in the route.
3. A multiple-choice question appears ("Name the country") with 4 options: 1 correct, 3 distractors.
4. Player answers. Correct → brief positive feedback → camera eases to the next place in the route → next question. Incorrect → correct answer is revealed, player continues (see §10), and the place is flagged for later review.
5. Camera transitions are always smooth and directional — no hard cuts — reinforcing the sense of geographic travel along the route.
6. Pinch-to-zoom and pan are always available to the player, independent of the scripted camera movements.

Routes are intentionally sequential — e.g. Iceland → Ireland → UK → Portugal → Spain → France → Germany — rather than unrelated jumps, to build spatial intuition (adjacent/nearby places reinforce each other). Players can also choose alternate playback modes over the same authored route: reverse order, or shuffle.

## 3. Architecture Overview

Split the system into two layers so the geography game isn't a dead end if/when other "Name the ___" domains get built:

- **Core engine** (domain-agnostic): course/node progression, question generation, distractor selection, scoring, and progress persistence hooks. Has no knowledge of maps.
- **Renderer** (domain-specific): implements a `PlaceRenderer`-style protocol — "focus on node X," "present these answer options," "handle a selection." The map view is one implementation. A future periodic-table grid or historical timeline would be others, reusing the same engine, progress store, and question UI chrome.

This split is why a fully custom map renderer (§4) is worth the extra upfront work — it's a component you own and can repurpose, not a one-off integration with a maps SDK.

## 4. Map Rendering Approach

**Decision: fully custom renderer, not MapKit.**

Rejected: MapKit with Apple's satellite/standard tile imagery. Apple's terms of service prohibit caching or pre-fetching map tiles for offline use, and MapKit doesn't expose a supported "download this region" API for third-party apps. Photographic satellite imagery is also the wrong visual style for a clean, recognizable-shape quiz.

Considered: MapKit purely as a gesture/camera engine, with Apple's imagery replaced entirely by a self-hosted `MKTileOverlay` (`canReplaceMapContent = true`) built from bundled, pre-rendered tiles, plus `MKPolygon` overlays for the actual countries. This is ToS-compliant and offline-capable, and would give pinch-zoom/region-animation for free. Rejected in favor of a fully custom build because: MKTileOverlay is raster-only (bigger bundle size, blurrier at zoom vs. vector-drawn polygons), and the interesting work — flat per-country fills, precise tap hit-testing, crisp rendering at any zoom — has to be built from scratch either way, so the tile layer would end up being little more than an ocean-color backdrop.

**Chosen approach:** SwiftUI `Canvas` renders country polygons directly, projected from lat/lon to screen space via a hand-rolled projection function (Web Mercator recommended over equirectangular — matches expected "map" look, less high-latitude distortion). Fall back to Metal/layer-backed drawing only if profiling shows `Canvas` can't keep up during gesture-driven redraws — don't pre-optimize.

**Data source:** Natural Earth (public domain, no attribution required). Admin-0 country polygons at 1:10m resolution give good coastline detail; a populated-places layer supplies capitals. Natural Earth also ships 50m/110m simplified tiers — bundle multiple resolutions and swap by zoom level (full detail zoomed into one country, simplified for whole-world views) for performance and file size.

**Data pipeline:** Natural Earth GeoJSON (downloaded once from GitHub) → filter/clean → write to `NameThePlace/Resources/*.geojson` → parsed at launch into `Place` structs with centroid and bbox pre-computed. Scripts live in `Scripts/python/`; dependencies are managed with [uv](https://docs.astral.sh/uv/) (`pyproject.toml` + `uv.lock` in that directory). Run `uv sync` once inside `Scripts/python/` to set up the virtualenv, then invoke scripts from the project root via `uv run --project Scripts/python python Scripts/python/<script>.py`. A custom binary format is a later optimization if load time becomes an issue.

**Topology rule (critical for shared borders):** Never apply polygon simplification independently to co-bordering polygons in the same resource file. Adjacent polygons that share a border must produce bit-for-bit identical coordinates along that border — otherwise gaps or overlaps appear during the pulse animation. For sub-national data within one country (e.g. US states), Natural Earth 10m admin-1 data is already topologically consistent within a country, so no simplification should be applied at all (`generate-us-states.py` enforces this). For country-level data, if simplification is ever needed, use a topologically-aware tool (e.g. TopoJSON) rather than running Douglas-Peucker per polygon independently. Note: this rule does not conflict with the micro-state gap-fitting approach (§16) — gap-fitting works at any level of detail. However, if a resource file is ever regenerated at a different detail level, all micro-state polygons in that file must be re-derived to match the new neighbour coordinates.

**Hit-testing** (for future "tap the country" question types): inverse-project the tap location through the same camera/projection function used for rendering, then run point-in-polygon against the place geometry. No different in principle from what MapKit would have required anyway.

## 5. Data Model

```
Course {
  id, title, region
  placesResource                 // name of the GeoJSON bundle resource
  nodes: [Node]
  showContextLabels: Bool        // show context place name labels on-map during questions (default false)
}

Node {
  placeId
  questionType                   // .mcqCountryName | .mcqCapitalName
  cameraOverride?                // manual bbox/padding override
  distractorPoolOverride?        // explicit distractor list override
  contextPlaceIds?: [String]     // polygons to highlight as context (e.g. parent country during capital question)
}

Place {
  id, name, kind                 // kind: country / capital / city / ...
  location, bbox                 // GeoJSON `centroid`; capital coordinates for countries
  geometry                       // polygon/multipolygon, per zoom tier (nil for capitals — point-only)
  labelAnchor?: Coordinate       // explicit visual label position; required for countries, nil for capitals/cities
  isoAlpha2?: String             // ISO 3166-1 alpha-2 code; present on countries and capitals (parent country's code)
  subtitle?: String              // secondary label text, e.g. "France" for Paris; nil = name only
  labelDirection: LabelDirection // which side of the pin the visited label appears on (default .below)

  // Computed
  pinCoordinate                  // labelAnchor ?? location — used for trail nodes and visited icon placement
  visitedLabel                   // "name, subtitle" if subtitle present, else just name
  flagEmoji?                     // Unicode flag from isoAlpha2 (e.g. "DE" → "🇩🇪")
}

LabelDirection: above | below | left | right
```

Courses are plain JSON, editable without a rebuild — matches the requirement that routes be tweakable. A future in-app or external course editor is a natural extension of this format.

**Courses built so far:** (registered in `CourseCatalogue.categories`)
- `europe-countries` — 46 European countries, `mcqCountryName`. Complete. Route: Iceland → British Isles → Iberia → France/Monaco → Italy/micro-states → Malta/Greece/Cyprus → Balkans → Central Europe → Benelux/Germany → Eastern Europe (incl. Russia with cameraOverride framing European Russia) → Baltics → Scandinavia.
- `europe-capitals` — 45 European capitals (all 46 countries except Vatican, whose capital is itself), `mcqCapitalName`, each node has `contextPlaceIds` pointing to the parent country polygon. Complete.
- `south-america-countries` / `south-america-capitals` — 13 South American countries (incl. French Guiana), `mcqCountryName` / `mcqCapitalName`. Complete.
- `north-america-countries` / `north-america-capitals` — 23 sovereign states (mainland, Central America, Caribbean), `mcqCountryName` / `mcqCapitalName`. Complete.
- `asia-countries` / `asia-capitals` — `mcqCountryName` / `mcqCapitalName`. Complete.
- `africa-countries` / `africa-capitals` — `mcqCountryName` / `mcqCapitalName`. Complete.
- `oceania-countries` / `oceania-capitals` — 14 sovereign states, `mcqCountryName` / `mcqCapitalName`. Complete.
- `us-states` — all 50 US states, `mcqStateName`. Generated by `Scripts/python/generate-us-states.py` from Natural Earth 10m admin-1 data with no simplification applied (see topology rule in §4).
- `us-state-capitals` — all 50 US state capitals, `mcqCapitalName`, each node has `contextPlaceIds` pointing to the state polygon. Capital pins have `subtitle` set to the state name so the visited label reads "Augusta, Maine" etc. `showContextLabels` is absent (defaults false) so the state name is not revealed on-map during the question.
- `canada-provinces` — 13 Canadian provinces and territories, `mcqStateName`. Generated by `Scripts/python/generate-canada-provinces.py`.
- `canada-province-capitals` — Canadian provincial and territorial capitals, `mcqCapitalName`, each node has `contextPlaceIds` pointing to the province/territory polygon. Capital pins have `subtitle` set to the province/territory name.

**GeoJSON resource provenance:**
- `europe-places.geojson` — regenerated from Natural Earth 50m data using `uv run --project Scripts/python python Scripts/python/generate-country-places.py europe`. Topologically consistent; no manual simplification applied. Russia geometrically clipped east to 100°E via Shapely (deliberately beyond the Urals so the straight cut sits offscreen; a `cameraOverride` frames ~20–65°E). `labelAnchor` values reviewed; micro-state gap-fitting is no longer needed (see §16).
- `south-america-places.geojson`, `north-america-places.geojson`, `asia-places.geojson`, `africa-places.geojson`, `oceania-places.geojson` — same provenance as europe; each regenerated via `generate-country-places.py <region>` (regions: `south-america`, `north-america`, `asia`, `africa`, `oceania`). Per-region clips/overrides live in that script's `REGIONS` config.
- `us-states-places.geojson` — generated by `Scripts/python/generate-us-states.py`; no simplification. Add more states by extending the `STATES` dict and re-running the script.
- `canada-provinces-places.geojson` — generated by `Scripts/python/generate-canada-provinces.py`; no hand edits. Add or adjust provinces/territories through the generator configuration and re-run verification.
- `world-land.geojson` — Natural Earth 110m admin-0 country polygons used as the ocean/land background layer. Not a place dataset; only used for polygon rendering (no labels, badges, or trails). **Regenerate** using `python3 Scripts/python/generate-world-land.py` (no arguments; no Shapely dependency). Known data quirks are handled at the rendering layer, not in the data: Antarctica has a vertex at lat=-90° which would make the Mercator formula produce ±infinity — clamped in `MapProjection.worldPoint` to ±85.0511°; Russia and Fiji cross the antimeridian — handled by `MapView.addRing` using `path.move` instead of `path.addLine` for longitude jumps > 180°.

## 6. Camera System

Single source of truth: `center (lat/lon)`, `zoomScale`, `viewportSize`. Both live pinch/pan gestures and scripted "travel to next node" transitions mutate the same state, so they never conflict and always render through the same path.

**Framing a node:**
- Default: target = place's bbox padded symmetrically (~15%) so coastline isn't flush to the screen edge. Used for sea-bounded places (e.g. Iceland).
- Land-adjacent case: when the incoming node shares a land border with the previous node (or a course-relevant neighbor), padding is asymmetric — the target bbox unions the place's own bbox with a slice of the bordering neighbor's geometry near the shared border. This is what produces "partially show the adjacent country when joined by land" (e.g. Ireland → UK).
- The viewport rect passed into framing is *full screen minus the question panel's bounds* (see §11), not an assumed screen fraction — this is what makes framing adapt correctly across device sizes.

**Node-to-node transitions:**
- Non-adjacent hop (e.g. Iceland → Ireland, separated by sea): camera eases out to a wider intermediate bbox that shows both the departing and arriving place, then eases into the arriving place's tight frame. This is the "fractional zoom out then in" behavior — it does the geographic storytelling that the land-adjacency partial-visibility rule does for adjacent hops.
- Adjacent hop: the asymmetric padding described above already reveals the neighbor, so less (or no) pull-back is needed.

## 7. Map State & Progress Visualization

Each place in a course is in one of several visual states, managed by `PlaceVisualState`. Styling relies on fill + icon, not color alone — color-only distinctions are both an accessibility problem and unreliable at low zoom, where a small country's fill barely registers.

- **Current** (`.current`): boldest treatment — orange fill + stroke, pulse/glow animation driven by `MapPulseStyle`.
- **Context** (`.context`): lighter orange fill, used for country polygons that provide visual context during a capital question (e.g. France highlighted while asking "Name the capital").
- **Visited correct** (`.visitedCorrect`): muted green fill + checkmark badge at `pinCoordinate`.
- **Visited missed** (`.visitedMissed`): muted yellow fill + red exclamation badge at `pinCoordinate`.
- **Context visited correct/missed** (`.contextVisitedCorrect`, `.contextVisitedMissed`): same fill/stroke as their visited counterparts but **no badge icon** — used for parent country polygons coloured after a capital question is answered, so the country changes colour without gaining a duplicate badge.
- **Neutral** (`.neutral`): base fill, used for all non-active places.

**Visited labels.** After a place is answered (correct or missed), a pill-background text label is drawn at `pinCoordinate + labelDirection offset`. Label text is `place.visitedLabel` — `"name, subtitle"` when a subtitle is set (e.g. `"Paris, France"`), otherwise just the name. `labelDirection` controls which side of the pin the pill appears on (default `.below`); set to `.right` for Bratislava to avoid overlap with Vienna.

**Finding "current" after zooming out.** Fill-color state doesn't survive zooming out to a world view — small countries shrink to near-nothing. The primary fix is a screen-space-constant-size marker (pin, flag, or glowing dot) anchored to the current place's centroid, rendered at a fixed size regardless of map zoom, so it stays legible from any distance — the same technique turn-by-turn nav apps use for a destination pin. As a guaranteed fallback on top of the visual cue, a "return to current" button (compass/crosshair style) snaps the camera back to the active node's framed view on tap.

**Route trail.** A dashed/dotted line connects visited nodes through the current one, drawn as a great-circle-style curve rather than a straight Mercator line — avoids implying a literal land/sea connection between, say, Iceland and Ireland. The trail stops at the current node and never extends into unvisited territory, so it doesn't spoil route order. Kept low-contrast relative to the current-node marker so it supports orientation (the eye follows the trail to the glowing current pin) without competing with it visually. On long routes, older segments can fade to reduce clutter. Should be a togglable setting, since it's a presentation layer over data (the ordered list of visited nodes) the engine already tracks.

## 8. Game State Machine

```
idle
 → framingNode(node)       // camera animates to target bbox
 → questionShown(node)     // 4-option MCQ presented
 → answered(correct | incorrect)
 → transitionOut
 → framingNode(nextNode)   // repeat
```

## 9. Distractor Selection

- **Default algorithm:** nearest *N* places to the correct answer by `location` distance, filtered by `kind`/sovereignty (excludes dependencies/territories unless deliberately included).
- **Per-node overrides:** only for known-weak cases — isolated islands, micro-states (Vatican, San Marino, Monaco), or places with few reasonable neighbors within the dataset. `distractorExcludeIds` drops geographically misleading neighbours before the nearest-*N* pick (e.g. Vatican from Italy's pool and vice versa). Overrides are the exception, not the default authoring requirement, to keep route configuration lightweight.
- **Recency exclusion:** the immediately-previous node's place is excluded from the *next* question's distractor pool only (sliding window of 1) — avoids awkward immediate repetition without artificially shrinking pools later in a route.

## 10. Answer Handling

Wrong answers do **not** force retry-until-correct — that breaks the pacing of the route/travel narrative. Instead: mark incorrect, briefly reveal the correct answer, let the player continue to the next node, and flag the missed place for later review (spaced repetition / a "weak spots" mode) rather than drilling it immediately. Correct answers get brief positive feedback (highlight, checkmark) before the transition begins.

## 11. Question Panel Layout

**Rejected:** fixed top-2/3 map / bottom-1/3 question screen split — degrades on large screens (iPad), where a fixed fraction leaves a mostly-empty question band.

**Chosen:** content-sized floating panel, not screen-fraction-sized. The panel (4-option grid + padding, capped max-height) sizes to its own content; the map renders full-bleed behind it as a rounded/blurred floating card rather than a hard top/bottom split. Capped max-width (~500–600pt), centered, so answer buttons don't stretch full-width on a tablet. The map's available framing rect (§6) is computed as full bounds minus panel bounds plus safe area — this scales correctly across phone/tablet and portrait/landscape without special-casing.

Future refinement: use `horizontalSizeClass` to switch to a side-by-side layout (map left, fixed-width question card right) on regular-width devices/landscape, instead of always stacking.

**Progress and score display.** The panel includes a progress section above the question prompt: a system `ProgressView(value:total:)` tracking answered/total questions, tinted `.correctGreen`, spring-animated on each answer; plus score chips (✓ N correct / ✗ N missed) that appear once the first answer is submitted (hidden initially to avoid showing "✓ 0 ✗ 0"). Progress value is driven by `correctCount + missedCount` — not `currentNodeIndex` — so the bar fills immediately on answer, not on node advance.

## 12. Question Types

MVP: multiple choice ("Name the country," 4 options). Candidate future types: tap-the-country-on-the-map, type-the-name, capital-to-country matching. Open question: whether a node supports multiple question types (rotating/random) or is locked to one type per course.

**"Name the capital" question type (`mcqCapitalName`) — implemented.** Camera frames the parent country polygon (achieved by unioning the capital's bbox with the context country's bbox in `currentFrameBBox`); a pulsing ring marker (`CurrentPlaceMarker`) appears at the capital's `location`; MCQ options are capital city names. The parent country is highlighted in the `.context` visual state during the question. After answering, the capital pin gains a visited label ("Paris, France") and the parent country polygon colours to `.contextVisitedCorrect` or `.contextVisitedMissed` — same fill as visited, but no badge icon, to avoid a double-badge appearance. `showContextLabels` on the course can optionally show the country name label on-map during the question (useful when the country name is not the unknown — e.g. a course where country names are always revealed).

## 13. Extensibility to Other Domains

The engine/renderer split (§3) is designed so a "Name the king/queen" (chronological succession) or "Name the element" (periodic table / atomic number adjacency) game could reuse the course/node/distractor/mastery machinery with a different renderer. Open question, not yet resolved: how literally the "linear travel through space" metaphor generalizes to non-spatial domains — worth validating with a rough second-domain sketch before the engine's abstractions get too map-specific.

## 14. Open Questions

- Question variety beyond MCQ, and whether a node can support multiple types.
- Difficulty adaptivity: static routes vs. distractor difficulty scaling with player performance.
- ~~Monetization shape~~ — resolved, see §20.
- How well the spatial "travel" metaphor generalizes to non-geographic "Name the ___" domains.

## 15. Initial MVP Scope (Historical)

The initial MVP target was one hardcoded Europe route, a custom `Canvas` renderer, four-option MCQ, and scripted camera transitions. That scope validated the rendering/gesture/performance stack before the project grew into generated course data, SwiftData persistence, and purchasable content.

## 16. Implementation Notes

Decisions made during the MVP that constrain future work and aren't obvious from the code:

**Capital coordinates as location.** For countries, the `location` field on `Place` (the GeoJSON `centroid` property) stores the capital city's coordinates, not the geographic centroid. This was chosen so the route trail connects capital-to-capital (more natural for a geography game) and so the data is ready for a "Name the capital" question type without a schema change.

**Canvas re-render tracking.** SwiftUI `Canvas` rendering closures execute outside the `@Observable` tracking window, so they don't register read dependencies. Reading `camera.center` and `camera.zoomScale` explicitly in the view `body` — not inside the Canvas closure — is what causes re-renders when the camera moves. Do not move these reads inside the Canvas closure, and do not remove them as "unused."

**Panel height on CameraState.** `CameraState.panelHeight` stores the last non-zero measured panel height so that `travelTo` transitions (which occur while the panel is hidden/transitioning out) still frame with panel awareness. It is updated via `.onGeometryChange` on `QuestionPanelView`. If the panel's size changes (e.g. different question text wraps differently), this will self-correct on the next panel appearance.

**Log-space zoom interpolation.** The camera animation loop uses `exp(lerp(log(startZoom), log(targetZoom), t))` rather than linear zoom. Linear zoom interpolation feels snappy/jerky at close zoom levels because equal steps in zoom scale are not equal in perceptual distance. Log-space is perceptually uniform — do not change this to linear.

**Node-to-node camera arc.** `travelTo` drives a single continuous animation that also advances `trailRevealProgress` from 0 → 1 so the trail segment draws itself in sync with the camera. For adjacent hops the animation is a plain pan/zoom (1.4 s); for distant hops a parabolic dip in log-zoom space provides a subtle pull-back that reveals geographic context without over-zooming. The arc fires when `min(log(departureZoom), log(arrivalZoom)) − log(unionZoom) > 0.65` (union bbox is at least 1.92× wider than both individual frames). The dip is scaled to 60% of the full union-zoom depth. The threshold and scale factor are empirically tuned — see git history for earlier iterations.

**Natural Earth ADM0_A3 vs. ISO_A3/ISO_A2.** France and Norway have `ISO_A3 = -99` and `ISO_A2 = -99` in the Natural Earth dataset — a known data issue. The pipeline filters on `ADM0_A3` (not `ISO_A3`) and derives `isoAlpha2` via a hardcoded `ISO2_OVERRIDES` dict in `generate-country-places.py` (not `ISO_A2` directly). Do not remove that dict or change it to read from `ISO_A2` — France and Norway will silently lose their flag emoji.

**`labelAnchor` and `pinCoordinate`.** All country `Place` entries must supply a `labelAnchor` — the human-curated visual center used for label placement and trail nodes. This is enforced at load time (`PlaceLoader` throws if a country is missing it). Algorithmic centroid computation (bbox center, vertex average, Shoelace area-weighted centroid) was tried and rejected because geographically concave countries (Norway, Finland) produce centers that fall outside or near the edge of the country's polygon. `pinCoordinate` is `labelAnchor ?? location` — for countries it returns the curated label position; for capitals and cities it returns the capital/city coordinate.

**`subtitle` and `visitedLabel`.** `subtitle` is an optional data field (e.g. `"France"` on the Paris capital entry). `visitedLabel` is the computed display string: `"name, subtitle"` when present, else `name`. This allows a "Europe Capitals" course to reveal "Paris, France" after answering, while a hypothetical "French Cities" course would set no subtitle and reveal just city names. The field is data-driven — no question-type awareness in the render code.

**`labelDirection`.** Per-place label direction (`above`, `below`, `left`, `right`) stored in GeoJSON and decoded into `LabelDirection` enum on `Place`. Defaults to `.below`. The pill offset is computed geometrically from `pinRadius + gap + textSize` in the appropriate axis — not a hardcoded pixel constant — so it adapts to varying label widths. Several capitals override the default to avoid label-over-pin or label-clash situations — e.g. Bratislava (`.right` to clear Vienna's label), Carson City (`.right` to clear California's context label), and various Central American/Caribbean capitals (`.above` to clear the country context label). The pattern recurs wherever a capital sits very close to its country's `labelAnchor`; the fix is always a per-place `labelDirection` in the GeoJSON, not code.

**`isoAlpha2` and flag emoji.** `isoAlpha2` is set on both country and capital entries (capitals store the parent country's code). `flagEmoji` is a computed property that maps the alpha-2 code to a Unicode flag via scalar offset (+127397). Flag rendering on map labels is deferred — the data model is ready.

**`contextPlaceIds` and separate context tracking sets.** `Node.contextPlaceIds` lists polygon IDs to highlight as context during a question. `CourseSession` tracks context outcomes in separate sets (`contextCorrectPlaceIds`, `contextMissedPlaceIds`) rather than the main `correctPlaceIds`/`missedPlaceIds`. This ensures context polygons get coloured but never receive badge icons — routes context outcomes to `.contextVisitedCorrect`/`.contextVisitedMissed` states instead of `.visitedCorrect`/`.visitedMissed`. Do not merge these sets.

**`CurrentPlaceMarker` ripple and `onAppear` timing.** The capital pulse ring (`ringPulses = true`) uses a `withAnimation(.repeatForever)` started from both `onAppear` and `onChange(of: ringPulses)`. The `onChange` is required because the view is already in the hierarchy during the `framingNode` state (when `ringPulses` is false); by the time `questionShown` sets `ringPulses = true`, `onAppear` has already fired and won't re-fire. Removing the `onChange` breaks the ring animation for capitals.

**Micro-state polygon handling: gap-fitting (historical — no longer needed).** The original `europe-places.geojson` was built by applying Douglas-Peucker simplification independently to each country polygon. This broke topology: France and Spain each produced different simplified coordinates along the Andorra border, so Andorra's polygon (with more detail) didn't align with either neighbour — causing visible gaps/overlaps during the pulse animation. The workaround was a hand-crafted "gap-fitting" pentagon derived from the neighbour border data. Since `generate-country-places.py` now uses Natural Earth 50m data with no further simplification, the source data is already topologically consistent — Andorra, France and Spain share exact border coordinates and the polygon fits perfectly with no manual intervention. The gap-fitting technique is preserved here in case it's ever needed for a future dataset that lacks topological consistency, but it should not be needed for any region generated by the current pipeline.

**Micro-state polygon handling: alternatives considered (historical).** When gap-fitting was still needed, two other approaches were evaluated: (a) *enrich neighbours* — insert the micro-state's detailed border into the neighbour polygons, creating maintenance coupling and risk of silent loss on pipeline re-runs; (b) *zoom out further* — widen the `cameraOverride` bbox until the mismatch is sub-pixel, at the cost of the pulse being barely visible. Neither was recommended. Both are moot now that the pipeline produces topologically consistent data.

**`cameraOverride` for micro-states.** Micro-states still benefit from a `cameraOverride` on their Node for framing reasons: the default bbox may union with context country bboxes from the ±3° capital-question padding, producing a zoom level far too wide. Additionally, tight zoom levels on a micro-state can expose the 110m world-land background (micro-states are often absent from 110m data). The override should frame wide enough to show sufficient surrounding land for geographic context. For Andorra, a ~1.3° wide bbox showing parts of France and Spain works well. Note: the polygon-mismatch reason for needing an override no longer applies — it was resolved by the topology-consistent pipeline.

## 17. Deferred: Animation Pass

These items were deliberately deferred during the MVP to avoid complexity. They should be tackled together as a focused animation pass once the core gameplay loop is stable.

**~~Smooth node-to-node camera arc.~~** ✓ Done — see §16.

**~~Progressive trail reveal.~~** ✓ Done — `trailRevealProgress` on `CameraState` drives partial drawing of the last trail segment in sync with `travelTo`.

**~~Current-place pulse/glow.~~** ✓ Done — two configurable effects controlled by `MapPulseStyle` (`country`, `capital`, `none`). `country` runs a sine-wave alpha pulse over the country polygon fill (2 s period, peak 0.28 opacity) via a separate `TimelineView`-driven `Canvas` overlay so the main canvas isn't forced to 60 fps. `capital` shows a `withAnimation` expanding/fading ring on the `CurrentPlaceMarker`. `GameStore` maps `QuestionType` → `MapPulseStyle` at the engine/renderer boundary.

**Animation timing / speed tuning.** Transition durations and easing curves have not been calibrated holistically — they were chosen to be "roughly right" during development. A single tuning pass over all durations (zoom-out phase, zoom-in phase, panel slide, feedback pause) should happen once all animations are in their final form. The user noted the zoom speed may be too fast; confirm against feel on a real device.

## 18. Flags on Map Labels

Built. `isoAlpha2` is set on all country and capital `Place` entries, and `flagEmoji` computes the Unicode flag from it. Visited labels put the flag before the name (e.g. "🇫🇷 France"), drawn in `drawVisitedLabels` (Canvas), and the completion screen's missed-places list does the same. Subnational places have no ISO code, so their labels have no flag.

## 19. Deferred: Localization

The game UI has not been localized. Outstanding decisions before starting:

- **Question prompts** ("Name the country", "Name the capital") — straightforward `.localizable` strings.
- **Place names** — the interesting problem. The correct answer options are place names (e.g. "France", "Germany"). Whether these should be localized depends on the intended audience: an English-learning game would keep names in English regardless of device locale; a native-language game for French speakers would show "Allemagne" for Germany. Proposed approach: place names stay English for now (matching the data source), with a `localizedName: String?` field reserved in the `Place` model for a future localization layer. Do not conflate UI localization (prompts, buttons) with place-name localization — they have different scopes and release timing.
- **Right-to-left layout** — the floating panel and map overlay buttons need RTL testing once any localization is attempted.

## 20. Course Organisation & Monetization

### Course categories

Courses are organised by *what the player is asked to name*, in three top-level categories: **Countries** (every continent), **Capitals** (country capitals, then state & province capitals), and **Regions** (states, provinces & counties). Grouping by question type rather than by place keeps the free/paid line visible from the home screen, and new subnational content (e.g. Regions of France) slots into Regions — plus Capitals where it has capitals.

A `CourseCategory` has `id`, `title`, `symbol`, `subtitle`, and `sections[]`; each `CourseSection` has an optional header `title` and `courses[]`. Each course is a `CourseEntry` with `resource` (bundle JSON name), a short list `title` (e.g. "Europe" — the category already says what is being named), `symbol`, and `isPremium`. The catalogue is hardcoded in `CourseCatalogue.swift`; new courses are added there without structural changes to the engine or views.

**Select screen structure (`CourseSelectScreen`):** the first screen shows `Continue` for the unfinished saved game (if any) plus the three category cards. Selecting a category pushes `CategoryDetailView`, which lists its courses directly under any section headers. Until everything is unlocked, a category card with locked courses shows a lock, and one that mixes free and locked courses names its free courses up front ("Europe free · 7 more"). Individual course rows show a lock icon and "Included in the Full Version" if `entry.isPremium && !purchases.hasFullAccess`.

**Playback modes:** `PlaybackMode` supports in-order, reverse-order, and shuffled playback over the authored route. Course rows default to in-order, and the shared ellipsis menu (`CoursePlaybackMenu`) allows explicitly choosing another mode. Player-editable route order was removed before launch as low-demand; routes are authored with `Scripts/python/reorder-course.py`.

### Continent as the natural route boundary

The travel mechanic (camera moves between geographically proximate neighbours) only works at scales where neighbours are genuinely adjacent. A cross-continental course would require intercontinental camera leaps that undermine the core USP — the sense of *travelling* through a region. Continent-level is therefore the natural upper boundary for a single course, architecturally motivated by the game mechanic, not just content convenience.

Note: "North America" may need to split into sub-continental courses (e.g. North America Countries vs. Central America & Caribbean Countries) where geography becomes too dispersed for a single coherent route.

### Monetization

**Free tier:** All "Countries" courses for every continent, plus **Europe Capitals** only. This gives every user meaningful free content regardless of regional interest, and the depth of the Europe pack (countries + capitals both free) serves as the hook for the upgrade.

**Paid tier — a single "Full Version" purchase:** One purchase unlocks every other course: capitals beyond Europe (North America, Asia, Africa, South America, Oceania), US states and state capitals, Canadian provinces and capitals, and UK & Ireland counties (English, Welsh and Irish counties, Scottish council areas). New sub-national courses (e.g. French regions) join the Full Version as they're added, but the paywall doesn't promise future courses. The paywall's list of what's included (`FullVersionFeatures`) is maintained by hand, so update it whenever a premium course is added.

The split has a clear user-facing logic: *world geography at the country level is free; capitals beyond Europe and all deeper sub-national content are premium.* Per-region pricing can be introduced later if warranted, but a single unlock is the right starting point — simpler to communicate, simpler to maintain.

**`isPremium` lives on `CourseEntry`** (per-course), not on `CourseCategory` — free and premium courses can coexist inside the same category. Capitals has `europe-capitals` free and every other capital course premium. Whole courses are either free or locked; partial previews were rejected because a mid-course paywall feels like a bait-and-switch. Lock state is `entry.isPremium && !purchases.hasFullAccess`.

**StoreKit entitlement:** the Full Version is a single non-consumable in-app purchase, managed by `PurchaseStore`. Its product IDs predate the name and can't be renamed (`…unlockeverything`; set per build in `Config/*.xcconfig` as `FULL_VERSION_PRODUCT_ID`). `hasFullVersion` is the purchase itself; `hasFullAccess` adds the TestFlight/Xcode paywall bypass, and every lock checks `hasFullAccess`. The price is £2.99, with Apple's localized equivalents. It's called the "Full Version" everywhere: a named tier such as "Name the Place Plus" was rejected because it reads like a subscription. Locked course rows stay browseable and open the Full Version paywall (`FullVersionPaywallScreen`) when tapped. It has purchase and restore actions, closes itself once the purchase goes through, and reports failed, pending and empty restores in alerts.

## 21. Future Course Types

New course types need data pipeline work (GeoJSON + course JSON) more than engine changes — the engine is already generic.

### Shipped subnational courses

All are premium and listed in `CourseCatalogue` (the Regions category, plus Capitals for the US and Canada):

| Course | Places | Generator |
|---|---|---|
| US States + US State Capitals (`us-states`, `us-state-capitals`) | 50 states | `generate-us-states.py` |
| Canadian Provinces & Territories + Canadian Capitals (`canada-provinces`, `canada-province-capitals`) | 13 provinces and territories | `generate-canada-provinces.py` |
| English Counties (`english-counties`) | 48 ceremonial counties | `generate-uk-counties.py` |
| Welsh Counties (`welsh-counties`) | 8 preserved counties | `generate-welsh-counties.py` |
| Scottish Council Areas (`scotland-councils`) | 32 council areas | `generate-scotland-councils.py` |
| Irish Counties (`ireland-counties`) | 32 traditional counties, Republic and Northern Ireland | `generate-ireland-counties.py` |

Each UK and Ireland course made its place-type decision explicit before generating data: ceremonial counties for England (the most recognisable set), the 8 preserved counties for Wales, council areas for Scotland, and the 32 traditional counties for the island of Ireland.

### Still deferred

- **Cities of a country** — "Name the city" where `subtitle` is left nil (no parent country label reveal). Distractors must be filtered by country to avoid cross-country confusion.
- **Regions of other countries** (e.g. Regions of France) — slot into the Regions category, plus Capitals where they have capitals (§20). Decide the place type first, as for the UK and Ireland courses.

## 22. Persistence

SwiftData persistence is implemented for course records and unfinished sessions.

**Built:**
- `CourseRecord`, keyed by course resource name, stores best score and last-played date. `GameStore` updates it when a session finishes; `CourseSelectScreen` shows the best score on course rows. A home-screen `Play Again` row was removed before launch — the completion screen's Play Again button covers immediate replays.
- `SavedCourseSession`, keyed by course resource name, stores unfinished progress: playback mode, resolved play order, current node index, correct IDs, missed IDs, and update date. Leaving a course saves progress, but only once the player has answered beyond where this visit started (place 0, or the saved place when resuming), so opening another course and leaving without answering keeps the existing save; finishing deletes the saved session. Only one unfinished game is kept — saving progress in one course deletes any other course's saved session, so discarding `Continue` leaves nothing behind. `Continue` resumes from the saved play order and node; its menu can also start over in any playback mode.

**Open questions before implementing:**
- Best score only, or full history? Full history enables progress graphs but complicates the model; best-only is sufficient for now.
- Spaced repetition is the natural next step: surface "You missed 3 places last time — review them?" on re-entry to a course, using stored missed place IDs or future per-place history.
