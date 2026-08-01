import SwiftData
import SwiftUI

/// Lets the player reorder a course's route by dragging, reversing, or resetting to default.
///
/// The order is saved per route group (see `RouteOrder`), so editing a country course also
/// reorders its paired capital course. Rows show the tapped course's own place names, but the
/// saved order is expressed in shared group keys so both courses stay aligned.
struct RouteEditorView: View {
    /// Bundle resource name of the course whose route is being edited.
    let resource: String

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var items: [RouteItem] = []
    @State private var authoredItems: [RouteItem] = []
    @State private var groupId: String?
    @State private var courseTitle = ""
    @State private var loaded = false
    @State private var showResetConfirmation = false

    /// One reorderable route entry: a shared group key paired with the display name
    /// from the course being edited.
    private struct RouteItem: Identifiable, Equatable {
        let key: String
        let name: String
        var id: String { key }
    }

    var body: some View {
        NavigationStack {
            Group {
                if loaded {
                    List {
                        Section {
                            ForEach(items) { item in
                                Text(item.name)
                            }
                            .onMove(perform: move)
                        } header: {
                            Text("Drag to reorder")
                        }
                    }
                    .environment(\.editMode, .constant(.active))
                    .safeAreaInset(edge: .bottom) { actionBar }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(courseTitle.isEmpty ? "Edit Route" : courseTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }
                }
            }
        }
        .task { load() }
    }

    /// Pinned actions that stay visible while the route list scrolls.
    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                items.reverse()
            } label: {
                Text("Reverse order").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button(role: .destructive) {
                showResetConfirmation = true
            } label: {
                Text("Reset to default").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(items == authoredItems)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .confirmationDialog(
            "Reset to the default route order? Your custom order will be discarded.",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Reset to Default", role: .destructive) { items = authoredItems }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func move(from offsets: IndexSet, to destination: Int) {
        items.move(fromOffsets: offsets, toOffset: destination)
    }

    // MARK: - Loading & saving

    private func load() {
        guard !loaded, let course = try? PlaceLoader.course(fromResource: resource) else { return }
        let places = (try? PlaceLoader.places(fromResource: course.placesResource)) ?? [:]
        courseTitle = course.title
        groupId = CourseCollection.routeGroupId(forResource: resource)

        let authored = course.nodes.map { node in
            RouteItem(key: node.groupKey, name: places[node.placeId]?.name ?? node.placeId)
        }
        authoredItems = authored

        if let saved = savedOrder(), !saved.orderedKeys.isEmpty {
            let ordered = RouteResolver.ordered(course.nodes, by: saved.orderedKeys)
            items = ordered.map { node in
                RouteItem(key: node.groupKey, name: places[node.placeId]?.name ?? node.placeId)
            }
        } else {
            items = authored
        }
        loaded = true
    }

    private func save() {
        defer { dismiss() }
        guard let groupId else { return }
        let existing = savedOrder()
        // Matching the authored order means "no customisation" — clear any saved override.
        if items == authoredItems {
            if let existing { modelContext.delete(existing) }
            return
        }
        let keys = items.map(\.key)
        if let existing {
            existing.orderedKeys = keys
        } else {
            modelContext.insert(RouteOrder(groupId: groupId, orderedKeys: keys))
        }
    }

    private func savedOrder() -> RouteOrder? {
        guard let groupId else { return nil }
        let descriptor = FetchDescriptor<RouteOrder>(
            predicate: #Predicate<RouteOrder> { $0.groupId == groupId }
        )
        return try? modelContext.fetch(descriptor).first
    }
}
