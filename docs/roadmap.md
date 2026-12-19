# Roadmap

Ideas and open questions after 1.0. Nothing here is committed to; the reasons behind shipped behaviour are in [decisions.md](decisions.md).

## Courses

- **Regions of other countries** (e.g. Regions of France): slot into the Regions category, plus Capitals where they have capitals. Decide the place type first, as for the UK and Ireland courses. New premium courses also go in the paywall's `FullVersionFeatures` list.
- **Cities of a country:** "Name the city" with `subtitle` left nil. Distractors must be filtered by country to avoid cross-country confusion.
- **Split North America** into sub-continental courses (e.g. Central America & Caribbean) if its route proves too dispersed.

## Gameplay

- **More question types:** tap the place on the map, type the name, capital-to-country matching. Tap hit-testing would inverse-project the tap through the same camera projection, then run point-in-polygon on the place geometry. Open: whether a node can rotate between types or stays locked to one per course.
- **Review of missed places:** a spaced-repetition or "weak spots" mode, e.g. "You missed 3 places last time — review them?" when re-entering a course. Needs the missed place IDs kept after a course finishes (today `CourseRecord` stores only the best score and last-played date).
- **Score history** instead of best score only, if progress graphs are wanted.
- **Difficulty:** static routes, or distractor difficulty that scales with the player's performance.

## Presentation

- **Animation timing pass:** durations and easing (zoom out, zoom in, panel slide, feedback pause) were chosen to be roughly right during development and haven't been tuned together. Check zoom speed on a real device.
- **Side-by-side layout** on regular-width devices and landscape (map left, fixed-width question card right), using `horizontalSizeClass`.
- **Route trail:** fade older segments on long routes, and possibly a setting to hide it.
- **Localisation** (see the English-only decision): reserve a `localizedName` on `Place` for per-language place names, keep UI and place-name localisation separate, and test the floating panel and map buttons in right-to-left layouts.

## Engine

- **Another domain** ("Name the king/queen", "Name the element"): open question how literally the "travel through space" metaphor carries over to non-spatial domains. Validate with a rough sketch of a second domain before the engine's abstractions become too map-specific.
- **Load time:** a custom binary format instead of GeoJSON, only if launch load time becomes a problem.

## Code

- **Split `Rendering/MapView.swift`** (about 1,300 lines) along its existing seams: the input types (`MapPulseStyle`, `TravelMarkerStyle`, `AnswerFeedback`, `ArrivalLabel`), `MapView` itself, drawing and label extensions, `WorldCopies` and route projection, and the five marker views. Its `private` helpers become `internal` once they're in extensions in other files. Merge the four copies of `projectRouteCopy` in a separate commit. Validate by panning and zooming a dense course on a device.
