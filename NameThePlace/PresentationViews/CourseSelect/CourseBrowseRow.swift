import SwiftUI

/// A course-picker row: icon, title, subtitle, and an optional lock and chevron. Category rows
/// show it as a card; the Continue row draws its own card around it and the row's menu.
struct CourseBrowseRow: View {
    let title: Text
    let subtitle: Text
    let symbol: String
    var showsLock = false
    var showsChevron = true
    var appliesBackground = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 28

    var body: some View {
        if appliesBackground {
            row.courseCardBackground()
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.title2).frame(width: iconWidth)
                .foregroundStyle(.correctGreen)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline).foregroundStyle(.primary)
                subtitle.font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    // Two lines fit the free-courses summary at normal sizes; larger text needs more.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            }
            Spacer()
            if showsLock {
                LockIcon()
            }
            if showsChevron {
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The padlock on a course or category that needs the Full Version, read as "Locked".
struct LockIcon: View {
    var body: some View {
        // Secondary rather than tertiary, so the lock clears 3:1 on the frosted card.
        Image(systemName: "lock.fill").foregroundStyle(.secondary)
            .accessibilityLabel(Text(.courseSelectAccessibilityLocked))
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    VStack(spacing: 10) {
        CourseBrowseRow(
            title: Text(verbatim: "Countries"),
            subtitle: Text(verbatim: "Every continent"),
            symbol: "globe.europe.africa.fill"
        )
        CourseBrowseRow(
            title: Text(verbatim: "Capitals"),
            subtitle: Text(verbatim: "Europe free · 7 more"),
            symbol: "building.columns.fill",
            showsLock: true
        )
    }
    .padding()
    .pickerBackground()
}
