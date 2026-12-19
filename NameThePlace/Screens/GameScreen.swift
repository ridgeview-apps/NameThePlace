import StoreKit
import SwiftData
import SwiftUI

/// The game: the map with the question panel and controls over it, plus the course picker
/// and completion sheet. `GameStore` owns the state and logic.
struct GameScreen: View {
    @Environment(GameStore.self) private var game
    @Environment(FeatureFlagsStore.self) private var featureFlags
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @State private var showQuitConfirmation = false

    private let mapTheme = MapTheme.atlas

    // MARK: - Body

    var body: some View {
        @Bindable var game = game
        ZStack(alignment: .bottom) {
            MapView(
                places: game.mapPlaces,
                visualStates: game.visualStates,
                trailCoordinates: game.session?.trailCoordinates ?? [],
                backgroundPlaces: game.filteredBackgroundPlaces,
                lakePlaces: game.lakePlaces,
                borderPaths: game.borderPaths,
                camera: game.camera,
                pulseStyle: game.mapPulseStyle,
                travelMarker: game.mapTravelMarker,
                showContextLabels: game.session?.showContextLabels ?? false,
                answerFeedback: game.answerFeedback,
                arrivalLabel: game.arrivalLabel,
                theme: mapTheme
            )
            .ignoresSafeArea()
            // The map only shows which place to name, and anything VoiceOver read out about it
            // would give the answer away, so VoiceOver skips it for the question panel.
            .accessibilityHidden(true)

            if let session = game.session, showsQuestionPanel,
                let question = session.currentQuestion
            {
                QuestionPanelView(question: question) { placeId in session.submitAnswer(placeId) }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: { h in
                        if h > 0 { game.camera.panelHeight = h }
                    }
            }
        }
        .overlay(alignment: .top) { progressHUD }
        .overlay(alignment: .topLeading) { leaveButton }
        .overlay(alignment: .topTrailing) { returnToCurrentButton }
        .task { game.loadMapData() }
        .animation(.spring(duration: 0.35), value: game.session?.state)
        .onChange(of: game.session?.state) { _, newState in
            guard let newState else { return }
            game.handleStateChange(newState)
        }
        .onChange(of: featureFlags.flags.isFastPlayEnabled) { game.syncAnimationSpeed() }
        .fullScreenCover(isPresented: $game.isCourseSelectPresented) {
            CourseSelectScreen()
        }
        .sheet(isPresented: $game.isCompletionSheetPresented) {
            if let data = game.completionData {
                CourseCompleteView(
                    courseTitle: data.courseTitle,
                    correctCount: data.correctCount,
                    totalCount: data.totalCount,
                    missedEntries: data.missedEntries,
                    playbackMode: data.playbackMode,
                    onReplay: { game.replay() },
                    onShuffle: { game.shuffle() },
                    onChooseCourse: { game.chooseCourse() }
                )
                .task {
                    guard data.requestsReview else { return }
                    await requestReviewAfterAPause()
                }
            }
        }
        // Tint every control (including the presented course-select and completion screens
        // and alerts) to match the map theme, so no system blue leaks in.
        .tint(mapTheme.controlTint)
        .environment(\.mapTheme, mapTheme)
    }

    /// With VoiceOver on, the answered panel stays up through the flight. Removing it sends
    /// VoiceOver's focus to the Quit button, which VoiceOver reads out mid-flight.
    private var showsQuestionPanel: Bool {
        if game.isQuestionPanelVisible { return true }
        return isVoiceOverEnabled && game.session?.state == .framingNode
    }

    // MARK: - Overlays

    /// Persistent progress readout pinned to the top. Gated on an active session rather than on
    /// panel visibility, so it stays on screen through the flight transitions between questions.
    @ViewBuilder private var progressHUD: some View {
        if let session = game.session, game.isPlaying {
            ProgressHUDView(
                questionNumber: session.sessionQuestionNumber,
                totalCount: session.totalNodeCount,
                correctCount: session.correctPlaceIds.count,
                missedCount: session.missedPlaceIds.count
            )
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder private var leaveButton: some View {
        if game.isPlaying {
            LeaveCourseButton { showQuitConfirmation = true }
                // Attached to the button itself, before its padding, so the dialog's popover
                // (iPad) points at the button rather than the padded area or the whole screen.
                // Titled with the course name, since the buttons say what each choice does.
                .confirmationDialog(
                    Text(verbatim: game.session?.courseTitle ?? ""),
                    isPresented: $showQuitConfirmation,
                    titleVisibility: .visible
                ) {
                    Button(.gameLeaveDialogConfirm) { game.leaveCourse() }
                    Button(.gameLeaveDialogStartOver, role: .destructive) { game.restartCourse() }
                    Button(.gameLeaveDialogKeepPlaying, role: .cancel) {}
                }
                .padding(.top, 8)
                .padding(.leading, 16)
                .transition(.scale.combined(with: .opacity))
        }
    }

    @ViewBuilder private var returnToCurrentButton: some View {
        if game.isPlaying, game.session?.currentFrameBBox != nil {
            ReturnToCurrentButton { game.returnToCurrentPlace() }
                .padding(.top, 8)
                .padding(.trailing, 16)
                .transition(.scale.combined(with: .opacity))
        }
    }

    // MARK: - Review prompt

    /// Waits so the prompt doesn't cover the score the moment it appears. Closing the sheet
    /// first cancels the task, so the request isn't recorded and a later finish can ask.
    private func requestReviewAfterAPause() async {
        try? await Task.sleep(for: .seconds(1.5))
        guard !Task.isCancelled else { return }
        requestReview()
        game.reviewRequested()
    }
}

#Preview {
    let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: true)
    GameScreen()
        .appEnvironment(AppDataStore(dependencies: .live, modelContext: modelContainer.mainContext))
        .modelContainer(modelContainer)
}
