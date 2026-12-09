import SwiftUI

/// A complete colour palette for the map render layer. Centralises every colour that
/// was previously scattered across `PlaceVisualState` and `MapView`. `atlas` is the only
/// palette.
struct MapTheme: Equatable {
    // Base layers
    let ocean: Color
    let lake: Color
    /// Soft, lighter ring drawn under every landmass so coastlines glow against the sea.
    let haloColor: Color
    let haloWidth: CGFloat
    let backgroundFill: Color
    let backgroundStroke: Color
    let landFill: Color
    let landStroke: Color
    let landStrokeWidth: CGFloat

    // Question / progression roles
    let currentFill: Color
    let currentStroke: Color
    /// Highlight colour for the current-place marker (pin core and pulse ring).
    let accent: Color
    let contextFill: Color
    let contextStroke: Color
    let correctFill: Color
    let correctStroke: Color
    let correctBadge: Color
    let missedFill: Color
    let missedStroke: Color
    let missedBadge: Color

    // Overlays
    let trail: Color
    /// Dashed line for an internal international/administrative border drawn over
    /// course fills (e.g. the Republic of Ireland / Northern Ireland border).
    let border: Color
    let labelPill: Color
    let labelText: Color

    // App chrome
    /// Tint for interactive controls. Separate from `accent` because a colour that pops on
    /// the map isn't always legible as text on frosted chrome.
    let controlTint: Color
    /// Opaque background for sheets over the map, so map colours don't bleed through.
    let panelBackground: Color
    /// Primary text-on-panel colour, also used for the completion sheet's call-to-action
    /// buttons (solid ink with `panelBackground` text, or an ink outline).
    let ink: Color
}

// MARK: - Role resolution

extension MapTheme {
    func fill(for state: PlaceVisualState) -> Color {
        switch state {
        case .current: currentFill
        case .context: contextFill
        case .visitedCorrect, .contextVisitedCorrect: correctFill
        case .visitedMissed, .contextVisitedMissed: missedFill
        case .neutral: landFill
        }
    }

    func stroke(for state: PlaceVisualState) -> Color {
        switch state {
        case .current: currentStroke
        case .context: contextStroke
        case .visitedCorrect, .contextVisitedCorrect: correctStroke
        case .visitedMissed, .contextVisitedMissed: missedStroke
        case .neutral: landStroke
        }
    }

    func strokeWidth(for state: PlaceVisualState) -> CGFloat {
        switch state {
        case .current: 2.0
        case .context: 2.4
        case .visitedCorrect, .visitedMissed, .contextVisitedCorrect, .contextVisitedMissed: 1.2
        case .neutral: landStrokeWidth
        }
    }

    /// Badge fill colour for a visited place, or nil when the state shows no badge.
    func badgeColor(for state: PlaceVisualState) -> Color? {
        switch state {
        case .visitedCorrect: correctBadge
        case .visitedMissed: missedBadge
        default: nil
        }
    }
}

// MARK: - Palettes

extension MapTheme {
    /// A parchment/sepia atlas look: paper-toned ocean, tan land, ink-brown coastlines,
    /// a Prussian blue accent, and muted olive/brick-red feedback colours.
    static let atlas = MapTheme(
        ocean: Color(red: 0.79, green: 0.83, blue: 0.84),
        lake: Color(red: 0.79, green: 0.83, blue: 0.84),
        haloColor: Color(red: 0.90, green: 0.89, blue: 0.83, opacity: 0.78),
        haloWidth: 3.8,
        backgroundFill: Color(red: 0.86, green: 0.79, blue: 0.65, opacity: 0.55),
        backgroundStroke: Color(red: 0.45, green: 0.36, blue: 0.27, opacity: 0.25),
        landFill: Color(red: 0.86, green: 0.78, blue: 0.63, opacity: 0.95),
        landStroke: Color(red: 0.45, green: 0.36, blue: 0.27, opacity: 0.65),
        landStrokeWidth: 0.7,
        // Prussian blue, the engraver's ink of old atlases: stands apart from the tan land and
        // the olive/red feedback, where the earlier amber read as a muddy brown.
        currentFill: Color(red: 0.18, green: 0.33, blue: 0.52, opacity: 0.70),
        currentStroke: Color(red: 0.18, green: 0.33, blue: 0.52),
        accent: Color(red: 0.18, green: 0.33, blue: 0.52),
        contextFill: Color(red: 0.18, green: 0.33, blue: 0.52, opacity: 0.48),
        contextStroke: Color(red: 0.18, green: 0.33, blue: 0.52, opacity: 0.95),
        correctFill: Color(red: 0.52, green: 0.60, blue: 0.36, opacity: 0.68),
        correctStroke: Color(red: 0.40, green: 0.48, blue: 0.26, opacity: 0.85),
        // Dark enough for white HUD digits (4.5:1) and to stand out from the tan land (3:1).
        correctBadge: Color(red: 0.38, green: 0.46, blue: 0.25),
        missedFill: Color(red: 0.76, green: 0.30, blue: 0.27, opacity: 0.72),
        missedStroke: Color(red: 0.58, green: 0.18, blue: 0.16, opacity: 0.85),
        missedBadge: Color(red: 0.68, green: 0.22, blue: 0.20),
        trail: Color(red: 0.42, green: 0.33, blue: 0.24, opacity: 0.8),
        border: Color(red: 0.34, green: 0.25, blue: 0.17, opacity: 0.9),
        // Opaque enough for the label text to read at 4.5:1 over plain land or sea.
        labelPill: Color(red: 0.28, green: 0.22, blue: 0.16, opacity: 0.70),
        labelText: Color(red: 0.98, green: 0.96, blue: 0.90),
        // Same sepia ink as `ink`: the old caramel tint looked muddy on switches and alerts.
        controlTint: atlasInk,
        // Warm paper, with a dark-brown counterpart so primary text stays legible in Dark Mode.
        panelBackground: Color(
            light: Color(red: 0.97, green: 0.95, blue: 0.90),
            dark: Color(red: 0.17, green: 0.14, blue: 0.11)
        ),
        ink: atlasInk
    )

    /// Sepia-black ink, inverted to paper in Dark Mode.
    private static let atlasInk = Color(
        light: Color(red: 0.24, green: 0.19, blue: 0.15),
        dark: Color(red: 0.93, green: 0.89, blue: 0.80)
    )
}

extension EnvironmentValues {
    /// The active map theme, so chrome views (question panel, HUD, completion sheet) can
    /// draw right/wrong colours that match the map.
    @Entry var mapTheme: MapTheme = .atlas
}
