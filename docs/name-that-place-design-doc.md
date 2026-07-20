# Name That Place — Design Doc

*iOS / SwiftUI geography learning game. Offline-first, zoomable map, route-based learning.*

Last updated: 2026-07-20

## 1. Concept

A geography quiz game that teaches places of the world by "traveling" along pre-planned routes rather than jumping randomly around the map. Starting scope: countries and capitals. Planned expansion: cities, states/provinces, counties. Longer-term: the same engine repurposed for other "Name that ___" games outside geography (e.g. history — kings/queens; science — elements).

Must work fully offline. Country polygons need enough detail that shapes are recognizable (good coastlines), not simplified blobs.

## 2. Core Gameplay Loop

1. Player selects a course (e.g. "Countries of Europe").
2. Map opens on a world/regional view, then the camera travels to the first place in the route.
3. A multiple-choice question appears ("Name the country") with 4 options: 1 correct, 3 distractors.
4. Player answers. Correct → brief positive feedback → camera eases to the next place in the route → next question. Incorrect → correct answer is revealed, player continues (see §10), and the place is flagged for later review.
5. Camera transitions are always smooth and directional — no hard cuts — reinforcing the sense of geographic travel along the route.
6. Pinch-to-zoom and pan are always available to the player, independent of the scripted camera movements.

Routes are intentionally sequential — e.g. Iceland → Ireland → UK → Portugal → Spain → France → Germany — rather than random, to build spatial intuition (adjacent/nearby places reinforce each other). A secondary "shuffled" mode is a candidate future addition, implemented as just a different node-ordering strategy over the same course data.

## 3. Architecture Overview

Split the system into two layers so the geography game isn't a dead end if/when other "Name that ___" domains get built:

- **Core engine** (domain-agnostic): course/node progression, question generation, distractor selection, scoring, mastery/spaced-repetition tracking (SwiftData). Has no knowledge of maps.
- **Renderer** (domain-specific): implements a `PlaceRenderer`-style protocol — "focus on node X," "present these answer options," "handle a selection." The map view is one implementation. A future periodic-table grid or historical timeline would be others, reusing the same engine, progress store, and question UI chrome.

This split is why a fully custom map renderer (§4) is worth the extra upfront work — it's a component you own and can repurpose, not a one-off integration with a maps SDK.

## 4. Map Rendering Approach

**Decision: fully custom renderer, not MapKit.**

Rejected: MapKit with Apple's satellite/standard tile imagery. Apple's terms of service prohibit caching or pre-fetching map tiles for offline use, and MapKit doesn't expose a supported "download this region" API for third-party apps. Photographic satellite imagery is also the wrong visual style for a clean, recognizable-shape quiz.

Considered: MapKit purely as a gesture/camera engine, with Apple's imagery replaced entirely by a self-hosted `MKTileOverlay` (`canReplaceMapContent = true`) built from bundled, pre-rendered tiles, plus `MKPolygon` overlays for the actual countries. This is ToS-compliant and offline-capable, and would give pinch-zoom/region-animation for free. Rejected in favor of a fully custom build because: MKTileOverlay is raster-only (bigger bundle size, blurrier at zoom vs. vector-drawn polygons), and the interesting work — flat per-country fills, precise tap hit-testing, crisp rendering at any zoom — has to be built from scratch either way, so the tile layer would end up being little more than an ocean-color backdrop.

**Chosen approach:** SwiftUI `Canvas` renders country polygons directly, projected from lat/lon to screen space via a hand-rolled projection function (Web Mercator recommended over equirectangular — matches expected "map" look, less high-latitude distortion). Fall back to Metal/layer-backed drawing only if profiling shows `Canvas` can't keep up during gesture-driven redraws — don't pre-optimize.

**Data source:** Natural Earth (public domain, no attribution required). Admin-0 country polygons at 1:10m resolution give good coastline detail; a populated-places layer supplies capitals. Natural Earth also ships 50m/110m simplified tiers — bundle multiple resolutions and swap by zoom level (full detail zoomed into one country, simplified for whole-world views) for performance and file size.

**Data pipeline:** Shapefiles → simplify per zoom tier (Douglas-Peucker or similar) → convert to a compact bundled format (simplified GeoJSON to start; custom binary format is a later optimization if load time becomes an issue) → parsed into `Place` structs (see §5) with centroid and bounding box precomputed at build time.

**Hit-testing** (for future "tap the country" question types): inverse-project the tap location through the same camera/projection function used for rendering, then run point-in-polygon against the place geometry. No different in principle from what MapKit would have required anyway.

## 5. Data Model

```
Course {
  id, title, region
  nodes: [Node]
}

Node {
  placeId
  questionType                 // e.g. .mcqCountryName
  cameraOverride?               // manual bbox/padding override
  distractorPoolOverride?       // explicit distractor list override
}

Place {
  id, name, kind                // kind: country / capital / city / ...
  centroid, bbox
  geometry                       // polygon/multipolygon, per zoom tier
}
```

Courses are plain JSON, editable without a rebuild — matches the requirement that routes be tweakable. A future in-app or external course editor is a natural extension of this format.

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

Each place in a course is in one of four visual states. Styling relies on fill + icon, not color alone — color-only distinctions are both an accessibility problem and unreliable at low zoom, where a small country's fill barely registers.

- **Current**: the boldest treatment — accent fill/outline, optionally with a subtle pulse or glow animation.
- **Visited (correct)**: muted, low-saturation "completed" fill (e.g. calm green), with a small checkmark icon at the centroid.
- **Visited (missed, flagged for review)**: same muted fill as above, plus a distinct small icon (not a color change) marking it for later review — informational, not alarming.
- **Upcoming / non-route**: neutral base fill, identical to places outside the course entirely. Route order is not previewed on the map.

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

- **Default algorithm:** nearest *N* places to the correct answer by centroid distance, filtered by `kind`/sovereignty (excludes dependencies/territories unless deliberately included).
- **Per-node overrides:** only for known-weak cases — isolated islands, micro-states (Vatican, San Marino, Monaco), or places with few reasonable neighbors within the dataset. Overrides are the exception, not the default authoring requirement, to keep route configuration lightweight.
- **Recency exclusion:** the immediately-previous node's place is excluded from the *next* question's distractor pool only (sliding window of 1) — avoids awkward immediate repetition without artificially shrinking pools later in a route.

## 10. Answer Handling

Wrong answers do **not** force retry-until-correct — that breaks the pacing of the route/travel narrative. Instead: mark incorrect, briefly reveal the correct answer, let the player continue to the next node, and flag the missed place for later review (spaced repetition / a "weak spots" mode) rather than drilling it immediately. Correct answers get brief positive feedback (highlight, checkmark) before the transition begins.

## 11. Question Panel Layout

**Rejected:** fixed top-2/3 map / bottom-1/3 question screen split — degrades on large screens (iPad), where a fixed fraction leaves a mostly-empty question band.

**Chosen:** content-sized floating panel, not screen-fraction-sized. The panel (4-option grid + padding, capped max-height) sizes to its own content; the map renders full-bleed behind it as a rounded/blurred floating card rather than a hard top/bottom split. Capped max-width (~500–600pt), centered, so answer buttons don't stretch full-width on a tablet. The map's available framing rect (§6) is computed as full bounds minus panel bounds plus safe area — this scales correctly across phone/tablet and portrait/landscape without special-casing.

Future refinement: use `horizontalSizeClass` to switch to a side-by-side layout (map left, fixed-width question card right) on regular-width devices/landscape, instead of always stacking.

## 12. Question Types

MVP: multiple choice ("Name the country," 4 options). Candidate future types: tap-the-country-on-the-map, type-the-name, capital-to-country matching. Open question: whether a node supports multiple question types (rotating/random) or is locked to one type per course.

**"Name the capital" question type.** Camera frames the country polygon; a star/pulse marker appears at the capital's location within the shape; MCQ options are city names. Works for countries where country ≠ capital (Italy → Rome, Germany → Berlin). The polygon provides visual context; the player identifies the shape and recalls the capital.

**City-states (micro-states) cannot use this flow.** Vatican City, Monaco, San Marino and similar places are both too small to frame as a polygon and self-referential as capital questions — "what is the capital of Vatican City?" is trivially Vatican City. The meaningful question for a city-state is different: *"Which city-state is located here?"* — show a pin in geographic context (the surrounding region at moderate zoom), ask the player to identify it by name. This is a location/identification question, not a capital question, and requires no visible polygon. Micro-states belong in a dedicated course type with pin-based visuals; forcing them into a polygon-framing MCQ is the wrong question type. They are also poor candidates for "Name the country" MCQ courses for the same polygon-visibility reason — prefer excluding them from those routes and reserving them for location-identification or future tap-to-locate question types.

## 13. Extensibility to Other Domains

The engine/renderer split (§3) is designed so a "Name that king/queen" (chronological succession) or "Name that element" (periodic table / atomic number adjacency) game could reuse the course/node/distractor/mastery machinery with a different renderer. Open question, not yet resolved: how literally the "linear travel through space" metaphor generalizes to non-spatial domains — worth validating with a rough second-domain sketch before the engine's abstractions get too map-specific.

## 14. Open Questions

- Question variety beyond MCQ, and whether a node can support multiple types.
- Difficulty adaptivity: static routes vs. distractor difficulty scaling with player performance.
- Monetization shape (free + IAP region packs vs. one-time purchase) — affects how the content pipeline and course files are packaged/distributed.
- How well the spatial "travel" metaphor generalizes to non-geographic "Name that ___" domains.

## 15. Suggested MVP Scope

One hardcoded Europe route. Custom `Canvas` renderer with Natural Earth 10m polygons for that continent only. Four-option MCQ. Scripted camera transitions (framing + travel-between-nodes). No persistence/mastery tracking yet. Goal: validate the rendering/gesture/performance stack — the riskiest technical unknown — before investing in the full data pipeline, course JSON tooling, or spaced-repetition system.

## 16. Implementation Notes

Decisions made during the MVP that constrain future work and aren't obvious from the code:

**Capital coordinates as centroid.** The `centroid` field on `Place` stores the capital city's coordinates, not the geographic centroid. This was chosen so the route trail connects capital-to-capital (more natural for a geography game) and so the data is ready for a "Name that capital" question type without a schema change. The data pipeline script at `/tmp/build_europe_geojson.py` documents the capital coordinates for all 20 European countries.

**Canvas re-render tracking.** SwiftUI `Canvas` rendering closures execute outside the `@Observable` tracking window, so they don't register read dependencies. Reading `camera.center` and `camera.zoomScale` explicitly in the view `body` — not inside the Canvas closure — is what causes re-renders when the camera moves. Do not move these reads inside the Canvas closure, and do not remove them as "unused."

**Panel height on CameraState.** `CameraState.panelHeight` stores the last non-zero measured panel height so that `travelTo` transitions (which occur while the panel is hidden/transitioning out) still frame with panel awareness. It is updated via `.onGeometryChange` on `QuestionPanelView`. If the panel's size changes (e.g. different question text wraps differently), this will self-correct on the next panel appearance.

**Log-space zoom interpolation.** The camera animation loop uses `exp(lerp(log(startZoom), log(targetZoom), t))` rather than linear zoom. Linear zoom interpolation feels snappy/jerky at close zoom levels because equal steps in zoom scale are not equal in perceptual distance. Log-space is perceptually uniform — do not change this to linear.

**Two-phase node transition.** The current `travelTo` implementation zooms to the union bbox of the departing and arriving frames, then zooms to the arriving frame — two sequential animations with a pause between them. This was chosen over a smooth single-arc implementation (which was prototyped and reverted for complexity). See §17 for the deferred smooth arc work.

**Natural Earth ADM0_A3 vs. ISO_A3.** France and Norway have `ISO_A3 = -99` in the Natural Earth 10m dataset — this is a known data issue. The pipeline must filter on `ADM0_A3`, not `ISO_A3`. Documented in the pipeline script.

## 17. Deferred: Animation Pass

These items were deliberately deferred during the MVP to avoid complexity. They should be tackled together as a focused animation pass once the core gameplay loop is stable.

**Smooth node-to-node camera arc.** The current two-phase transition has a visible pause between the zoom-out and zoom-in. The intended behavior (§6) is a single continuous arc — one easeInOut curve that zooms out through the intermediate bbox and eases into the arriving frame with no stop. A sine-arc prototype was explored and reverted (search git history for context). A cleaner approach: drive a single `t ∈ [0, 1]` timeline, derive zoom from a bell-curve-shaped zoom schedule (peaks at midpoint), and interpolate center along a great-circle arc from the departure centroid to the arrival centroid. See also the smartness condition in §6: adjacent hops where the zoom-out already reveals the destination may not need any arc — the pull-back can be skipped entirely.

**Progressive trail reveal.** The route trail currently appears fully drawn at each node; there is no reveal animation. The intended behavior is that each new trail segment draws itself progressively as the camera travels to the next node — synchronized with the camera's travel animation. This requires the trail drawing to be parameterized by the same `t` value driving the camera, or by a separate animation timeline that starts when the camera departs.

**Current-place pulse/glow.** The current-node marker (white ring + orange fill at the capital centroid, §7) is static. A subtle, looping pulse or soft glow would make it stand out at low zoom without relying solely on color. Implement as a repeating animation on an outer ring radius/opacity, driven from a `@State` animation in `MapView` or by a periodic `TimelineView`.

**Animation timing / speed tuning.** Transition durations and easing curves have not been calibrated holistically — they were chosen to be "roughly right" during development. A single tuning pass over all durations (zoom-out phase, zoom-in phase, panel slide, feedback pause) should happen once all animations are in their final form. The user noted the zoom speed may be too fast; confirm against feel on a real device.
